/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "store.h"
#include "async.h"
#include "testhooks.h"

#include <KIO/ApplicationLauncherJob>
#include <KLocalizedString>
#include <KConfig>
#include <KConfigGroup>
#include <KService>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSet>
#include <QLocale>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QThread>
#include <QUrl>

#include <functional>
#include <memory>
#include <QTimer>

#include <signal.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
Store *s_instance = nullptr;

const QString kPk = u"org.freedesktop.PackageKit"_s;
const QString kPkPath = u"/org/freedesktop/PackageKit"_s;
const QString kPkTransaction = u"org.freedesktop.PackageKit.Transaction"_s;

// PackageKit's numbers (bit positions of its enums)
constexpr quint64 kFilterInstalled = 1ull << 2;
constexpr quint64 kFilterNotInstalled = 1ull << 3;
constexpr quint64 kFilterNewest = 1ull << 16;
constexpr quint64 kFlagOnlyTrusted = 1ull << 1;
constexpr quint64 kFlagOnlyDownload = 1ull << 3;
constexpr uint kExitSuccess = 1;

QString flatpakHome()
{
    return QDir::homePath() + u"/.local/share/flatpak"_s;
}

// a Flatpak remote of this name exists for the user (else: system)
bool userRemote(const QString &remote)
{
    QFile f(flatpakHome() + u"/repo/config"_s);
    return f.open(QIODevice::ReadOnly) && f.readAll().contains(u"[remote \"%1\"]"_s.arg(remote).toUtf8());
}

// ------------------------------------------------------------------------
// one PackageKit transaction: created on the system bus, its signals
// forwarded
class PkTransaction : public QObject
{
    Q_OBJECT
public:
    explicit PkTransaction(QObject *parent, bool interactive = true)
        : QObject(parent)
    {
        auto bus = QDBusConnection::systemBus();
        QDBusReply<QDBusObjectPath> reply = bus.call(QDBusMessage::createMethodCall(kPk, kPkPath, kPk, u"CreateTransaction"_s));
        if (!reply.isValid()) {
            m_error = reply.error().message();
            return;
        }
        m_path = reply.value().path();
        bus.connect(kPk, m_path, kPkTransaction, u"Package"_s, this, SLOT(onPackage(uint, QString, QString)));
        bus.connect(kPk, m_path, kPkTransaction, u"ErrorCode"_s, this, SLOT(onError(uint, QString)));
        bus.connect(kPk, m_path, kPkTransaction, u"Details"_s, this, SLOT(onDetails(QVariantMap)));
        // twelve arguments: taken as the whole message
        bus.connect(kPk, m_path, kPkTransaction, u"UpdateDetail"_s, this, SLOT(onUpdateDetail(QDBusMessage)));
        bus.connect(kPk, m_path, kPkTransaction, u"Finished"_s, this, SLOT(onFinished(uint, uint)));
        bus.connect(kPk, m_path, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this,
                    SLOT(onProperties(QString, QVariantMap, QStringList)));
        call(u"SetHints"_s, {QStringList{interactive ? u"interactive=true"_s : u"interactive=false"_s, u"locale=%1.UTF-8"_s.arg(QLocale().name())}});
    }
    bool valid() const { return !m_path.isEmpty(); }
    QString error() const { return m_error; }
    // PackageKit ends the transaction with Finished (not "success")
    void cancel()
    {
        if (valid()) QDBusConnection::systemBus().asyncCall(QDBusMessage::createMethodCall(kPk, m_path, kPkTransaction, u"Cancel"_s));
    }

    void call(const QString &method, const QVariantList &args)
    {
        if (!valid()) return;
        auto msg = QDBusMessage::createMethodCall(kPk, m_path, kPkTransaction, method);
        msg.setArguments(args);
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 24 * 3600 * 1000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
            if (w->isError()) {
                m_error = w->error().message();
                Q_EMIT done(false);
            }
            w->deleteLater();
        });
    }

Q_SIGNALS:
    void package(uint info, const QString &id, const QString &summary);
    void percentage(int p);
    void details(const QVariantMap &values);
    // UpdateDetail as a map: updates, obsoletes, vendorUrls, bugUrls,
    // cveUrls, restart, updateText, changelog, state, issued, updated
    void updateDetail(const QString &id, const QVariantMap &values);
    void done(bool ok);

private Q_SLOTS:
    void onPackage(uint info, const QString &id, const QString &summary) { Q_EMIT package(info, id, summary); }
    void onError(uint, const QString &details) { m_error = details; }
    void onDetails(const QVariantMap &values) { Q_EMIT details(values); }
    void onUpdateDetail(const QDBusMessage &msg)
    {
        const QVariantList a = msg.arguments();
        if (a.size() < 12) return;
        static const char *names[] = {"", "updates", "obsoletes", "vendorUrls", "bugUrls", "cveUrls", "restart", "updateText", "changelog", "state", "issued", "updated"};
        QVariantMap v;
        for (int i = 1; i < 12; ++i) v.insert(QString::fromLatin1(names[i]), a.at(i));
        Q_EMIT updateDetail(a.at(0).toString(), v);
    }
    void onFinished(uint exit, uint) { Q_EMIT done(exit == kExitSuccess); }
    void onProperties(const QString &, const QVariantMap &changed, const QStringList &)
    {
        if (changed.contains(u"Percentage"_s)) {
            const uint p = changed.value(u"Percentage"_s).toUInt();
            Q_EMIT percentage(p > 100 ? -1 : int(p));
        }
    }

private:
    QString m_path;
    QString m_error;
};

// the package id for this architecture: name;version;arch;repo
QString pickPackage(const QStringList &ids)
{
    for (const QString &id : ids) {
        const QString arch = id.section(u';', 2, 2);
        if (arch == "x86_64"_L1 || arch == "noarch"_L1) return id;
    }
    return ids.value(0);
}

// versions compared like rpm does: numbers as numbers, letters as text,
// a number is newer than letters, more parts are newer; < 0, 0 or > 0
int compareVersions(const QString &a, const QString &b)
{
    static const QRegularExpression part(u"(\\d+|[A-Za-z]+)"_s);
    auto x = part.globalMatch(a), y = part.globalMatch(b);
    while (x.hasNext() && y.hasNext()) {
        const QString p = x.next().captured(1), q = y.next().captured(1);
        const bool pn = p.at(0).isDigit(), qn = q.at(0).isDigit();
        if (pn != qn) return pn ? 1 : -1;
        if (pn) {
            static const QRegularExpression zeros(u"^0+(?=.)"_s);
            const QString ps = QString(p).remove(zeros), qs = QString(q).remove(zeros);
            if (ps.size() != qs.size()) return ps.size() < qs.size() ? -1 : 1;
            if (const int c = ps.compare(qs)) return c;
        } else if (const int c = p.compare(q)) {
            return c;
        }
    }
    return x.hasNext() ? 1 : y.hasNext() ? -1 : 0;
}

// a package version without epoch and release ("1:5.2-3.fc45" → "5.2"),
// to compare it with the versions of the app's release notes
QString upstreamVersion(const QString &v)
{
    QString out = v.contains(u':') ? v.section(u':', 1) : v;
    if (out.contains(u'-')) out = out.section(u'-', 0, -2);
    return out;
}

// "269.1 MB" as flatpak writes it (C locale, powers of 1000) → bytes
qint64 parseSize(const QString &text)
{
    static const QRegularExpression re(u"([\\d.]+)\\s*([kMGT]?)B"_s);
    const auto m = re.match(text);
    if (!m.hasMatch()) return 0;
    const double n = m.captured(1).toDouble();
    const QString unit = m.captured(2);
    const double f = unit == "k"_L1 ? 1e3 : unit == "M"_L1 ? 1e6 : unit == "G"_L1 ? 1e9 : unit == "T"_L1 ? 1e12 : 1;
    return qint64(n * f);
}

QProcessEnvironment cLocale()
{
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C"_s);
    return env;
}


// ------------------------------------------------------------------------
// age ratings: the age from which an OARS attribute at mild, moderate and
// intense is fine (the table of AppStream's CSM mapping, rounded)
struct RatingInfo {
    const char *id;
    int ages[3];
};
const RatingInfo kRatings[] = {
    {"violence-cartoon", {3, 4, 6}},      {"violence-fantasy", {3, 7, 8}},       {"violence-realistic", {4, 9, 14}},
    {"violence-bloodshed", {9, 11, 18}},  {"violence-sexual", {18, 18, 18}},     {"violence-desecration", {13, 15, 18}},
    {"violence-slavery", {13, 15, 18}},   {"violence-worship", {13, 15, 18}},    {"drugs-alcohol", {11, 13, 16}},
    {"drugs-narcotics", {12, 14, 17}},    {"drugs-tobacco", {10, 13, 13}},       {"sex-nudity", {12, 14, 14}},
    {"sex-themes", {13, 14, 15}},         {"sex-homosexuality", {13, 14, 15}},   {"sex-prostitution", {12, 14, 18}},
    {"sex-adultery", {8, 10, 18}},        {"sex-appearance", {10, 10, 15}},      {"language-profanity", {8, 11, 14}},
    {"language-humor", {3, 8, 14}},       {"language-discrimination", {9, 10, 11}}, {"money-advertising", {7, 8, 10}},
    {"money-gambling", {7, 10, 18}},      {"money-purchasing", {12, 14, 15}},    {"social-chat", {4, 10, 13}},
    {"social-audio", {15, 15, 15}},       {"social-contacts", {12, 12, 12}},     {"social-info", {0, 13, 13}},
    {"social-location", {13, 13, 13}},
};

QString ratingText(const QString &id)
{
    static const QHash<QString, QString> names = {
        {u"violence-cartoon"_s, i18n("Cartoon violence")},
        {u"violence-fantasy"_s, i18n("Fantasy violence")},
        {u"violence-realistic"_s, i18n("Realistic violence")},
        {u"violence-bloodshed"_s, i18n("Blood")},
        {u"violence-sexual"_s, i18n("Sexual violence")},
        {u"violence-desecration"_s, i18n("Desecration")},
        {u"violence-slavery"_s, i18n("Slavery")},
        {u"violence-worship"_s, i18n("Worship")},
        {u"drugs-alcohol"_s, i18n("Alcohol")},
        {u"drugs-narcotics"_s, i18n("Drugs")},
        {u"drugs-tobacco"_s, i18n("Tobacco")},
        {u"sex-nudity"_s, i18n("Nudity")},
        {u"sex-themes"_s, i18n("Sexual themes")},
        {u"sex-homosexuality"_s, i18n("Homosexuality")},
        {u"sex-prostitution"_s, i18n("Prostitution")},
        {u"sex-adultery"_s, i18n("Adultery")},
        {u"sex-appearance"_s, i18n("Sexualised characters")},
        {u"language-profanity"_s, i18n("Swearing")},
        {u"language-humor"_s, i18n("Crude humour")},
        {u"language-discrimination"_s, i18n("Discrimination")},
        {u"money-advertising"_s, i18n("Advertising")},
        {u"money-gambling"_s, i18n("Gambling")},
        {u"money-purchasing"_s, i18n("In-app purchases")},
        {u"social-chat"_s, i18n("Chat with other people")},
        {u"social-audio"_s, i18n("Voice or video chat")},
        {u"social-contacts"_s, i18n("Shares contacts")},
        {u"social-info"_s, i18n("Shares information about you")},
        {u"social-location"_s, i18n("Shares your location")},
    };
    return names.value(id, id);
}

// the age and what it is for; age -1 = not rated
std::pair<int, QStringList> ageRating(const App &a)
{
    if (!a.rated) return {-1, {}};
    int age = 0;
    QStringList notes;
    for (const RatingInfo &r : kRatings) {
        const QString v = a.rating.value(QLatin1String(r.id));
        const int level = v == "mild"_L1 ? 0 : v == "moderate"_L1 ? 1 : v == "intense"_L1 ? 2 : -1;
        if (level < 0) continue;
        age = std::max(age, r.ages[level]);
        if (r.ages[level] > 0) notes.append(ratingText(QLatin1String(r.id)));
    }
    return {age, notes};
}

// the finer freedesktop categories with a readable name
const QHash<QString, QString> &subcategoryNames()
{
    static const QHash<QString, QString> names = {
        // internet
        {u"WebBrowser"_s, i18n("Web browsers")}, {u"Email"_s, i18n("Email")}, {u"Chat"_s, i18n("Chat")},
        {u"InstantMessaging"_s, i18n("Messengers")}, {u"IRCClient"_s, i18n("IRC")}, {u"VideoConference"_s, i18n("Video calls")},
        {u"Telephony"_s, i18n("Telephony")}, {u"FileTransfer"_s, i18n("File transfer")}, {u"P2P"_s, i18n("Peer to peer")},
        {u"Feed"_s, i18n("News feeds")}, {u"News"_s, i18n("News")}, {u"RemoteAccess"_s, i18n("Remote access")},
        {u"Dialup"_s, i18n("Dial-up")}, {u"WebDevelopment"_s, i18n("Web development")},
        // multimedia
        {u"Player"_s, i18n("Players")}, {u"Music"_s, i18n("Music")}, {u"AudioVideoEditing"_s, i18n("Audio and video editing")},
        {u"Recorder"_s, i18n("Recorders")}, {u"Mixer"_s, i18n("Mixers")}, {u"Sequencer"_s, i18n("Sequencers")},
        {u"Midi"_s, i18n("MIDI")}, {u"TV"_s, i18n("TV")}, {u"DiscBurning"_s, i18n("Disc burning")}, {u"Tuner"_s, i18n("Tuners")},
        // graphics
        {u"2DGraphics"_s, i18n("2D graphics")}, {u"3DGraphics"_s, i18n("3D graphics")}, {u"RasterGraphics"_s, i18n("Painting and pixels")},
        {u"VectorGraphics"_s, i18n("Vector graphics")}, {u"Photography"_s, i18n("Photography")}, {u"Viewer"_s, i18n("Viewers")},
        {u"Scanning"_s, i18n("Scanning")}, {u"OCR"_s, i18n("Text recognition")}, {u"Publishing"_s, i18n("Publishing")},
        // games
        {u"ActionGame"_s, i18n("Action")}, {u"AdventureGame"_s, i18n("Adventure")}, {u"ArcadeGame"_s, i18n("Arcade")},
        {u"BoardGame"_s, i18n("Board games")}, {u"BlocksGame"_s, i18n("Blocks")}, {u"CardGame"_s, i18n("Card games")},
        {u"Emulator"_s, i18n("Emulators")}, {u"KidsGame"_s, i18n("For children")}, {u"LogicGame"_s, i18n("Logic")},
        {u"RolePlaying"_s, i18n("Role playing")}, {u"Shooter"_s, i18n("Shooters")}, {u"Simulation"_s, i18n("Simulation")},
        {u"SportsGame"_s, i18n("Sports games")}, {u"StrategyGame"_s, i18n("Strategy")}, {u"LauncherStore"_s, i18n("Game launchers")},
        // office
        {u"WordProcessor"_s, i18n("Word processors")}, {u"Spreadsheet"_s, i18n("Spreadsheets")}, {u"Presentation"_s, i18n("Presentations")},
        {u"Calendar"_s, i18n("Calendars")}, {u"ContactManagement"_s, i18n("Contacts")}, {u"Database"_s, i18n("Databases")},
        {u"Dictionary"_s, i18n("Dictionaries")}, {u"Finance"_s, i18n("Finance")}, {u"ProjectManagement"_s, i18n("Project management")},
        {u"Chart"_s, i18n("Charts")}, {u"Viewer"_s, i18n("Viewers")},
        // development
        {u"IDE"_s, i18n("IDEs")}, {u"TextEditor"_s, i18n("Text editors")}, {u"Debugger"_s, i18n("Debuggers")},
        {u"GUIDesigner"_s, i18n("Interface design")}, {u"RevisionControl"_s, i18n("Version control")}, {u"Translation"_s, i18n("Translation")},
        {u"Profiling"_s, i18n("Profiling")}, {u"Building"_s, i18n("Building")},
        // education and science
        {u"Languages"_s, i18n("Languages")}, {u"Math"_s, i18n("Maths")}, {u"Astronomy"_s, i18n("Astronomy")},
        {u"Biology"_s, i18n("Biology")}, {u"Chemistry"_s, i18n("Chemistry")}, {u"Physics"_s, i18n("Physics")},
        {u"Geography"_s, i18n("Geography")}, {u"Geology"_s, i18n("Geology")}, {u"History"_s, i18n("History")},
        {u"ComputerScience"_s, i18n("Computer science")}, {u"Electronics"_s, i18n("Electronics")}, {u"Engineering"_s, i18n("Engineering")},
        {u"Robotics"_s, i18n("Robotics")}, {u"MedicalSoftware"_s, i18n("Medicine")}, {u"DataVisualization"_s, i18n("Data visualisation")},
        {u"ArtificialIntelligence"_s, i18n("Artificial intelligence")}, {u"NumericalAnalysis"_s, i18n("Numerical analysis")},
        {u"Literature"_s, i18n("Literature")}, {u"Music"_s, i18n("Music")}, {u"Art"_s, i18n("Art")}, {u"Sports"_s, i18n("Sports")},
        // utilities and system
        {u"Archiving"_s, i18n("Archives")}, {u"Compression"_s, i18n("Compression")}, {u"Calculator"_s, i18n("Calculators")},
        {u"Clock"_s, i18n("Clocks")}, {u"Accessibility"_s, i18n("Accessibility")}, {u"FileTools"_s, i18n("File tools")},
        {u"FileManager"_s, i18n("File managers")}, {u"TerminalEmulator"_s, i18n("Terminals")}, {u"Security"_s, i18n("Security")},
        {u"Monitor"_s, i18n("Monitoring")}, {u"PackageManager"_s, i18n("Package managers")}, {u"Filesystem"_s, i18n("File systems")},
        {u"HardwareSettings"_s, i18n("Hardware")}, {u"Printing"_s, i18n("Printing")}, {u"Documentation"_s, i18n("Documentation")},
        {u"Maps"_s, i18n("Maps")}, {u"Network"_s, i18n("Network")},
    };
    return names;
}

// ------------------------------------------------------------------------
// what a Flatpak may do, from the [Context] and bus policies of its
// metadata; level 0 harmless, 1 worth knowing, 2 reaches far
QVariantList readPermissions(const QString &metadata, int &sandbox)
{
    QHash<QString, QStringList> context;
    QStringList sessionTalk, systemTalk;
    bool sessionBusAll = false, systemBusAll = false;
    QString group;
    for (const QString &raw : metadata.split(u'\n')) {
        const QString line = raw.trimmed();
        if (line.startsWith(u'[')) {
            group = line;
            continue;
        }
        const int eq = line.indexOf(u'=');
        if (eq < 0) continue;
        const QString key = line.left(eq), value = line.mid(eq + 1);
        if (group == "[Context]"_L1) {
            context.insert(key, value.split(u';', Qt::SkipEmptyParts));
        } else if (group == "[Session Bus Policy]"_L1 && value == "talk"_L1) {
            sessionTalk.append(key);
        } else if (group == "[System Bus Policy]"_L1 && value == "talk"_L1) {
            systemTalk.append(key);
        }
    }
    const QStringList shared = context.value(u"shared"_s), sockets = context.value(u"sockets"_s), devices = context.value(u"devices"_s);
    const QStringList files = context.value(u"filesystems"_s);
    sessionBusAll = sockets.contains(u"session-bus"_s);
    systemBusAll = sockets.contains(u"system-bus"_s);

    QVariantList out;
    auto add = [&out](const QString &icon, const QString &title, const QString &detail, int level) {
        out.append(QVariantMap{{u"icon"_s, icon}, {u"title"_s, title}, {u"detail"_s, detail}, {u"level"_s, level}});
    };

    // files
    auto has = [&files](const QString &name) {
        return std::any_of(files.begin(), files.end(), [&name](const QString &f) { return f == name || f.startsWith(name + u':'); });
    };
    auto readOnly = [&files](const QString &name) {
        return std::any_of(files.begin(), files.end(), [&name](const QString &f) { return f == name + u":ro"_s; });
    };
    if (has(u"host"_s) || has(u"host-os"_s) || has(u"host-etc"_s)) {
        add(u"drive-harddisk-symbolic"_s, i18n("All files"), readOnly(u"host"_s) ? i18n("Can read every file on this computer") : i18n("Can read and change every file on this computer"), 2);
    } else if (has(u"home"_s) || has(u"~"_s)) {
        add(u"user-home-symbolic"_s, i18n("Your home folder"), readOnly(u"home"_s) ? i18n("Can read all your own files") : i18n("Can read and change all your own files"), 2);
    } else {
        QStringList folders;
        static const QList<std::pair<QString, QString>> xdg = {
            {u"xdg-download"_s, i18n("Downloads")}, {u"xdg-documents"_s, i18n("Documents")}, {u"xdg-pictures"_s, i18n("Pictures")},
            {u"xdg-music"_s, i18n("Music")},        {u"xdg-videos"_s, i18n("Videos")},        {u"xdg-desktop"_s, i18n("Desktop")},
        };
        for (const auto &[key, name] : xdg)
            if (has(key)) folders.append(name);
        const bool others = std::any_of(files.begin(), files.end(), [](const QString &f) {
            const QString path = f.section(u':', 0, 0);
            if (path.startsWith(u'/')) return !path.startsWith("/run"_L1) && !path.startsWith("/tmp"_L1);
            // a whole xdg folder of other apps' data or settings; a subfolder of
            // them (its own settings, themes) is harmless
            return path.startsWith("~/"_L1) || path == "xdg-data"_L1 || path == "xdg-config"_L1 || path == "xdg-cache"_L1;
        });
        if (!folders.isEmpty()) add(u"folder-documents-symbolic"_s, i18n("Some folders"), folders.join(u", "_s), 1);
        if (others) add(u"folder-symbolic"_s, i18n("Other folders"), i18n("Can use folders outside its own space"), 1);
    }

    if (shared.contains(u"network"_s)) add(u"network-wireless-symbolic"_s, i18n("Network"), i18n("Can reach the internet and the local network"), 0);
    if (devices.contains(u"all"_s)) {
        add(u"camera-web-symbolic"_s, i18n("All devices"), i18n("Webcam, microphone, controllers and USB devices"), 1);
    } else {
        QStringList dev;
        if (devices.contains(u"input"_s)) dev.append(i18n("controllers"));
        if (devices.contains(u"usb"_s)) dev.append(i18n("USB devices"));
        if (devices.contains(u"kvm"_s)) dev.append(i18n("virtual machines"));
        if (!dev.isEmpty()) add(u"input-gaming-symbolic"_s, i18n("Devices"), dev.join(u", "_s), 1);
    }
    if (sockets.contains(u"pulseaudio"_s)) add(u"audio-volume-high-symbolic"_s, i18n("Sound"), i18n("Can play sound and may record from the microphone"), 0);
    if (sockets.contains(u"x11"_s) && !sockets.contains(u"wayland"_s)) {
        add(u"video-display-symbolic"_s, i18n("Old display system (X11)"), i18n("Could see what other X11 windows show and what is typed there"), 2);
    }
    if (sockets.contains(u"ssh-auth"_s)) add(u"dialog-password-symbolic"_s, i18n("SSH keys"), i18n("Can use your SSH keys"), 1);
    if (sockets.contains(u"gpg-agent"_s)) add(u"channel-secure-symbolic"_s, i18n("GPG keys"), i18n("Can use your GPG keys"), 1);
    if (sockets.contains(u"pcsc"_s)) add(u"auth-sim-symbolic"_s, i18n("Smart cards"), QString(), 0);
    if (sockets.contains(u"cups"_s)) add(u"printer-symbolic"_s, i18n("Printers"), QString(), 0);
    if (sessionTalk.contains(u"org.freedesktop.Flatpak"_s)) {
        add(u"utilities-terminal-symbolic"_s, i18n("Runs programs outside its sandbox"), i18n("Can start any command on this computer"), 2);
    }
    if (sessionTalk.contains(u"org.freedesktop.secrets"_s)) add(u"dialog-password-symbolic"_s, i18n("Password store"), i18n("Can read saved passwords"), 1);
    if (sessionBusAll || systemBusAll) {
        add(u"emblem-system-symbolic"_s, i18n("System services"), i18n("Can talk to every service of your session or the system"), 2);
    } else if (!systemTalk.isEmpty()) {
        add(u"emblem-system-symbolic"_s, i18n("System services"), systemTalk.join(u", "_s), 1);
    }
    if (shared.contains(u"ipc"_s) && out.isEmpty()) {
        // only shared memory for X11: nothing worth showing
    }

    int worst = 0;
    for (const QVariant &v : std::as_const(out)) worst = std::max(worst, v.toMap().value(u"level"_s).toInt());
    sandbox = worst;
    if (out.isEmpty()) add(u"security-high-symbolic"_s, i18n("No special permissions"), i18n("Runs fully in its sandbox"), 0);
    return out;
}

QString sizeText(qint64 bytes)
{
    return bytes > 0 ? QLocale().formattedDataSize(bytes) : QString();
}

// asks PackageKit to install the downloaded updates while the computer
// restarts; the error, or "" when it worked
// (asynchronous: the call can take minutes; the window stays alive)
void triggerOffline(QObject *context, std::function<void(const QString &)> done)
{
    auto msg = QDBusMessage::createMethodCall(kPk, kPkPath, u"org.freedesktop.PackageKit.Offline"_s, u"Trigger"_s);
    msg << u"reboot"_s;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), context);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, context, [w, done = std::move(done)] {
        w->deleteLater();
        const QDBusPendingReply<> r = *w;
        done(r.isError() ? (r.error().message().isEmpty() ? r.error().name() : r.error().message()) : QString());
    });
}

// tests: a job that never reports anything (the watchdog must end it)
class HangJob : public Job
{
    Q_OBJECT
public:
    void start() override {}
};

// ------------------------------------------------------------------------
// install or remove a distribution package
class PackageJob : public Job
{
    Q_OBJECT
public:
    QString package;
    void cancel() override
    {
        Job::cancel();
        if (m_tx) m_tx->cancel();
    }
    void start() override
    {
        status = action == "install"_L1 ? i18n("Looking up the package…") : i18n("Preparing…");
        Q_EMIT changed();
        auto *t = new PkTransaction(this);
        m_tx = t;
        if (!t->valid()) return fail(t->error());
        auto ids = std::make_shared<QStringList>();
        connect(t, &PkTransaction::package, this, [ids](uint, const QString &id, const QString &) { ids->append(id); });
        connect(t, &PkTransaction::done, this, [this, t, ids](bool ok) {
            t->deleteLater();
            if (cancelled) return fail({});
            if (!ok || ids->isEmpty()) return fail(ok ? i18n("The package %1 was not found.", package) : t->error());
            run(pickPackage(*ids));
        });
        const quint64 filter = action == "install"_L1 ? (kFilterNotInstalled | kFilterNewest) : kFilterInstalled;
        t->call(u"Resolve"_s, {QVariant::fromValue(filter), QStringList{package}});
    }

private:
    void run(const QString &id)
    {
        status = action == "install"_L1 ? i18n("Installing…") : i18n("Removing…");
        Q_EMIT changed();
        auto *t = new PkTransaction(this);
        m_tx = t;
        if (!t->valid()) return fail(t->error());
        connect(t, &PkTransaction::percentage, this, [this](int p) { advance(p); });
        connect(t, &PkTransaction::done, this, [this, t](bool ok) {
            t->deleteLater();
            if (ok) Q_EMIT finished(true, {});
            else fail(t->error());
        });
        if (action == "install"_L1) t->call(u"InstallPackages"_s, {QVariant::fromValue(kFlagOnlyTrusted), QStringList{id}});
        // never take other packages along: an app that others need stays
        else t->call(u"RemovePackages"_s, {QVariant::fromValue(quint64(0)), QStringList{id}, false, false});
    }
    void fail(const QString &message)
    {
        Q_EMIT finished(false, cancelled ? i18n("Cancelled.") : message.isEmpty() ? i18n("PackageKit did not say why.") : message);
    }
    QPointer<PkTransaction> m_tx;
};

// ------------------------------------------------------------------------
// the flatpak tool; progress read from its output
class FlatpakJob : public Job
{
    Q_OBJECT
public:
    QStringList arguments;
    void cancel() override
    {
        Job::cancel();
        if (m_proc.state() != QProcess::NotRunning) m_proc.terminate();
    }
    void start() override
    {
        status = action == "install"_L1 ? i18n("Downloading…")
            : action == "remove"_L1     ? i18n("Removing…")
            : keys.size() == 1          ? i18n("Updating…")
                                        : i18n("Updating apps…");
        Q_EMIT changed();
        connect(&m_proc, &QProcess::readyReadStandardOutput, this, [this] { read(m_proc.readAllStandardOutput()); });
        connect(&m_proc, &QProcess::readyReadStandardError, this, [this] { m_err += QString::fromUtf8(m_proc.readAllStandardError()); });
        connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus st) {
            if (st == QProcess::NormalExit && code == 0) Q_EMIT finished(true, {});
            else Q_EMIT finished(false, cancelled ? i18n("Cancelled.") : m_err.trimmed().section(u'\n', -1).trimmed());
        });
        connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) Q_EMIT finished(false, i18n("The flatpak tool could not be started."));
        });
        m_proc.start(u"flatpak"_s, arguments);
    }

private:
    // flatpak counts its steps ("Installing 2/3…") and each one from 0 to
    // 100 %: together they make one progress over the whole job
    void read(const QByteArray &chunk)
    {
        static const QRegularExpression step(u"(\\d+)/(\\d+)\\s*(?:…|\\.\\.\\.)"_s);
        static const QRegularExpression percent(u"(\\d{1,3})%"_s);
        const QString text = QString::fromUtf8(chunk);
        auto steps = step.globalMatch(text);
        while (steps.hasNext()) {
            const auto m = steps.next();
            const int n = m.captured(1).toInt(), total = m.captured(2).toInt();
            if (total > 0 && n >= 1 && n <= total) {
                m_step = n;
                m_steps = total;
            }
        }
        int p = -1;
        auto it = percent.globalMatch(text);
        while (it.hasNext()) p = it.next().captured(1).toInt();
        if (p < 0 || p > 100) return;
        advance(((m_step - 1) * 100 + p) / std::max(1, m_steps));
    }
    int m_step = 1;
    int m_steps = 1;
    QProcess m_proc;
    QString m_err;
};

// ------------------------------------------------------------------------
// all updates: Flatpaks right away, packages downloaded and installed at
// the next restart (offline, like Discover does it on Fedora)
class UpdateJob : public Job
{
    Q_OBJECT
public:
    // the Flatpaks to update, per installation ("--user", "--system")
    QHash<QString, QStringList> flatpaks;
    bool packages = false;
    // false for automatic runs: PackageKit must not pop up a password question
    bool interactive = true;
    // the package ids of the updates that were shown: only these are installed,
    // not whatever PackageKit lists at the moment the job runs
    QStringList packageIds;
    // the update keys of each step ("--user", "--system", "packages"), so a
    // step that fails marks only its own updates as failed
    QHash<QString, QStringList> stepKeys;
    void start() override
    {
        m_steps.clear();
        for (const QString &where : {u"--user"_s, u"--system"_s}) {
            if (!flatpaks.value(where).isEmpty()) m_steps.append(where);
        }
        if (packages) m_steps.append(u"packages"_s);
        m_total = std::max<int>(1, m_steps.size());
        step();
    }
    // stops the part that runs; the parts that are left are not started
    void cancel() override
    {
        Job::cancel();
        if (m_childJob) m_childJob->cancel();
        if (m_childTx) m_childTx->cancel();
    }

private:
    void step()
    {
        if (cancelled && !m_steps.isEmpty()) {
            m_steps.clear();
            m_errors.append(i18n("Cancelled."));
        }
        if (m_steps.isEmpty()) {
            Q_EMIT finished(m_errors.isEmpty(), m_errors.join(u'\n'));
            return;
        }
        const QString s = m_steps.takeFirst();
        m_done = m_total - m_steps.size() - 1;
        if (s == "packages"_L1) return updatePackages();
        status = i18n("Updating apps…");
        Q_EMIT changed();
        auto *job = new FlatpakJob;
        job->setParent(this);
        m_childJob = job;
        job->action = u"update"_s;
        job->arguments = QStringList{u"update"_s, s, u"-y"_s, u"--noninteractive"_s} + (downloadOnly ? QStringList{u"--no-deploy"_s} : QStringList())
            + flatpaks.value(s);
        connect(job, &Job::changed, this, [this, job] { part(job->progress); });
        connect(job, &Job::finished, this, [this, job, s](bool ok, const QString &msg) {
            job->deleteLater();
            if (!ok) failStep(s, msg);
            step();
        });
        job->start();
    }
    void failStep(const QString &s, const QString &msg)
    {
        const QString text = msg.isEmpty() ? i18n("The update did not work.") : msg;
        m_errors.append(text);
        for (const QString &k : stepKeys.value(s)) keyErrors.insert(k, text);
    }
    // a step's own progress as part of the whole
    void part(int p)
    {
        if (p >= 0) advance((m_done * 100 + p) / m_total);
    }
    int m_total = 1;
    int m_done = 0;
    void updatePackages()
    {
        status = i18n("Looking for system updates…");
        Q_EMIT changed();
        auto *t = new PkTransaction(this, interactive);
        m_childTx = t;
        if (!t->valid()) {
            failStep(u"packages"_s, t->error());
            return step();
        }
        auto ids = std::make_shared<QStringList>();
        connect(t, &PkTransaction::package, this, [ids](uint, const QString &id, const QString &) { ids->append(id); });
        connect(t, &PkTransaction::done, this, [this, t, ids](bool ok) {
            t->deleteLater();
            if (!ok) failStep(u"packages"_s, t->error());
            if (!ok || ids->isEmpty() || cancelled) return step();
            if (packageIds.isEmpty()) return download(*ids);
            QStringList use;
            for (const QString &id : std::as_const(packageIds))
                if (ids->contains(id)) use.append(id);
            // updates of the list that changed meanwhile: said at the end
            m_changed = use.size() < packageIds.size();
            if (use.isEmpty()) {
                failStep(u"packages"_s, i18n("The updates changed since the check. Check again."));
                return step();
            }
            download(use);
        });
        t->call(u"GetUpdates"_s, {QVariant::fromValue(quint64(0))});
    }
    void download(const QStringList &ids)
    {
        status = offline || downloadOnly ? i18n("Downloading system updates…") : i18n("Installing system updates…");
        Q_EMIT changed();
        auto *t = new PkTransaction(this, interactive);
        m_childTx = t;
        if (!t->valid()) {
            failStep(u"packages"_s, t->error());
            return step();
        }
        connect(t, &PkTransaction::percentage, this, [this](int p) { part(p); });
        connect(t, &PkTransaction::done, this, [this, t](bool ok) {
            t->deleteLater();
            if (!ok) {
                failStep(u"packages"_s, t->error());
                return step();
            }
            if (m_changed) failStep(u"packages"_s, i18n("Some updates changed since the check and were left out. Check again."));
            // installed already, or only fetched for later
            if (!offline || downloadOnly) return step();
            // install them while the computer restarts
            triggerOffline(this, [this](const QString &error) {
                if (!error.isEmpty()) failStep(u"packages"_s, error);
                else restartNeeded = true;
                step();
            });
        });
        const quint64 flags = offline || downloadOnly ? kFlagOnlyTrusted | kFlagOnlyDownload : kFlagOnlyTrusted;
        t->call(u"UpdatePackages"_s, {QVariant::fromValue(flags), ids});
    }
    QStringList m_steps;
    QStringList m_errors;
    bool m_changed = false;
    QPointer<Job> m_childJob;
    QPointer<PkTransaction> m_childTx;
};

// ------------------------------------------------------------------------
// one system package, in the same way as all updates: downloaded now and
// installed while the computer restarts (PackageKit's offline update).
// PackageKit installs at the restart what was prepared last, so the
// packages that were already prepared (and still are updates) are
// downloaded again with it – they come from the cache – and stay part of
// the update.
class OfflinePackageJob : public Job
{
    Q_OBJECT
public:
    QString packageId; // name;version;arch;repo
    QStringList stillUpdates; // ids of all current updates
    void start() override
    {
        status = offline ? i18n("Downloading…") : i18n("Installing…");
        Q_EMIT changed();
        if (!offline) return update({packageId});
        // what is prepared already (asked without waiting; no answer: only this one)
        auto msg = QDBusMessage::createMethodCall(kPk, kPkPath, u"org.freedesktop.PackageKit.Offline"_s, u"GetPrepared"_s);
        Async::call(this, QDBusConnection::systemBus(), msg, [this](const Async::Reply &prepared) {
            QStringList ids{packageId};
            if (prepared.ok) {
                for (const QString &id : prepared.value<QStringList>())
                    if (id != packageId && stillUpdates.contains(id)) ids.append(id);
            }
            update(ids);
        }, 10000);
    }

private:
    void update(const QStringList &ids)
    {
        if (cancelled) return Q_EMIT finished(false, i18n("Cancelled."));
        auto *t = new PkTransaction(this);
        if (!t->valid()) return fail(t->error());
        connect(t, &PkTransaction::percentage, this, [this](int p) { advance(p); });
        // done() can come twice (a D-Bus error, then Finished)
        auto over = std::make_shared<bool>(false);
        connect(t, &PkTransaction::done, this, [this, t, over](bool ok) {
            t->deleteLater();
            if (*over) return;
            *over = true;
            if (!ok) return fail(t->error());
            // installed right away: done
            if (!offline) return Q_EMIT finished(true, {});
            triggerOffline(this, [this](const QString &error) {
                if (!error.isEmpty()) return fail(error);
                restartNeeded = true;
                Q_EMIT finished(true, {});
            });
        });
        t->call(u"UpdatePackages"_s, {QVariant::fromValue(offline ? kFlagOnlyTrusted | kFlagOnlyDownload : kFlagOnlyTrusted), ids});
    }

private:
    void fail(const QString &message) { Q_EMIT finished(false, message.isEmpty() ? i18n("PackageKit did not say why.") : message); }
};
}

QString Job::finishingText()
{
    return i18n("Finishing…");
}

// ==========================================================================

Store::Store(QObject *parent, bool catalogue)
    : QObject(parent)
{
    s_instance = this;
    m_test = catalogue && !TEST_ENV("REBREEZE_STORE_TEST").isEmpty();
    m_policy = UpdatePolicy::read();
    // minutes without a sign of life before a job is given up (tests: milliseconds)
    m_jobTimeout = TEST_ENV("REBREEZE_STORE_JOB_TIMEOUT_MS").toInt();
    if (m_jobTimeout <= 0) m_jobTimeout = 60 * 60 * 1000;
    m_restartNeeded = UpdatePolicy::restartNeeded();
    if (!catalogue) {
        m_loading = false;
        return;
    }
    // the user's languages as AppStream writes them: de_DE, de
    QStringList languages;
    for (QString l : QLocale().uiLanguages()) {
        l.replace(u'-', u'_');
        if (!languages.contains(l)) languages.append(l);
        const QString base = l.section(u'_', 0, 0);
        if (!languages.contains(base)) languages.append(base);
    }
    languages.removeAll(u"en"_s);
    languages.removeAll(u"en_US"_s);
    auto *thread = QThread::create([this, languages] {
        QList<App> apps = Catalog::load(languages);
        QMetaObject::invokeMethod(this, [this, apps = std::move(apps)]() mutable { loaded(std::move(apps)); }, Qt::QueuedConnection);
    });
    connect(thread, &QThread::finished, thread, &QObject::deleteLater);
    thread->start();
}

Store *Store::instance()
{
    return s_instance;
}

void Store::loaded(QList<App> apps)
{
    m_apps = std::move(apps);
    m_index.clear();
    for (int i = 0; i < m_apps.size(); ++i) {
        m_index.insert(m_apps.at(i).id, i);
        for (const QString &alias : m_apps.at(i).aliases)
            if (!m_index.contains(alias)) m_index.insert(alias, i);
    }
    readInstalled();
    m_loading = false;
    Q_EMIT loadingChanged();
}

namespace
{
// Waits for a process once: `done(ok, missing)` is called when it finishes
// (ok = exit code 0), when the program cannot start (missing) or after
// `timeoutMs` (the process is killed). The process is deleted afterwards.
void watchProcess(QProcess *p, int timeoutMs, std::function<void(bool ok, bool missing)> done)
{
    auto over = std::make_shared<bool>(false);
    auto finish = [p, over, done](bool ok, bool missing) {
        if (*over) return;
        *over = true;
        done(ok, missing);
        p->deleteLater();
    };
    QObject::connect(p, &QProcess::finished, p, [p, finish](int code, QProcess::ExitStatus status) {
        finish(status == QProcess::NormalExit && code == 0, false);
        Q_UNUSED(p)
    });
    QObject::connect(p, &QProcess::errorOccurred, p, [finish](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) finish(false, true);
    });
    QTimer::singleShot(timeoutMs, p, [p] {
        if (p->state() != QProcess::NotRunning) p->kill();
    });
}
// a flatpak call that hangs (network, a locked installation) must not keep the check going
constexpr int kFlatpakTimeout = 120000;
}

void Store::reload()
{
    readInstalled();
}

// what is installed: Flatpaks from their folders, packages from rpm
void Store::readInstalled()
{
    const QSet<QString> userApps = [] {
        const auto l = QDir(flatpakHome() + u"/app"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        return QSet<QString>(l.begin(), l.end());
    }();
    const QSet<QString> systemApps = [] {
        const auto l = QDir(u"/var/lib/flatpak/app"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        return QSet<QString>(l.begin(), l.end());
    }();

    auto apply = [this, userApps, systemApps] {
        for (App &a : m_apps) {
            for (Offer &o : a.offers) {
                if (o.kind == "flatpak"_L1) {
                    o.installed = userApps.contains(o.ref) || systemApps.contains(o.ref);
                    o.installation = userApps.contains(o.ref) ? u"user"_s : u"system"_s;
                } else {
                    o.installed = m_rpms.contains(o.ref);
                }
            }
        }
        Q_EMIT installedChanged();
    };
    // the Flatpaks right away, the packages once rpm has answered (it can take
    // seconds: the window must not wait for it)
    apply();
    if (m_rpmQuery) return; // one already asks; it answers for both
    auto *rpm = new QProcess(this);
    m_rpmQuery = rpm;
    watchProcess(rpm, 30000, [this, rpm, apply](bool ok, bool) {
        m_rpmQuery = nullptr;
        if (!ok) return;
        const auto names = QString::fromUtf8(rpm->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
        m_rpms = QSet<QString>(names.begin(), names.end());
        apply();
    });
    rpm->start(u"rpm"_s, {u"-qa"_s, u"--qf"_s, u"%{NAME}\n"_s});
}

int Store::installedCount() const
{
    return std::count_if(m_apps.begin(), m_apps.end(), [](const App &a) { return a.installed(); });
}

QString Store::sourceName(const QString &origin) const
{
    if (origin == "flathub"_L1) return u"Flathub"_s;
    if (origin == "fedora"_L1) return u"Fedora"_s;
    if (origin.startsWith("rpmfusion"_L1)) return u"RPM Fusion"_s;
    if (origin.isEmpty()) return i18n("Other");
    return origin;
}

QString Store::appName(const QString &id) const
{
    const int i = indexOf(id);
    return i < 0 ? id : m_apps.at(i).name;
}

QVariantMap Store::app(const QString &id) const
{
    const int i = indexOf(id);
    if (i < 0) return {};
    const App &a = m_apps.at(i);
    QVariantList offers;
    int installedOffer = -1;
    for (int k = 0; k < a.offers.size(); ++k) {
        const Offer &o = a.offers.at(k);
        if (o.installed && installedOffer < 0) installedOffer = k;
        offers.append(QVariantMap{
            {u"kind"_s, o.kind},
            {u"origin"_s, o.origin},
            {u"source"_s, sourceName(o.origin)},
            {u"label"_s, o.kind == "flatpak"_L1 ? i18n("%1 (Flatpak)", sourceName(o.origin)) : i18n("%1 (package)", sourceName(o.origin))},
            {u"version"_s, o.version},
            {u"installed"_s, o.installed},
            {u"ref"_s, o.ref},
        });
    }
    QStringList mains;
    for (const QString &c : a.categories) {
        const QString m = Catalog::mainCategory(c);
        if (!m.isEmpty() && !mains.contains(m)) mains.append(m);
    }
    // the finer categories with a name, for the chips on the page
    QVariantList subs;
    for (const QString &c : a.categories) {
        const QString n = subcategoryNames().value(c);
        if (n.isEmpty()) continue;
        subs.append(QVariantMap{{u"id"_s, c}, {u"name"_s, n}, {u"category"_s, mains.value(0)}});
    }
    // links in a fixed order
    static const QList<std::pair<QString, QString>> linkTypes = {
        {u"homepage"_s, u"internet-services"_s}, {u"help"_s, u"help-contents"_s},  {u"faq"_s, u"help-about"_s},
        {u"bugtracker"_s, u"tools-report-bug"_s}, {u"donation"_s, u"love"_s},       {u"contribute"_s, u"system-users"_s},
        {u"translate"_s, u"globe"_s},             {u"vcs-browser"_s, u"vcs-normal"_s}, {u"contact"_s, u"mail-message"_s},
    };
    const QHash<QString, QString> linkNames = {
        {u"homepage"_s, i18n("Website")},       {u"help"_s, i18n("Help")},           {u"faq"_s, i18n("Questions and answers")},
        {u"bugtracker"_s, i18n("Report a problem")}, {u"donation"_s, i18n("Donate")}, {u"contribute"_s, i18n("Get involved")},
        {u"translate"_s, i18n("Help translate")}, {u"vcs-browser"_s, i18n("Source code")}, {u"contact"_s, i18n("Contact")},
    };
    QVariantList links;
    for (const auto &[type, icon] : linkTypes) {
        const QString url = a.urls.value(type);
        if (url.isEmpty()) continue;
        links.append(QVariantMap{{u"type"_s, type}, {u"name"_s, linkNames.value(type)}, {u"icon"_s, icon}, {u"url"_s, url},
                                 {u"host"_s, QUrl(url).host().remove(QRegularExpression(u"^www\\."_s))}});
    }
    QVariantList releases;
    for (const Release &r : a.releases) {
        releases.append(QVariantMap{
            {u"version"_s, r.version},
            {u"date"_s, r.timestamp ? QDateTime::fromSecsSinceEpoch(r.timestamp) : QVariant()},
            {u"description"_s, r.description},
            {u"url"_s, r.url},
        });
    }
    const auto [age, ratingNotes] = ageRating(a);
    const QString lic = a.license;
    const bool free = !lic.isEmpty() && !lic.contains("LicenseRef-proprietary"_L1) && !lic.contains("LicenseRef-Proprietary"_L1);
    return {
        {u"id"_s, a.id},
        {u"name"_s, a.name},
        {u"summary"_s, a.summary},
        {u"description"_s, a.description},
        {u"developer"_s, a.developer},
        {u"icon"_s, a.icon},
        {u"license"_s, a.license},
        {u"homepage"_s, a.homepage},
        {u"categories"_s, mains},
        {u"screenshots"_s, a.screenshots},
        {u"screenshotsFull"_s, a.screenshotsFull},
        {u"released"_s, a.released ? QDateTime::fromSecsSinceEpoch(a.released) : QVariant()},
        {u"offers"_s, offers},
        {u"installed"_s, installedOffer >= 0},
        {u"installedOffer"_s, installedOffer},
        {u"subcategories"_s, subs},
        {u"links"_s, links},
        {u"releases"_s, releases},
        {u"age"_s, age},
        {u"ratingNotes"_s, ratingNotes},
        {u"freeLicense"_s, free},
        {u"projectGroup"_s, a.projectGroup},
        {u"verified"_s, a.verified},
        {u"languages"_s, a.languages},
        {u"localized"_s, a.localized},
        {u"mimeTypes"_s, a.mimeTypes},
        {u"runtime"_s, a.runtime.section(u'/', 0, 0) + (a.runtime.isEmpty() ? QString() : u" "_s + a.runtime.section(u'/', 2, 2))},
        {u"desktopId"_s, a.desktopId},
    };
}

QVariantList Store::subcategories(const QString &category) const
{
    QHash<QString, int> counts;
    for (const App &a : m_apps) {
        const bool inside = category.isEmpty() || category == "all"_L1
            || std::any_of(a.categories.begin(), a.categories.end(), [&category](const QString &c) { return Catalog::mainCategory(c) == category; });
        if (!inside) continue;
        for (const QString &c : a.categories)
            if (subcategoryNames().contains(c)) ++counts[c];
    }
    QList<std::pair<QString, int>> list;
    for (auto it = counts.cbegin(); it != counts.cend(); ++it)
        if (it.value() >= 5) list.append({it.key(), it.value()});
    std::sort(list.begin(), list.end(), [](const auto &x, const auto &y) { return x.second > y.second; });
    QVariantList out;
    for (const auto &[id, count] : list) out.append(QVariantMap{{u"id"_s, id}, {u"name"_s, subcategoryNames().value(id)}, {u"count"_s, count}});
    return out;
}

// ---- permissions and sizes -----------------------------------------------

void Store::requestDetails(const QString &id, int offerIndex)
{
    const int i = indexOf(id);
    if (i < 0 || offerIndex < 0 || offerIndex >= m_apps.at(i).offers.size()) return;
    const QString key = id + u'|' + QString::number(offerIndex);
    if (m_details.contains(key)) {
        const QVariantMap known = m_details.value(key);
        QTimer::singleShot(0, this, [this, id, offerIndex, known] { Q_EMIT detailsReady(id, offerIndex, known); });
        return;
    }
    const Offer o = m_apps.at(i).offers.at(offerIndex);
    if (o.kind == "flatpak"_L1) flatpakDetails(id, offerIndex, o);
    else packageDetails(id, offerIndex, o);
}

void Store::flatpakDetails(const QString &id, int offerIndex, const Offer &o)
{
    // the remote may be the user's or the system's
    const QString where = userRemote(o.origin) ? u"--user"_s : u"--system"_s;
    auto *meta = new QProcess(this);
    auto *info = new QProcess(this);
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C"_s);
    meta->setProcessEnvironment(env);
    info->setProcessEnvironment(env);
    auto finish = [this, id, offerIndex, meta, info] {
        if (meta->state() != QProcess::NotRunning || info->state() != QProcess::NotRunning) return;
        QVariantMap d;
        int sandbox = 0;
        const QString metadata = QString::fromUtf8(meta->readAllStandardOutput());
        if (meta->exitCode() == 0 && metadata.contains("[Application]"_L1)) {
            d.insert(u"permissions"_s, readPermissions(metadata, sandbox));
            d.insert(u"sandbox"_s, sandbox);
        }
        const QString text = QString::fromUtf8(info->readAllStandardOutput());
        static const QRegularExpression dl(u"Download Size:\\s*(.+)"_s), inst(u"Installed Size:\\s*(.+)"_s);
        if (auto m = dl.match(text); m.hasMatch()) d.insert(u"downloadSize"_s, m.captured(1).trimmed());
        if (auto m = inst.match(text); m.hasMatch()) d.insert(u"installedSize"_s, m.captured(1).trimmed());
        m_details.insert(id + u'|' + QString::number(offerIndex), d);
        Q_EMIT detailsReady(id, offerIndex, d);
        meta->deleteLater();
        info->deleteLater();
    };
    connect(meta, &QProcess::finished, this, finish);
    connect(info, &QProcess::finished, this, finish);
    connect(meta, &QProcess::errorOccurred, this, [meta](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) Q_EMIT meta->finished(1, QProcess::CrashExit);
    });
    connect(info, &QProcess::errorOccurred, this, [info](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) Q_EMIT info->finished(1, QProcess::CrashExit);
    });
    meta->start(u"flatpak"_s, {u"remote-info"_s, where, u"--show-metadata"_s, o.origin, o.ref});
    info->start(u"flatpak"_s, {u"remote-info"_s, where, o.origin, o.ref});
}

void Store::packageDetails(const QString &id, int offerIndex, const Offer &o)
{
    // a package is not in a sandbox: it may do what you may do
    QVariantMap base{
        {u"sandbox"_s, 2},
        {u"permissions"_s, QVariantList{QVariantMap{
            {u"icon"_s, u"security-low-symbolic"_s},
            {u"title"_s, i18n("Not in a sandbox")},
            {u"detail"_s, i18n("A system package can use all your files, devices and the network, like any program you start")},
            {u"level"_s, 2},
        }}},
    };
    // the size from PackageKit: resolve the name, then ask for the details
    auto *resolve = new PkTransaction(this);
    if (!resolve->valid()) {
        resolve->deleteLater();
        m_details.insert(id + u'|' + QString::number(offerIndex), base);
        Q_EMIT detailsReady(id, offerIndex, base);
        return;
    }
    auto ids = std::make_shared<QStringList>();
    connect(resolve, &PkTransaction::package, this, [ids](uint, const QString &pid, const QString &) { ids->append(pid); });
    connect(resolve, &PkTransaction::done, this, [this, resolve, ids, base, id, offerIndex, installed = o.installed](bool) {
        resolve->deleteLater();
        const QString pid = pickPackage(*ids);
        if (pid.isEmpty()) {
            m_details.insert(id + u'|' + QString::number(offerIndex), base);
            Q_EMIT detailsReady(id, offerIndex, base);
            return;
        }
        auto *details = new PkTransaction(this);
        auto result = std::make_shared<QVariantMap>(base);
        connect(details, &PkTransaction::details, this, [result, installed](const QVariantMap &v) {
            const qint64 size = v.value(u"size"_s).toLongLong();
            const qint64 download = v.value(u"download-size"_s).toLongLong();
            if (size > 0) result->insert(u"installedSize"_s, sizeText(size));
            if (download > 0 && !installed) result->insert(u"downloadSize"_s, sizeText(download));
        });
        connect(details, &PkTransaction::done, this, [this, details, result, id, offerIndex](bool) {
            details->deleteLater();
            m_details.insert(id + u'|' + QString::number(offerIndex), *result);
            Q_EMIT detailsReady(id, offerIndex, *result);
        });
        details->call(u"GetDetails"_s, {QStringList{pid}});
    });
    resolve->call(u"Resolve"_s, {QVariant::fromValue(kFilterNewest), QStringList{o.ref}});
}

QStringList Store::featured() const
{
    static const QStringList wanted = {
        u"org.mozilla.firefox"_s,  u"org.kde.krita"_s,           u"org.gimp.GIMP"_s,      u"org.videolan.VLC"_s,  u"com.obsproject.Studio"_s,
        u"org.blender.Blender"_s,  u"org.libreoffice.LibreOffice"_s, u"com.spotify.Client"_s, u"com.discordapp.Discord"_s,
        u"org.kde.kdenlive"_s,     u"org.inkscape.Inkscape"_s,   u"com.valvesoftware.Steam"_s, u"org.mozilla.Thunderbird"_s,
        u"org.signal.Signal"_s,    u"md.obsidian.Obsidian"_s,    u"com.visualstudio.code"_s, u"org.audacityteam.Audacity"_s,
        u"org.telegram.desktop"_s, u"com.bitwarden.desktop"_s,   u"org.kde.digikam"_s,
    };
    QStringList out;
    for (const QString &id : wanted)
        if (m_index.contains(id)) out.append(id);
    return out;
}

QVariantList Store::categories() const
{
    return {
        QVariantMap{{u"id"_s, u"internet"_s}, {u"name"_s, i18n("Internet")}, {u"icon"_s, u"applications-internet"_s}},
        QVariantMap{{u"id"_s, u"multimedia"_s}, {u"name"_s, i18n("Music & video")}, {u"icon"_s, u"applications-multimedia"_s}},
        QVariantMap{{u"id"_s, u"graphics"_s}, {u"name"_s, i18n("Graphics & photos")}, {u"icon"_s, u"applications-graphics"_s}},
        QVariantMap{{u"id"_s, u"games"_s}, {u"name"_s, i18n("Games")}, {u"icon"_s, u"applications-games"_s}},
        QVariantMap{{u"id"_s, u"office"_s}, {u"name"_s, i18n("Office")}, {u"icon"_s, u"applications-office"_s}},
        QVariantMap{{u"id"_s, u"development"_s}, {u"name"_s, i18n("Development")}, {u"icon"_s, u"applications-development"_s}},
        QVariantMap{{u"id"_s, u"education"_s}, {u"name"_s, i18n("Education")}, {u"icon"_s, u"applications-education"_s}},
        QVariantMap{{u"id"_s, u"science"_s}, {u"name"_s, i18n("Science")}, {u"icon"_s, u"applications-science"_s}},
        QVariantMap{{u"id"_s, u"utilities"_s}, {u"name"_s, i18n("Utilities")}, {u"icon"_s, u"applications-utilities"_s}},
        QVariantMap{{u"id"_s, u"system"_s}, {u"name"_s, i18n("System")}, {u"icon"_s, u"applications-system"_s}},
    };
}

// ---- jobs ----------------------------------------------------------------

Job *Store::jobFor(const QString &appId) const
{
    if (m_running && m_running->appId == appId) return m_running;
    for (Job *j : m_queue)
        if (j->appId == appId) return j;
    return nullptr;
}

QVariantList Store::jobs() const
{
    QVariantList out;
    auto add = [&out](const Job *j, bool running) {
        out.append(QVariantMap{
            {u"appId"_s, j->appId},
            {u"action"_s, j->action},
            {u"title"_s, j->title},
            {u"icon"_s, j->icon},
            {u"progress"_s, j->progress},
            {u"status"_s, running ? j->status : i18n("Waiting…")},
            {u"running"_s, running},
            {u"keys"_s, j->keys},
        });
    };
    if (m_running) add(m_running, true);
    for (const Job *j : m_queue) add(j, false);
    return out;
}

void Store::cancel(const QString &appId)
{
    for (int i = 0; i < m_queue.size(); ++i) {
        Job *j = m_queue.at(i);
        if (j->appId != appId) continue;
        m_queue.removeAt(i);
        // updates: the rows go back to "still to do" (no result was made)
        j->deleteLater();
        Q_EMIT jobsChanged();
        return;
    }
    if (m_running && m_running->appId == appId) m_running->cancel();
}

void Store::enqueue(Job *job)
{
    job->setParent(this);
    m_queue.append(job);
    Q_EMIT jobsChanged();
    next();
}

void Store::next()
{
    if (m_running || m_queue.isEmpty()) return;
    Job *job = m_queue.takeFirst();
    m_running = job;
    connect(job, &Job::changed, this, &Store::jobsChanged);
    connect(job, &Job::finished, this, [this, job](bool ok, const QString &said) {
        const QString msg = job->timedOut ? i18n("Nothing happened for a long time, so the job was stopped.") : said;
        const QString name = job->title;
        if (job->restartNeeded && !m_restartPending) {
            m_restartPending = true;
            Q_EMIT restartPendingChanged();
        }
        m_running = nullptr;
        job->deleteLater();
        readInstalled();
        if (job->action == "update"_L1) {
            // every update of the job: done, waiting for the restart, or
            // failed with why (the list stays until it is checked again)
            for (const QString &key : std::as_const(job->keys)) {
                const bool single = job->keys.size() == 1;
                const bool good = single ? ok : !job->keyErrors.contains(key);
                const bool package = updateEntry(key).value(u"kind"_s) == "package"_L1;
                m_updateResults.insert(key, QVariantMap{
                    {u"ok"_s, good && !job->downloadOnly},
                    {u"error"_s, good ? QString() : single ? (msg.isEmpty() ? i18n("The update did not work.") : msg) : job->keyErrors.value(key)},
                    {u"atRestart"_s, good && package && job->offline && !job->downloadOnly},
                    {u"downloaded"_s, good && job->downloadOnly},
                });
            }
            // (the list itself stays as it is: opened rows stay open)
            Q_EMIT updateResultsChanged();
            afterInstall(job, ok);
            if (job->downloadOnly) {
                if (ok) Q_EMIT message(i18n("Updates are downloaded and ready to install."), false);
            } else if (ok && job->keys.size() == 1) {
                Q_EMIT message(job->restartNeeded ? i18n("%1 is ready. It is installed when you restart.", name) : i18n("%1 is up to date.", name), false);
            } else if (ok) {
                Q_EMIT message(job->restartNeeded ? i18n("Updates are ready. They are installed when you restart.") : i18n("Everything is up to date."), false);
            }
        } else if (ok) {
            Q_EMIT message(job->action == "install"_L1 ? i18n("%1 is installed.", name) : i18n("%1 was removed.", name), false);
        }
        if (!ok) Q_EMIT message(msg.isEmpty() ? i18n("%1 did not work.", name) : msg, true);
        Q_EMIT jobsChanged();
        next();
    });
    Q_EMIT jobsChanged();
    // a job that reports nothing for a long time does not hold the queue
    // for ever: asked to stop first, and after a grace period given up
    auto *dog = new QTimer(job);
    dog->setSingleShot(true);
    dog->setInterval(m_jobTimeout);
    connect(job, &Job::changed, dog, qOverload<>(&QTimer::start));
    connect(dog, &QTimer::timeout, job, [this, job] {
        job->timedOut = true;
        job->cancel();
        QTimer::singleShot(std::min(10000, m_jobTimeout), job, [job] { Q_EMIT job->finished(false, {}); });
    });
    dog->start();
    if (m_test && !qobject_cast<HangJob *>(job)) simulate(job);
    else job->start();
}

void Store::testHang()
{
    if (!m_test) return;
    auto *job = new HangJob;
    job->appId = u"test-hang"_s;
    job->action = u"install"_s;
    job->title = u"Hanging job"_s;
    enqueue(job);
}

// tests: a job that only pretends, so nothing is ever installed, updated
// or removed while the pages are tried out
void Store::simulate(Job *job)
{
    job->status = i18n("Downloading…");
    Q_EMIT job->changed();
    auto *tick = new QTimer(job);
    tick->setInterval(150);
    connect(tick, &QTimer::timeout, job, [job, tick] {
        if (job->cancelled) {
            tick->stop();
            for (const QString &k : std::as_const(job->keys)) job->keyErrors.insert(k, i18n("Cancelled."));
            Q_EMIT job->finished(false, i18n("Cancelled."));
            return;
        }
        const int p = std::max(0, job->progress) + 20;
        if (!job->testError.isEmpty() && p >= 60) {
            tick->stop();
            for (const QString &k : std::as_const(job->keys)) job->keyErrors.insert(k, job->testError);
            Q_EMIT job->finished(false, job->testError);
            return;
        }
        if (p >= 100) {
            tick->stop();
            job->restartNeeded = job->offline && !job->downloadOnly
                && std::any_of(job->keys.begin(), job->keys.end(), [](const QString &k) { return k.startsWith("package|"_L1); });
            Q_EMIT job->finished(true, {});
            return;
        }
        job->advance(p);
    });
    tick->start();
}

void Store::install(const QString &id, int offerIndex)
{
    const int i = indexOf(id);
    if (i < 0 || jobFor(m_apps.at(i).id)) return;
    const App &a = m_apps.at(i);
    const Offer o = a.offers.value(offerIndex);
    Job *job;
    if (o.kind == "flatpak"_L1) {
        auto *f = new FlatpakJob;
        f->arguments = {u"install"_s, userRemote(o.origin) ? u"--user"_s : u"--system"_s, u"-y"_s, u"--noninteractive"_s, o.origin, o.ref};
        job = f;
    } else {
        auto *p = new PackageJob;
        p->package = o.ref;
        job = p;
    }
    job->appId = m_apps.at(i).id;
    job->action = u"install"_s;
    job->title = a.name;
    job->icon = a.icon;
    enqueue(job);
}

void Store::remove(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0 || jobFor(m_apps.at(i).id)) return;
    const App &a = m_apps.at(i);
    for (const Offer &o : a.offers) {
        if (!o.installed) continue;
        Job *job;
        if (o.kind == "flatpak"_L1) {
            auto *f = new FlatpakJob;
            f->arguments = {u"uninstall"_s, u"--"_s + o.installation, u"-y"_s, u"--noninteractive"_s, o.ref};
            job = f;
        } else {
            auto *p = new PackageJob;
            p->package = o.ref;
            job = p;
        }
        job->appId = m_apps.at(i).id;
        job->action = u"remove"_s;
        job->title = a.name;
        job->icon = a.icon;
        enqueue(job);
        return;
    }
}

void Store::launch(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0) return;
    const App &a = m_apps.at(i);
    for (const Offer &o : a.offers) {
        if (!o.installed) continue;
        if (o.kind == "flatpak"_L1) {
            QProcess::startDetached(u"flatpak"_s, {u"run"_s, o.ref});
            return;
        }
        QString desktop = a.desktopId.isEmpty() ? a.id : a.desktopId;
        if (desktop.endsWith(".desktop"_L1)) desktop.chop(8);
        KService::Ptr service = KService::serviceByDesktopName(desktop);
        if (!service) service = KService::serviceByDesktopName(o.ref);
        if (!service) {
            Q_EMIT message(i18n("%1 could not be started.", a.name), true);
            return;
        }
        auto *job = new KIO::ApplicationLauncherJob(service);
        job->start();
        return;
    }
}

// ---- updates -------------------------------------------------------------

namespace
{
// PackageKit's kind of an update (its info enum) in words; "" when it does
// not say (plain "available": repositories without update information)
QString updateType(uint info)
{
    switch (info) {
    case 3:
        return i18n("Low priority");
    case 4:
        return i18n("Enhancement");
    case 5:
        return i18n("Normal");
    case 6:
        return i18n("Bug fix");
    case 7:
        return i18n("Important");
    case 8:
        return i18n("Security update");
    case 26:
        return i18n("Critical");
    }
    return {};
}
}

QVariantMap Store::updateEntry(const QString &key) const
{
    for (const QVariant &v : m_updates)
        if (v.toMap().value(u"key"_s).toString() == key) return v.toMap();
    return {};
}

bool Store::coveredByJob(const QString &key) const
{
    if (m_running && m_running->keys.contains(key)) return true;
    return std::any_of(m_queue.begin(), m_queue.end(), [&key](const Job *j) { return j->keys.contains(key); });
}

int Store::pendingUpdates() const
{
    return std::count_if(m_updates.begin(), m_updates.end(), [this](const QVariant &v) {
        return !m_updateResults.value(v.toMap().value(u"key"_s).toString()).toMap().value(u"ok"_s).toBool();
    });
}

void Store::openUrl(const QString &url)
{
    const QUrl u(url);
    const QString scheme = u.scheme().toLower();
    if (u.isValid() && (scheme == "http"_L1 || scheme == "https"_L1 || scheme == "mailto"_L1)) QDesktopServices::openUrl(u);
}

void Store::checkUpdates()
{
    if (m_checking > 0) return;
    // the settings page may have changed them meanwhile
    reloadPolicy();
    m_updates.clear();
    m_updateResults.clear();
    m_updateDetails.clear();
    m_flatpakInstalled.clear();
    m_updatesFailed = false;
    // five sources, then finishCheck() (asynchronous), which ends the check
    m_checking = 6;
    Q_EMIT updatesChanged();
    Q_EMIT updateResultsChanged();
    auto done = [this] {
        if (--m_checking == 1) finishCheck();
        Q_EMIT updatesChanged();
    };

    // Flatpaks of the user and of the system, per remote: one remote that
    // cannot be listed must not hide the updates of the others
    auto list = [this, done](const QString &where, const QString &remote) {
        auto *p = new QProcess(this);
        p->setProcessEnvironment(cLocale());
        watchProcess(p, kFlatpakTimeout, [this, p, where, done](bool ok, bool missing) {
            // flatpak itself missing is no failure; a failed listing is: its updates are unknown
            if (!ok && !missing) m_updatesFailed = true;
            const auto lines = QString::fromUtf8(p->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
            for (const QString &line : lines) {
                const QStringList f = line.split(u'\t');
                const QString id = f.value(0).trimmed();
                const QString ref = f.value(8).trimmed();
                if (id.isEmpty()) continue;
                // runtimes come with their translations and debug data: only the runtime itself is listed
                const bool runtime = ref.startsWith("runtime/"_L1);
                if (runtime && (id.endsWith(".Locale"_L1) || id.endsWith(".Debug"_L1) || id.endsWith(".Sources"_L1))) continue;
                const QString key = u"flatpak|"_s + where + u'|' + (ref.isEmpty() ? id : ref);
                const bool known = std::any_of(m_updates.begin(), m_updates.end(), [&key](const QVariant &v) {
                    return v.toMap().value(u"key"_s).toString() == key;
                });
                if (known) continue;
                const int i = indexOf(id);
                const QString origin = f.value(2).trimmed();
                const qint64 download = parseSize(f.value(6)), size = parseSize(f.value(7));
                m_updates.append(QVariantMap{
                    {u"key"_s, key},
                    {u"kind"_s, u"flatpak"_s},
                    {u"id"_s, id},
                    {u"appId"_s, i < 0 ? QString() : m_apps.at(i).id},
                    {u"name"_s, i < 0 ? id : m_apps.at(i).name},
                    {u"icon"_s, i < 0 ? u"application-x-executable"_s : m_apps.at(i).icon},
                    {u"version"_s, f.value(1).trimmed()},
                    {u"origin"_s, origin},
                    {u"source"_s, sourceName(origin)},
                    {u"detail"_s, runtime ? i18n("System component, %1 (Flatpak)", sourceName(origin)) : i18n("%1 (Flatpak)", sourceName(origin))},
                    {u"component"_s, runtime},
                    {u"installation"_s, where},
                    {u"branch"_s, f.value(3).trimmed()},
                    {u"arch"_s, f.value(4).trimmed()},
                    {u"runtime"_s, f.value(5).trimmed()},
                    {u"downloadSize"_s, sizeText(download)},
                    {u"installedSize"_s, sizeText(size)},
                    {u"ref"_s, ref},
                });
            }
            done();
        });
        p->start(u"flatpak"_s, {u"remote-ls"_s, where, u"--updates"_s,
                                u"--columns=application,version,origin,branch,arch,runtime,download-size,installed-size,ref"_s, remote});
    };
    for (const QString &where : {u"--user"_s, u"--system"_s}) {
        auto *p = new QProcess(this);
        watchProcess(p, kFlatpakTimeout, [this, p, where, list, done](bool ok, bool missing) {
            if (!ok && !missing) m_updatesFailed = true;
            const auto lines = QString::fromUtf8(p->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
            for (const QString &line : lines) {
                const QString name = line.section(u'\t', 0, 0).trimmed();
                const QString options = line.section(u'\t', 1);
                if (name.isEmpty() || options.contains("disabled"_L1) || options.contains("no-enumerate"_L1)) continue;
                ++m_checking;
                list(where, name);
            }
            done();
        });
        p->start(u"flatpak"_s, {u"remotes"_s, where, u"--columns=name,options"_s});

        // the versions that are installed now
        auto *installed = new QProcess(this);
        watchProcess(installed, kFlatpakTimeout, [this, installed, where, done](bool, bool) {
            const auto lines = QString::fromUtf8(installed->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
            for (const QString &line : lines) {
                const QStringList f = line.split(u'\t');
                if (f.size() < 3) continue;
                m_flatpakInstalled.insert(where + u'|' + f.at(0).trimmed() + u'|' + f.at(1).trimmed(), f.at(2).trimmed());
            }
            done();
        });
        installed->start(u"flatpak"_s, {u"list"_s, where, u"--app"_s, u"--columns=application,branch,version"_s});
    }

    // what the update information says about restarts: for all packages
    // in one question, so each update shows what it needs
    auto restarts = [this](const std::function<void()> &then) {
        QStringList ids;
        for (const QVariant &v : std::as_const(m_updates)) {
            const QString id = v.toMap().value(u"packageId"_s).toString();
            if (!id.isEmpty()) ids.append(id);
        }
        auto *d = new PkTransaction(this, false);
        if (ids.isEmpty() || !d->valid()) {
            d->deleteLater();
            return then();
        }
        connect(d, &PkTransaction::updateDetail, this, [this](const QString &id, const QVariantMap &v) {
            for (QVariant &e : m_updates) {
                QVariantMap u = e.toMap();
                if (u.value(u"packageId"_s).toString() != id) continue;
                u.insert(u"pkRestart"_s, v.value(u"restart"_s).toUInt());
                e = u;
            }
        });
        // done() can come twice (a D-Bus error, then Finished)
        auto over = std::make_shared<bool>(false);
        connect(d, &PkTransaction::done, this, [d, over, then](bool) {
            d->deleteLater();
            if (*over) return;
            *over = true;
            then();
        });
        d->call(u"GetUpdateDetail"_s, {ids});
    };

    // distribution packages
    auto *t = new PkTransaction(this);
    if (!t->valid()) {
        t->deleteLater();
        m_updatesFailed = true;
        done();
        return;
    }
    connect(t, &PkTransaction::package, this, [this](uint info, const QString &pid, const QString &summary) {
        const QString pkg = pid.section(u';', 0, 0);
        // the app that comes with this package, if there is one
        QString name = pkg, icon = u"package-x-generic"_s, appId;
        for (const App &a : std::as_const(m_apps)) {
            const bool match = std::any_of(a.offers.begin(), a.offers.end(), [&](const Offer &o) { return o.kind == "package"_L1 && o.ref == pkg; });
            if (match) {
                name = a.name;
                icon = a.icon;
                appId = a.id;
                break;
            }
        }
        const QString repo = pid.section(u';', 3, 3);
        m_updates.append(QVariantMap{
            {u"key"_s, u"package|"_s + pid},
            {u"kind"_s, u"package"_s},
            {u"id"_s, pkg},
            {u"appId"_s, appId},
            {u"name"_s, name},
            {u"icon"_s, icon},
            {u"version"_s, pid.section(u';', 1, 1)},
            {u"detail"_s, summary},
            {u"summary"_s, summary},
            {u"packageId"_s, pid},
            {u"arch"_s, pid.section(u';', 2, 2)},
            {u"repo"_s, repo},
            {u"source"_s, repo.startsWith("rpmfusion"_L1) ? u"RPM Fusion"_s
                         : repo.startsWith("copr:"_L1) ? u"Copr"_s
                         : (repo == "fedora"_L1 || repo == "updates"_L1 || repo == "updates-testing"_L1 || repo.isEmpty()) ? u"Fedora"_s
                                                                                                                     : repo},
            {u"type"_s, updateType(info)},
            {u"security"_s, info == 8},
        });
    });
    // done() can come twice (a D-Bus error, then Finished): once
    auto over = std::make_shared<bool>(false);
    connect(t, &PkTransaction::done, this, [this, t, done, over, restarts](bool ok) {
        t->deleteLater();
        if (*over) return;
        *over = true;
        // PackageKit busy or not reachable: no answer, not "no updates"
        if (!ok) m_updatesFailed = true;
        // the installed versions of these packages, from rpm
        QStringList names;
        for (const QVariant &v : std::as_const(m_updates)) {
            const QVariantMap u = v.toMap();
            if (u.value(u"kind"_s) == "package"_L1 && !names.contains(u.value(u"id"_s).toString())) names.append(u.value(u"id"_s).toString());
        }
        if (names.isEmpty()) return done();
        auto *rpm = new QProcess(this);
        connect(rpm, &QProcess::finished, this, [this, rpm, done, restarts] {
            QHash<QString, QString> versions; // name;arch → newest installed
            const auto lines = QString::fromUtf8(rpm->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
            for (const QString &line : lines) {
                const QStringList f = line.split(u'\t');
                if (f.size() < 3) continue;
                const QString k = f.at(0) + u';' + f.at(1);
                if (compareVersions(f.at(2), versions.value(k)) > 0) versions.insert(k, f.at(2));
            }
            for (QVariant &v : m_updates) {
                QVariantMap u = v.toMap();
                if (u.value(u"kind"_s) != "package"_L1) continue;
                const QString installed = versions.value(u.value(u"id"_s).toString() + u';' + u.value(u"arch"_s).toString());
                if (installed.isEmpty()) continue;
                u.insert(u"installedVersion"_s, installed);
                v = u;
            }
            rpm->deleteLater();
            restarts(done);
        });
        connect(rpm, &QProcess::errorOccurred, this, [rpm](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) Q_EMIT rpm->finished(1, QProcess::CrashExit);
        });
        rpm->start(u"rpm"_s, QStringList{u"-q"_s, u"--qf"_s, u"%{NAME}\\t%{ARCH}\\t%{VERSION}-%{RELEASE}\\n"_s} + names);
    });
    t->call(u"GetUpdates"_s, {QVariant::fromValue(quint64(0))});
}

void Store::finishCheck()
{
    // what was prepared for the restart already (by this store, Discover
    // or pkcon) waits for it: those packages are not to do again. Asked
    // without waiting; the check goes on in the answers.
    const auto offline = Async::propertyMessage(kPk, kPkPath, u"org.freedesktop.PackageKit.Offline"_s, u"UpdateTriggered"_s);
    Async::call(this, QDBusConnection::systemBus(), offline, [this](const Async::Reply &triggered) {
        if (!triggered.ok || !triggered.value<QVariant>().toBool()) return finishCheckWith({});
        if (!m_restartPending) {
            m_restartPending = true;
            Q_EMIT restartPendingChanged();
        }
        auto msg = QDBusMessage::createMethodCall(kPk, kPkPath, u"org.freedesktop.PackageKit.Offline"_s, u"GetPrepared"_s);
        Async::call(this, QDBusConnection::systemBus(), msg, [this](const Async::Reply &ids) {
            finishCheckWith(ids.ok ? ids.value<QStringList>() : QStringList());
        }, 5000);
    }, 5000);
}

namespace
{
// the application ids "flatpak ps --columns=application" printed
QSet<QString> flatpakApps(const QByteArray &out)
{
    QSet<QString> apps;
    for (const QByteArray &line : out.split('\n'))
        if (!line.trimmed().isEmpty()) apps.insert(QString::fromUtf8(line.trimmed()));
    return apps;
}
}

// which Flatpak apps run (for the restart levels), without waiting
void Store::finishCheckWith(const QStringList &prepared)
{
    if (m_test) return completeCheck(prepared, {});
    Async::run(this, u"flatpak"_s, {u"ps"_s, u"--columns=application"_s}, [this, prepared](const Async::ProcessResult &r) {
        completeCheck(prepared, flatpakApps(r.out));
    }, 3000);
}

void Store::completeCheck(const QStringList &prepared, const QSet<QString> &runningFlatpaks)
{
    m_updatesChecked = true;
    for (QVariant &v : m_updates) {
        QVariantMap u = v.toMap();
        const bool flatpak = u.value(u"kind"_s) == "flatpak"_L1;
        if (flatpak) {
            const QString installed = m_flatpakInstalled.value(u.value(u"installation"_s).toString() + u'|' + u.value(u"id"_s).toString() + u'|'
                                                               + u.value(u"branch"_s).toString());
            if (!installed.isEmpty()) u.insert(u"installedVersion"_s, installed);
        } else if (prepared.contains(u.value(u"packageId"_s).toString())) {
            m_updateResults.insert(u.value(u"key"_s).toString(), QVariantMap{{u"ok"_s, true}, {u"atRestart"_s, true}});
        }
        // the app's own release notes (AppStream) since the installed version
        const int i = indexOf(u.value(u"appId"_s).toString());
        if (i >= 0) {
            const QString now = flatpak ? u.value(u"version"_s).toString() : upstreamVersion(u.value(u"version"_s).toString());
            const QString before = flatpak ? u.value(u"installedVersion"_s).toString() : upstreamVersion(u.value(u"installedVersion"_s).toString());
            QVariantList notes;
            for (const Release &r : m_apps.at(i).releases) {
                if (r.version.isEmpty() || now.isEmpty()) continue;
                const bool upTo = compareVersions(r.version, now) <= 0;
                const bool since = before.isEmpty() ? compareVersions(r.version, now) == 0 : compareVersions(r.version, before) > 0;
                if (!upTo || !since) continue;
                notes.append(QVariantMap{
                    {u"version"_s, r.version},
                    {u"date"_s, r.timestamp ? QDateTime::fromSecsSinceEpoch(r.timestamp) : QVariant()},
                    {u"description"_s, r.description},
                    {u"url"_s, r.url},
                });
            }
            u.insert(u"releases"_s, notes);
        }
        v = u;
    }
    classifyUpdates(runningFlatpaks);
    if (!m_updatesFailed) UpdatePolicy::recordCheck();
    m_checking = 0;
    Q_EMIT updatesChanged();
    Q_EMIT updateResultsChanged();
}

void Store::refreshAndCheckUpdates()
{
    if (m_checking > 0) return;
    auto *t = new PkTransaction(this, false);
    if (!t->valid()) {
        t->deleteLater();
        checkUpdates();
        return;
    }
    // done() can come twice (a D-Bus error, then Finished): check once
    auto checked = std::make_shared<bool>(false);
    connect(t, &PkTransaction::done, this, [this, t, checked](bool) {
        t->deleteLater();
        if (*checked) return;
        *checked = true;
        checkUpdates();
    });
    t->call(u"RefreshCache"_s, {false});
}

namespace
{
// system packages at the next restart: by the mode asked for, else by the
// setting ("ask" without an answer: at the restart, the safe way)
bool offlineFor(const QString &mode, const UpdatePolicy::Settings &policy)
{
    if (UpdatePolicy::atomic()) return true;
    if (mode == "now"_L1) return false;
    if (mode == "restart"_L1) return true;
    return policy.apply != "now"_L1;
}
}

void Store::updateAll(const QString &mode)
{
    if (jobFor(QString()) || m_updates.isEmpty()) return;
    auto *job = new UpdateJob;
    job->offline = offlineFor(mode, m_policy);
    for (const QVariant &v : std::as_const(m_updates)) {
        const QVariantMap u = v.toMap();
        const QString key = u.value(u"key"_s).toString();
        // done, waiting for the restart or on its way already
        if (m_updateResults.value(key).toMap().value(u"ok"_s).toBool() || coveredByJob(key)) continue;
        if (u.value(u"kind"_s) == "flatpak"_L1) {
            const QString where = u.value(u"installation"_s).toString();
            const QString ref = u.value(u"ref"_s).toString();
            job->flatpaks[where].append(ref.isEmpty() ? u.value(u"id"_s).toString() : ref);
            job->stepKeys[where].append(key);
        } else {
            job->packages = true;
            if (!u.value(u"packageId"_s).toString().isEmpty()) job->packageIds.append(u.value(u"packageId"_s).toString());
            job->stepKeys[u"packages"_s].append(key);
        }
        job->keys.append(key);
        m_updateResults.remove(key);
    }
    if (job->keys.isEmpty()) {
        delete job;
        return;
    }
    job->action = u"update"_s;
    job->title = i18n("Updates");
    job->icon = u"update-none"_s;
    Q_EMIT updateResultsChanged();
    enqueue(job);
}

void Store::autoUpdate(bool packages, bool flatpaks, bool install, bool offline)
{
    if (jobFor(QString()) || m_updates.isEmpty()) return;
    auto *job = new UpdateJob;
    job->offline = offline || UpdatePolicy::atomic();
    job->downloadOnly = !install;
    job->interactive = false;
    for (const QVariant &v : std::as_const(m_updates)) {
        const QVariantMap u = v.toMap();
        const QString key = u.value(u"key"_s).toString();
        const bool flatpak = u.value(u"kind"_s) == "flatpak"_L1;
        if ((flatpak && !flatpaks) || (!flatpak && !packages)) continue;
        const QVariantMap r = m_updateResults.value(key).toMap();
        if (r.value(u"ok"_s).toBool() || (!install && r.value(u"downloaded"_s).toBool()) || coveredByJob(key)) continue;
        if (flatpak) {
            const QString where = u.value(u"installation"_s).toString();
            const QString ref = u.value(u"ref"_s).toString();
            job->flatpaks[where].append(ref.isEmpty() ? u.value(u"id"_s).toString() : ref);
            job->stepKeys[where].append(key);
        } else {
            job->packages = true;
            if (!u.value(u"packageId"_s).toString().isEmpty()) job->packageIds.append(u.value(u"packageId"_s).toString());
            job->stepKeys[u"packages"_s].append(key);
        }
        job->keys.append(key);
    }
    if (job->keys.isEmpty()) {
        delete job;
        return;
    }
    job->action = u"update"_s;
    job->title = i18n("Automatic updates");
    job->icon = u"update-none"_s;
    enqueue(job);
}

void Store::update(const QString &key, const QString &mode)
{
    const QVariantMap u = updateEntry(key);
    if (u.isEmpty() || coveredByJob(key) || m_updateResults.value(key).toMap().value(u"ok"_s).toBool()) return;
    const QString appId = u.value(u"appId"_s).toString();
    // the app's page shows it, too; without an app the key keeps it apart
    const QString jobId = appId.isEmpty() ? key : appId;
    if (jobFor(jobId)) return;
    Job *job;
    if (u.value(u"kind"_s) == "flatpak"_L1) {
        auto *f = new FlatpakJob;
        const QString ref = u.value(u"ref"_s).toString();
        f->arguments = {u"update"_s, u.value(u"installation"_s).toString(), u"-y"_s, u"--noninteractive"_s, ref.isEmpty() ? u.value(u"id"_s).toString() : ref};
        job = f;
    } else {
        auto *p = new OfflinePackageJob;
        p->offline = offlineFor(mode, m_policy);
        p->packageId = u.value(u"packageId"_s).toString();
        for (const QVariant &v : std::as_const(m_updates)) {
            const QString id = v.toMap().value(u"packageId"_s).toString();
            if (!id.isEmpty()) p->stillUpdates.append(id);
        }
        job = p;
    }
    job->appId = jobId;
    job->action = u"update"_s;
    job->title = u.value(u"kind"_s) == "package"_L1 && appId.isEmpty() ? u.value(u"id"_s).toString() : u.value(u"name"_s).toString();
    job->icon = u.value(u"icon"_s).toString();
    job->keys = {key};
    job->testError = u.value(u"testError"_s).toString();
    m_updateResults.remove(key);
    Q_EMIT updateResultsChanged();
    enqueue(job);
}

void Store::requestUpdateDetails(const QString &key)
{
    if (m_updateDetails.contains(key)) {
        const QVariantMap known = m_updateDetails.value(key);
        QTimer::singleShot(0, this, [this, key, known] { Q_EMIT updateDetailsReady(key, known); });
        return;
    }
    const QVariantMap u = updateEntry(key);
    if (u.isEmpty()) {
        QTimer::singleShot(0, this, [this, key] { Q_EMIT updateDetailsReady(key, {}); });
        return;
    }
    auto finish = [this, key](const QVariantMap &d) {
        m_updateDetails.insert(key, d);
        Q_EMIT updateDetailsReady(key, d);
    };

    if (u.value(u"kind"_s) == "flatpak"_L1) {
        // when it was built and the builder's note on it
        auto *p = new QProcess(this);
        p->setProcessEnvironment(cLocale());
        connect(p, &QProcess::finished, this, [p, finish] {
            QVariantMap d;
            const QString text = QString::fromUtf8(p->readAllStandardOutput());
            static const QRegularExpression date(u"^\\s*Date:\\s*(\\d{4}-\\d{2}-\\d{2})"_s, QRegularExpression::MultilineOption),
                subject(u"^\\s*Subject:\\s*(.+)$"_s, QRegularExpression::MultilineOption), commit(u"^\\s*Commit:\\s*(\\w+)"_s, QRegularExpression::MultilineOption);
            if (auto m = date.match(text); m.hasMatch()) d.insert(u"built"_s, QDate::fromString(m.captured(1), Qt::ISODate));
            if (auto m = subject.match(text); m.hasMatch()) d.insert(u"subject"_s, m.captured(1).trimmed());
            if (auto m = commit.match(text); m.hasMatch()) d.insert(u"commit"_s, m.captured(1).left(12));
            p->deleteLater();
            finish(d);
        });
        connect(p, &QProcess::errorOccurred, this, [p](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) Q_EMIT p->finished(1, QProcess::CrashExit);
        });
        const QString ref = u.value(u"ref"_s).toString();
        p->start(u"flatpak"_s, {u"remote-info"_s, u.value(u"installation"_s).toString(), u.value(u"origin"_s).toString(), ref.isEmpty() ? u.value(u"id"_s).toString() : ref});
        return;
    }

    // a package: the advisory (GetUpdateDetail) and the sizes (GetDetails)
    const QString pid = u.value(u"packageId"_s).toString();
    auto result = std::make_shared<QVariantMap>();
    auto open = std::make_shared<int>(2);
    auto one = [finish, result, open] {
        if (--*open == 0) finish(*result);
    };
    auto *detail = new PkTransaction(this, false);
    auto *sizes = new PkTransaction(this, false);
    for (PkTransaction *t : {detail, sizes}) {
        if (!t->valid()) {
            t->deleteLater();
            QTimer::singleShot(0, this, one);
            continue;
        }
        auto over = std::make_shared<bool>(false);
        connect(t, &PkTransaction::done, this, [t, over, one](bool) {
            t->deleteLater();
            if (*over) return;
            *over = true;
            one();
        });
    }
    connect(detail, &PkTransaction::updateDetail, this, [result](const QString &, const QVariantMap &v) {
        const uint restart = v.value(u"restart"_s).toUInt();
        // 0 unknown, 1 none: nothing to show
        static const QHash<uint, QString> restarts = {
            {2, i18n("The app has to be restarted")}, {3, i18n("Log out and in again")}, {4, i18n("The computer has to be restarted")},
            {5, i18n("Log out and in again (security)")}, {6, i18n("The computer has to be restarted (security)")},
        };
        if (restarts.contains(restart)) result->insert(u"restart"_s, restarts.value(restart));
        result->insert(u"restartNeeded"_s, restart >= 2);
        static const QHash<uint, QString> states = {{1, i18n("Stable")}, {2, i18n("Unstable")}, {3, i18n("Testing")}};
        if (states.contains(v.value(u"state"_s).toUInt())) result->insert(u"state"_s, states.value(v.value(u"state"_s).toUInt()));
        result->insert(u"updateText"_s, v.value(u"updateText"_s).toString().trimmed());
        result->insert(u"changelog"_s, v.value(u"changelog"_s).toString().trimmed());
        // links with a short name: the CVE number, the bug number
        auto links = [](const QStringList &urls, const QRegularExpression &re) {
            QVariantList out;
            for (const QString &url : urls) {
                if (url.isEmpty()) continue;
                const auto m = re.match(url);
                out.append(QVariantMap{{u"url"_s, url}, {u"name"_s, m.hasMatch() ? m.captured(1) : QUrl(url).host()}});
            }
            return out;
        };
        static const QRegularExpression cve(u"(CVE-\\d+-\\d+)"_s, QRegularExpression::CaseInsensitiveOption), bug(u"(?:id=|/)(\\d{3,})\\b"_s),
            advisory(u"(FEDORA-[\\w-]+)"_s);
        result->insert(u"cves"_s, links(v.value(u"cveUrls"_s).toStringList(), cve));
        result->insert(u"bugs"_s, links(v.value(u"bugUrls"_s).toStringList(), bug));
        result->insert(u"advisories"_s, links(v.value(u"vendorUrls"_s).toStringList(), advisory));
        for (const char *k : {"issued", "updated"}) {
            const QDateTime when = QDateTime::fromString(v.value(QLatin1String(k)).toString(), Qt::ISODate);
            if (when.isValid()) result->insert(QLatin1String(k), when);
        }
        QStringList replaces;
        for (const QString &id : v.value(u"updates"_s).toStringList()) replaces.append(id.section(u';', 1, 1));
        if (!replaces.isEmpty()) result->insert(u"replaces"_s, replaces.join(u", "_s));
    });
    connect(sizes, &PkTransaction::details, this, [result](const QVariantMap &v) {
        const qint64 download = v.value(u"download-size"_s).toLongLong(), size = v.value(u"size"_s).toLongLong();
        if (download > 0) result->insert(u"downloadSize"_s, sizeText(download));
        if (size > 0) result->insert(u"installedSize"_s, sizeText(size));
        if (!v.value(u"url"_s).toString().isEmpty()) result->insert(u"url"_s, v.value(u"url"_s));
    });
    if (detail->valid()) detail->call(u"GetUpdateDetail"_s, {QStringList{pid}});
    if (sizes->valid()) sizes->call(u"GetDetails"_s, {QStringList{pid}});
}

// made-up updates for the tests: a Flatpak with real release notes from
// the catalogue, one that fails, a system package with an advisory. In
// test mode every job is only simulated (simulate()).
void Store::showTestUpdates()
{
    if (!m_test) return;
    m_updates.clear();
    m_updateResults.clear();
    m_updateDetails.clear();
    // a fresh start: nothing waits for a restart yet
    m_restartPending = false;
    m_restartNeeded.clear();
    m_restartApps.clear();
    m_restartDismissed = false;
    UpdatePolicy::recordRestart(QString());
    Q_EMIT restartPendingChanged();
    Q_EMIT restartChanged();
    auto flatpak = [this](const QString &id, int from, const QString &error, bool running) {
        const int i = indexOf(id);
        if (i < 0) return;
        const App &a = m_apps.at(i);
        const QString now = a.releases.value(0).version, before = a.releases.value(std::min<int>(from, a.releases.size() - 1)).version;
        const QString ref = u"app/%1/x86_64/stable"_s.arg(a.id);
        QVariantList notes;
        for (int k = 0; k < std::min<int>(from, a.releases.size()); ++k) {
            const Release &r = a.releases.at(k);
            notes.append(QVariantMap{{u"version"_s, r.version}, {u"date"_s, r.timestamp ? QDateTime::fromSecsSinceEpoch(r.timestamp) : QVariant()},
                                     {u"description"_s, r.description}, {u"url"_s, r.url}});
        }
        m_updates.append(QVariantMap{
            {u"key"_s, u"flatpak|--user|"_s + ref}, {u"kind"_s, u"flatpak"_s}, {u"id"_s, a.id}, {u"appId"_s, a.id}, {u"name"_s, a.name},
            {u"icon"_s, a.icon}, {u"version"_s, now}, {u"installedVersion"_s, before}, {u"origin"_s, u"flathub"_s}, {u"source"_s, u"Flathub"_s},
            {u"detail"_s, i18n("%1 (Flatpak)", u"Flathub"_s)}, {u"installation"_s, u"--user"_s}, {u"branch"_s, u"stable"_s}, {u"arch"_s, u"x86_64"_s},
            {u"runtime"_s, u"org.kde.Platform/x86_64/6.10"_s}, {u"downloadSize"_s, sizeText(48200000)}, {u"installedSize"_s, sizeText(643000000)},
            {u"ref"_s, ref}, {u"releases"_s, notes}, {u"testError"_s, error}, {u"testRunning"_s, running},
        });
        m_updateDetails.insert(u"flatpak|--user|"_s + ref, QVariantMap{{u"built"_s, QDate(2026, 11, 30)}, {u"subject"_s, u"Update to %1"_s.arg(now)}});
    };
    // Krita is open (it needs a restart of the app), GIMP is not
    flatpak(u"org.kde.krita"_s, 2, {}, true);
    flatpak(u"org.gimp.GIMP"_s, 1, u"Could not reach the server (simulated)"_s, false);
    // a runtime: listed in its own group ("System components")
    m_updates.append(QVariantMap{
        {u"key"_s, u"flatpak|--system|runtime/org.freedesktop.Platform/x86_64/24.08"_s}, {u"kind"_s, u"flatpak"_s}, {u"id"_s, u"org.freedesktop.Platform"_s},
        {u"appId"_s, QString()}, {u"name"_s, u"Freedesktop Platform"_s}, {u"icon"_s, u"application-x-flatpak"_s}, {u"version"_s, u"24.08.12"_s},
        {u"installedVersion"_s, u"24.08.11"_s}, {u"origin"_s, u"flathub"_s}, {u"source"_s, u"Flathub"_s},
        {u"detail"_s, i18n("System component, %1 (Flatpak)", u"Flathub"_s)}, {u"component"_s, true}, {u"installation"_s, u"--system"_s},
        {u"branch"_s, u"24.08"_s}, {u"arch"_s, u"x86_64"_s}, {u"ref"_s, u"runtime/org.freedesktop.Platform/x86_64/24.08"_s},
        {u"releases"_s, QVariantList()}, {u"testError"_s, QString()}, {u"testRunning"_s, false},
    });
    const QString pid = u"rebreeze-test-package;2.0-1.fc45;x86_64;updates"_s;
    m_updates.append(QVariantMap{
        {u"key"_s, u"package|"_s + pid}, {u"kind"_s, u"package"_s}, {u"id"_s, u"rebreeze-test-package"_s}, {u"appId"_s, QString()},
        {u"name"_s, u"rebreeze-test-package"_s}, {u"icon"_s, u"package-x-generic"_s}, {u"version"_s, u"2.0-1.fc45"_s},
        {u"installedVersion"_s, u"1.9-3.fc45"_s}, {u"detail"_s, u"A package that only exists in the tests"_s}, {u"packageId"_s, pid},
        {u"arch"_s, u"x86_64"_s}, {u"repo"_s, u"updates"_s}, {u"source"_s, u"Fedora"_s}, {u"type"_s, updateType(8)}, {u"security"_s, true},
        {u"pkRestart"_s, 4u},
    });
    // more packages, one for each kind of restart: by the name (kernel,
    // desktop) or by what the update information says
    auto package = [this](const QString &name, const QString &version, uint pkRestart) {
        const QString id = u"%1;%2;x86_64;updates"_s.arg(name, version);
        m_updates.append(QVariantMap{
            {u"key"_s, u"package|"_s + id}, {u"kind"_s, u"package"_s}, {u"id"_s, name}, {u"appId"_s, QString()}, {u"name"_s, name},
            {u"icon"_s, u"package-x-generic"_s}, {u"version"_s, version}, {u"detail"_s, u"Made up for the tests"_s}, {u"packageId"_s, id},
            {u"arch"_s, u"x86_64"_s}, {u"repo"_s, u"updates"_s}, {u"source"_s, u"Fedora"_s}, {u"type"_s, updateType(6)}, {u"security"_s, false},
            {u"pkRestart"_s, pkRestart},
        });
    };
    package(u"kernel-core"_s, u"6.99.1-100.fc45"_s, 0);
    package(u"plasma-workspace"_s, u"6.9.0-1.fc45"_s, 0);
    package(u"rebreeze-test-viewer"_s, u"3.1-1.fc45"_s, 2);
    package(u"rebreeze-test-docs"_s, u"1.2-1.fc45"_s, 1);
    classifyUpdates();
    m_updateDetails.insert(u"package|"_s + pid, QVariantMap{
        {u"updateText"_s, u"Fixes a **made-up** problem.\n\n- one fix\n- another fix"_s},
        {u"changelog"_s, u"* Mon Nov 30 2026 Tester - 2.0-1\n- New version"_s},
        {u"restart"_s, i18n("The computer has to be restarted")}, {u"restartNeeded"_s, true},
        {u"state"_s, i18n("Stable")}, {u"issued"_s, QDateTime(QDate(2026, 11, 30), QTime(12, 0))},
        {u"cves"_s, QVariantList{QVariantMap{{u"url"_s, u"https://www.cve.org/CVERecord?id=CVE-2026-0001"_s}, {u"name"_s, u"CVE-2026-0001"_s}}}},
        {u"bugs"_s, QVariantList{QVariantMap{{u"url"_s, u"https://bugzilla.redhat.com/show_bug.cgi?id=1234567"_s}, {u"name"_s, u"1234567"_s}}}},
        {u"downloadSize"_s, sizeText(1430000)}, {u"installedSize"_s, sizeText(4790000)},
    });
    m_checking = 0;
    m_updatesChecked = true;
    Q_EMIT updatesChanged();
    Q_EMIT updateResultsChanged();
}

// ---- restarts --------------------------------------------------------------

namespace
{
// the programs this user runs now: their name (from the executable, else
// the command line) → process ids
QHash<QString, QList<int>> runningPrograms()
{
    QHash<QString, QList<int>> out;
    const uid_t me = getuid();
    const auto entries = QDir(u"/proc"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &e : entries) {
        bool ok = false;
        const int pid = e.toInt(&ok);
        if (!ok) continue;
        struct stat st;
        if (stat(QFile::encodeName(u"/proc/"_s + e), &st) != 0 || st.st_uid != me) continue;
        QString name = QFileInfo(QFile::symLinkTarget(u"/proc/%1/exe"_s.arg(pid))).fileName();
        if (name.isEmpty()) {
            QFile f(u"/proc/%1/cmdline"_s.arg(pid));
            if (f.open(QIODevice::ReadOnly)) name = QFileInfo(QString::fromLocal8Bit(f.readAll().split('\0').value(0))).fileName();
        }
        if (!name.isEmpty()) out[name].append(pid);
    }
    return out;
}

// the processes (as the host sees them) of a running Flatpak app in what
// "flatpak ps --columns=application,child-pid" printed, to ask them to
// quit like a closed window; empty if none are found
QList<int> flatpakPids(const QByteArray &ps, const QString &id)
{
    QList<int> out;
    for (const QByteArray &line : ps.split('\n')) {
        const QList<QByteArray> cols = line.simplified().split(' ');
        bool ok = false;
        const int pid = cols.size() >= 2 ? cols.at(1).toInt(&ok) : 0;
        if (ok && pid > 1 && QString::fromUtf8(cols.at(0)) == id) out.append(pid);
    }
    return out;
}

// the program an app (from its desktop file) starts, or ""
QString programOf(const QString &desktopId)
{
    QString d = desktopId;
    if (d.endsWith(".desktop"_L1)) d.chop(8);
    const KService::Ptr service = KService::serviceByDesktopName(d);
    if (!service) return {};
    const QStringList args = QProcess::splitCommand(service->exec());
    const QString program = QFileInfo(args.value(0)).fileName();
    if (program == "env"_L1 || program == "flatpak"_L1) return {};
    // an interpreter says nothing about the app: every script of the user runs under it
    static const QRegularExpression interpreter(u"^(python[0-9.]*|java|electron[0-9]*|node(js)?|sh|bash|zsh|fish|perl|ruby|dotnet|mono|wine(64)?|xdg-open|gio)$"_s);
    return interpreter.match(program).hasMatch() ? QString() : program;
}
}

void Store::classifyUpdates(const QSet<QString> &flatpaks)
{
    const QHash<QString, QList<int>> programs = m_test ? QHash<QString, QList<int>>() : runningPrograms();
    for (QVariant &v : m_updates) {
        QVariantMap u = v.toMap();
        const QString kind = u.value(u"kind"_s).toString();
        bool running = false;
        if (m_test) {
            running = u.value(u"testRunning"_s).toBool();
        } else if (kind == "flatpak"_L1) {
            running = flatpaks.contains(u.value(u"id"_s).toString());
        } else if (const int i = indexOf(u.value(u"appId"_s).toString()); i >= 0) {
            const QString program = programOf(m_apps.at(i).desktopId.isEmpty() ? m_apps.at(i).id : m_apps.at(i).desktopId);
            running = !program.isEmpty() && programs.contains(program);
            if (running) u.insert(u"program"_s, program);
        }
        const QVariantMap c = UpdatePolicy::classify(kind, u.value(u"id"_s).toString(), u.value(u"pkRestart"_s).toUInt(), running);
        u.insert(u"running"_s, running);
        u.insert(u"restart"_s, c.value(u"level"_s));
        u.insert(u"restartReason"_s, c.value(u"reason"_s));
        v = u;
    }
}

QVariantMap Store::restartSummary() const
{
    int level = UpdatePolicy::None;
    QStringList apps;
    for (const QVariant &v : m_updates) {
        const QVariantMap u = v.toMap();
        if (m_updateResults.value(u.value(u"key"_s).toString()).toMap().value(u"ok"_s).toBool()) continue;
        const int l = UpdatePolicy::levelOf(u.value(u"restart"_s).toString());
        level = std::max(level, l);
        if (l == UpdatePolicy::App && !apps.contains(u.value(u"name"_s).toString())) apps.append(u.value(u"name"_s).toString());
    }
    return QVariantMap{{u"level"_s, UpdatePolicy::levelName(level)}, {u"apps"_s, apps}};
}

void Store::setRestartNeeded(const QString &level)
{
    if (UpdatePolicy::levelOf(level) <= UpdatePolicy::levelOf(m_restartNeeded) || UpdatePolicy::levelOf(level) < UpdatePolicy::Session) return;
    m_restartNeeded = level;
    m_restartDismissed = false;
    UpdatePolicy::recordRestart(level);
    Q_EMIT restartChanged();
}

void Store::afterInstall(Job *job, bool ok)
{
    if (job->action != "update"_L1 || job->downloadOnly) return;
    int level = UpdatePolicy::None;
    bool livePackages = false, any = false;
    for (const QString &key : std::as_const(job->keys)) {
        const QVariantMap r = m_updateResults.value(key).toMap();
        if (!r.value(u"ok"_s).toBool()) continue;
        any = true;
        if (r.value(u"atRestart"_s).toBool()) continue; // the restart does it all
        const QVariantMap u = updateEntry(key);
        if (u.value(u"kind"_s) == "package"_L1) livePackages = true;
        const int l = UpdatePolicy::levelOf(u.value(u"restart"_s).toString());
        level = std::max(level, l);
        const bool known = std::any_of(m_restartApps.begin(), m_restartApps.end(), [&key](const QVariant &a) { return a.toMap().value(u"key"_s) == key; });
        if (u.value(u"running"_s).toBool() && !known) {
            m_restartApps.append(QVariantMap{{u"key"_s, key}, {u"appId"_s, u.value(u"appId"_s)}, {u"name"_s, u.value(u"name"_s)},
                                             {u"icon"_s, u.value(u"icon"_s)}, {u"kind"_s, u.value(u"kind"_s)}, {u"id"_s, u.value(u"id"_s)},
                                             {u"program"_s, u.value(u"program"_s)}});
        }
    }
    if (any) UpdatePolicy::recordInstall();
    Q_UNUSED(ok)
    setRestartNeeded(UpdatePolicy::levelName(level));
    Q_EMIT restartChanged();
    // what was installed right away: dnf knows whether the running system
    // uses replaced core parts (a gap in the update information)
    if (livePackages && !m_test) {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p](int code, QProcess::ExitStatus st) {
            // 1: a restart is needed (also with "-r", as dnf 4 wants it)
            if (st == QProcess::NormalExit && code == 1) setRestartNeeded(u"system"_s);
            p->deleteLater();
        });
        connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
        p->start(u"dnf"_s, {u"-q"_s, u"needs-restarting"_s, u"-r"_s});
    }
}

void Store::reloadPolicy()
{
    m_policy = UpdatePolicy::read();
    const QString before = m_restartNeeded;
    m_restartNeeded = std::max(UpdatePolicy::restartNeeded(), m_restartNeeded, [](const QString &a, const QString &b) {
        return UpdatePolicy::levelOf(a) < UpdatePolicy::levelOf(b);
    });
    Q_EMIT policyChanged();
    if (before != m_restartNeeded) Q_EMIT restartChanged();
}

bool Store::metered() const
{
    auto msg = QDBusMessage::createMethodCall(u"org.freedesktop.NetworkManager"_s, u"/org/freedesktop/NetworkManager"_s,
                                              u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    msg << u"org.freedesktop.NetworkManager"_s << u"Metered"_s;
    const QDBusReply<QVariant> r = QDBusConnection::systemBus().call(msg, QDBus::Block, 2000);
    // NM_METERED: 1 yes, 3 guessed yes
    const uint m = r.isValid() ? r.value().toUInt() : 0;
    return m == 1 || m == 3;
}

void Store::askMetered(QObject *context, std::function<void(bool)> done) const
{
    const auto msg = Async::propertyMessage(u"org.freedesktop.NetworkManager"_s, u"/org/freedesktop/NetworkManager"_s,
                                            u"org.freedesktop.NetworkManager"_s, u"Metered"_s);
    Async::call(context, QDBusConnection::systemBus(), msg, [done = std::move(done)](const Async::Reply &r) {
        // NM_METERED: 1 yes, 3 guessed yes
        const uint m = r.ok ? r.value<QVariant>().toUInt() : 0;
        done(m == 1 || m == 3);
    }, 2000);
}

void Store::askMetered()
{
    askMetered(this, [this](bool metered) { Q_EMIT meteredAnswered(metered); });
}

QVariantMap Store::automaticPlan(bool isMetered) const
{
    return UpdatePolicy::automaticPlan(m_policy, isMetered);
}

QVariantMap Store::classifyRestart(const QString &kind, const QString &name, uint pkRestart, bool running) const
{
    return UpdatePolicy::classify(kind, name, pkRestart, running);
}

QVariantMap Store::trayState(bool storeOpen) const
{
    QVariantMap st{{u"active"_s, false}, {u"notify"_s, false}, {u"reboot"_s, false}, {u"security"_s, false}};
    const bool reboot = m_restartPending || m_restartNeeded == "system"_L1;
    if (reboot || m_restartNeeded == "session"_L1) {
        // a restart that is due is shown even when updates are paused
        st.insert(u"active"_s, !storeOpen);
        st.insert(u"reboot"_s, reboot);
        st.insert(u"icon"_s, reboot ? u"system-reboot"_s : u"system-log-out"_s);
        st.insert(u"title"_s, reboot ? i18n("Restart to finish the updates") : i18n("Log out to finish the updates"));
        st.insert(u"detail"_s, m_restartPending ? i18n("Updates are installed while the computer restarts.")
                                 : reboot     ? i18n("Installed updates need a restart of the computer.")
                                              : i18n("Installed updates are used after you log in again."));
        return st;
    }
    if (m_updates.isEmpty()) {
        st.insert(u"icon"_s, u"update-none"_s);
        st.insert(u"title"_s, i18n("Everything is up to date"));
        return st;
    }
    bool packages = false, security = false;
    int apps = 0, count = 0;
    QStringList names;
    for (const QVariant &v : m_updates) {
        const QVariantMap u = v.toMap();
        if (m_updateResults.value(u.value(u"key"_s).toString()).toMap().value(u"ok"_s).toBool()) continue;
        ++count;
        security = security || u.value(u"security"_s).toBool();
        if (u.value(u"kind"_s) == "package"_L1) {
            packages = true;
        } else if (++apps <= 4) {
            names.append(u.value(u"name"_s).toString());
        }
    }
    if (count == 0) {
        st.insert(u"icon"_s, u"update-none"_s);
        st.insert(u"title"_s, i18n("Everything is up to date"));
        return st;
    }
    if (packages) names.prepend(i18n("System updates"));
    QString detail = names.join(u", "_s);
    if (apps > 4) detail += u", …"_s;
    if (m_policy.paused()) detail = i18n("Updates are paused until %1", QLocale().toString(m_policy.pausedUntil, QLocale::ShortFormat));
    // system packages are the more important ones: the fuller icon
    st.insert(u"icon"_s, packages ? u"update-high"_s : u"update-low"_s);
    st.insert(u"title"_s, i18np("%1 update available", "%1 updates available", count));
    st.insert(u"detail"_s, detail);
    st.insert(u"security"_s, security);
    const bool wanted = m_policy.notifications && (!m_policy.securityOnly || security) && !m_policy.paused();
    st.insert(u"active"_s, wanted && !storeOpen);
    st.insert(u"notify"_s, wanted);
    return st;
}

void Store::logout()
{
    if (m_test) {
        m_testRestarted.append(u"logout"_s);
        return;
    }
    auto msg = QDBusMessage::createMethodCall(u"org.kde.LogoutPrompt"_s, u"/LogoutPrompt"_s, u"org.kde.LogoutPrompt"_s, u"promptLogout"_s);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void Store::dismissRestart()
{
    m_restartDismissed = true;
    Q_EMIT restartChanged();
}

void Store::restartApp(const QString &key)
{
    QVariantMap app;
    for (const QVariant &v : std::as_const(m_restartApps))
        if (v.toMap().value(u"key"_s).toString() == key) app = v.toMap();
    if (app.isEmpty()) return;
    m_restartApps.erase(std::remove_if(m_restartApps.begin(), m_restartApps.end(), [&key](const QVariant &v) { return v.toMap().value(u"key"_s) == key; }),
                        m_restartApps.end());
    Q_EMIT restartChanged();
    const QString name = app.value(u"name"_s).toString(), id = app.value(u"id"_s).toString();
    if (m_test) {
        m_testRestarted.append(name);
        Q_EMIT message(i18n("%1 was started again.", name), false);
        return;
    }
    // asked to quit (like closing it), then started again once it is gone
    const auto waitLater = [this, app](const QList<int> &pids) {
        QTimer::singleShot(250, this, [this, app, pids] { waitForQuit(app, pids, 0); });
    };
    if (app.value(u"kind"_s) == "flatpak"_L1) {
        // first as polite as for other apps (SIGTERM, so it can save); the
        // hard "flatpak kill" only if it is still there after a few seconds
        // (flatpak asked without waiting)
        Async::run(this, u"flatpak"_s, {u"ps"_s, u"--columns=application,child-pid"_s}, [this, id, waitLater](const Async::ProcessResult &r) {
            const QList<int> pids = flatpakPids(r.out, id);
            for (int pid : pids) ::kill(pid, SIGTERM);
            if (!pids.isEmpty()) return waitLater(pids);
            Async::run(this, u"flatpak"_s, {u"kill"_s, id}, [waitLater](const Async::ProcessResult &) { waitLater({}); }, 30000);
        }, 3000);
    } else {
        const QList<int> pids = runningPrograms().value(app.value(u"program"_s).toString());
        for (int pid : pids) ::kill(pid, SIGTERM);
        waitLater(pids);
    }
}

void Store::waitForQuit(const QVariantMap &app, const QList<int> &pids, int tries)
{
    const bool flatpak = app.value(u"kind"_s) == "flatpak"_L1;
    const QString id = app.value(u"id"_s).toString();
    // every 250 ms; a Flatpak gets "flatpak kill" after 6 s; given up after 10 s
    const auto decide = [this, app, pids, tries, flatpak, id](bool gone) {
        if (!gone) {
            if (flatpak && tries + 1 == 24) QProcess::startDetached(u"flatpak"_s, {u"kill"_s, id});
            if (tries + 1 < 40) {
                QTimer::singleShot(250, this, [this, app, pids, tries] { waitForQuit(app, pids, tries + 1); });
                return;
            }
            Q_EMIT message(i18n("%1 did not quit. Close it and open it again to use the new version.", app.value(u"name"_s).toString()), true);
            return;
        }
        if (flatpak) QProcess::startDetached(u"flatpak"_s, {u"run"_s, id});
        else launch(app.value(u"appId"_s).toString());
    };
    if (!flatpak) {
        decide(std::none_of(pids.begin(), pids.end(), [](int pid) { return QFile::exists(u"/proc/%1"_s.arg(pid)); }));
        return;
    }
    // as before: no list from flatpak counts as gone
    Async::run(this, u"flatpak"_s, {u"ps"_s, u"--columns=application"_s}, [decide, id](const Async::ProcessResult &r) {
        decide(!flatpakApps(r.out).contains(id));
    }, 3000);
}

void Store::testWriteConfig(const QString &file, const QString &group, const QString &key, const QVariant &value)
{
    if (!m_test) return;
    KConfig c(file);
    KConfigGroup g = c.group(group);
    if (!value.isValid() || value.isNull()) g.deleteEntry(key);
    else g.writeEntry(key, value);
    c.sync();
    reloadPolicy();
}

void Store::restart()
{
    if (m_test) {
        m_testRestarted.append(u"reboot"_s);
        return;
    }
    auto msg = QDBusMessage::createMethodCall(u"org.kde.LogoutPrompt"_s, u"/LogoutPrompt"_s, u"org.kde.LogoutPrompt"_s, u"promptReboot"_s);
    QDBusConnection::sessionBus().asyncCall(msg);
}

bool Store::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

// ==========================================================================

AppModel::AppModel(QObject *parent)
    : QAbstractListModel(parent)
{
    Store *s = Store::instance();
    connect(s, &Store::loadingChanged, this, &AppModel::refilter);
    connect(s, &Store::installedChanged, this, [this] {
        if (m_installedOnly || m_hideInstalled) refilter();
        else refreshStates();
    });
    connect(s, &Store::jobsChanged, this, &AppModel::refreshStates);
    connect(this, &AppModel::filterChanged, this, [this] {
        if (m_pending) return;
        m_pending = true;
        QTimer::singleShot(0, this, [this] {
            m_pending = false;
            refilter();
        });
    });
}

void AppModel::setCategory(const QString &c)
{
    if (c == m_category) return;
    m_category = c;
    Q_EMIT filterChanged();
}
void AppModel::setSearch(const QString &s)
{
    if (s == m_search) return;
    m_search = s;
    Q_EMIT filterChanged();
}
void AppModel::setInstalledOnly(bool on)
{
    if (on == m_installedOnly) return;
    m_installedOnly = on;
    Q_EMIT filterChanged();
}
void AppModel::setIds(const QStringList &ids)
{
    if (ids == m_ids) return;
    m_ids = ids;
    Q_EMIT filterChanged();
}
void AppModel::setSort(const QString &s)
{
    if (s == m_sort) return;
    m_sort = s;
    Q_EMIT filterChanged();
}
void AppModel::setLimit(int l)
{
    if (l == m_limit) return;
    m_limit = l;
    Q_EMIT filterChanged();
}

void AppModel::setSubcategory(const QString &c)
{
    if (c == m_subcategory) return;
    m_subcategory = c;
    Q_EMIT filterChanged();
}
void AppModel::setKind(const QString &k)
{
    if (k == m_kind) return;
    m_kind = k;
    Q_EMIT filterChanged();
}
void AppModel::setHideInstalled(bool on)
{
    if (on == m_hideInstalled) return;
    m_hideInstalled = on;
    Q_EMIT filterChanged();
}
void AppModel::setPageSize(int n)
{
    if (n == m_pageSize) return;
    m_pageSize = n;
    Q_EMIT filterChanged();
}
void AppModel::setPage(int p)
{
    p = std::clamp(p, 0, pageCount() - 1);
    if (p == m_page) return;
    m_page = p;
    Q_EMIT pageChanged();
    showPage();
}

void AppModel::showPage()
{
    QList<int> rows = m_all;
    if (m_pageSize > 0) rows = m_all.mid(m_page * m_pageSize, m_pageSize);
    beginResetModel();
    m_rows = rows;
    endResetModel();
    Q_EMIT countChanged();
}

void AppModel::refilter()
{
    const Store *s = Store::instance();
    const auto &apps = s->apps();
    QList<int> rows;
    QHash<int, int> score;

    if (!m_ids.isEmpty()) {
        for (const QString &id : m_ids) {
            const int i = s->indexOf(id);
            if (i >= 0) rows.append(i);
        }
    } else {
        const QStringList words = m_search.toLower().split(u' ', Qt::SkipEmptyParts);
        const QStringList wanted = m_subcategory.split(u',', Qt::SkipEmptyParts);
        for (int i = 0; i < apps.size(); ++i) {
            const App &a = apps.at(i);
            if (m_installedOnly && !a.installed()) continue;
            if (m_hideInstalled && a.installed()) continue;
            if (!m_kind.isEmpty() && std::none_of(a.offers.begin(), a.offers.end(), [this](const Offer &o) { return o.kind == m_kind; })) continue;
            // several finer categories ("A,B"): an app of any of them
            if (!wanted.isEmpty() && std::none_of(wanted.cbegin(), wanted.cend(), [&a](const QString &c) { return a.categories.contains(c); })) continue;
            if (!m_category.isEmpty() && m_category != "all"_L1
                && std::none_of(a.categories.begin(), a.categories.end(), [this](const QString &c) { return Catalog::mainCategory(c) == m_category; }))
                continue;
            if (!words.isEmpty()) {
                // every word must be found; the name counts most
                int total = 0;
                const QString name = a.name.toLower();
                for (const QString &w : words) {
                    int sc = 0;
                    if (name.startsWith(w)) sc = 100;
                    else if (name.contains(w)) sc = 60;
                    else if (std::any_of(a.keywords.begin(), a.keywords.end(), [&w](const QString &k) { return k.toLower().contains(w); })) sc = 30;
                    else if (a.summary.toLower().contains(w)) sc = 20;
                    else if (a.id.toLower().contains(w)) sc = 10;
                    if (!sc) {
                        total = 0;
                        break;
                    }
                    total += sc;
                }
                if (!total) continue;
                // apps with pictures and a description first among equals
                score.insert(i, total * 4 + (a.screenshots.isEmpty() ? 0 : 2) + (a.description.isEmpty() ? 0 : 1));
            }
            rows.append(i);
        }
        if (!words.isEmpty()) {
            std::stable_sort(rows.begin(), rows.end(), [&](int x, int y) {
                if (score.value(x) != score.value(y)) return score.value(x) > score.value(y);
                return apps.at(x).name.localeAwareCompare(apps.at(y).name) < 0;
            });
        } else if (m_sort == "recent"_L1) {
            // recently released, with pictures (the ones worth showing)
            rows.erase(std::remove_if(rows.begin(), rows.end(), [&](int i) { return apps.at(i).screenshots.isEmpty(); }), rows.end());
            std::stable_sort(rows.begin(), rows.end(), [&](int x, int y) { return apps.at(x).released > apps.at(y).released; });
        } else if (m_sort == "released"_L1) {
            std::stable_sort(rows.begin(), rows.end(), [&](int x, int y) { return apps.at(x).released > apps.at(y).released; });
        } else {
            std::stable_sort(rows.begin(), rows.end(), [&](int x, int y) { return apps.at(x).name.localeAwareCompare(apps.at(y).name) < 0; });
        }
    }
    if (m_limit > 0 && rows.size() > m_limit) rows.resize(m_limit);

    // a new filter starts again on the first page
    const bool same = rows == m_all;
    m_all = rows;
    if (!same && m_page != 0) {
        m_page = 0;
        Q_EMIT pageChanged();
    }
    m_page = std::min(m_page, pageCount() - 1);
    showPage();
}

void AppModel::refreshStates()
{
    if (m_rows.isEmpty()) return;
    Q_EMIT dataChanged(index(0), index(m_rows.size() - 1), {InstalledRole, BusyRole, ProgressRole, InstalledSourceRole});
}

int AppModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QString AppModel::idAt(int row) const
{
    if (row < 0 || row >= m_rows.size()) return {};
    return Store::instance()->apps().at(m_rows.at(row)).id;
}

QVariant AppModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size()) return {};
    const Store *s = Store::instance();
    const App &a = s->apps().at(m_rows.at(index.row()));
    switch (role) {
    case IdRole:
        return a.id;
    case NameRole:
    case Qt::DisplayRole:
        return a.name;
    case SummaryRole:
        return a.summary;
    case IconRole:
        return a.icon;
    case InstalledRole:
        return a.installed();
    case DeveloperRole:
        return a.developer;
    case BusyRole:
        return s->jobFor(a.id) != nullptr;
    case ProgressRole: {
        const Job *j = s->jobFor(a.id);
        return j ? j->progress : -1;
    }
    case InstalledSourceRole:
        for (const Offer &o : a.offers) {
            if (o.installed) return o.kind == "flatpak"_L1 ? i18n("%1 (Flatpak)", s->sourceName(o.origin)) : i18n("%1 (package)", s->sourceName(o.origin));
        }
        return QString();
    case SourcesRole: {
        QStringList names;
        for (const Offer &o : a.offers) {
            const QString n = s->sourceName(o.origin);
            if (!names.contains(n)) names.append(n);
        }
        return names.join(u" · "_s);
    }
    }
    return {};
}

QHash<int, QByteArray> AppModel::roleNames() const
{
    return {
        {IdRole, "appId"},
        {NameRole, "name"},
        {SummaryRole, "summary"},
        {IconRole, "iconSource"},
        {InstalledRole, "installed"},
        {BusyRole, "busy"},
        {ProgressRole, "progress"},
        {SourcesRole, "sources"},
        {DeveloperRole, "developer"},
        {InstalledSourceRole, "installedSource"},
    };
}

#include "store.moc"
