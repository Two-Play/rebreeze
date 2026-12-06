/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "store.h"

#include <KIO/ApplicationLauncherJob>
#include <KLocalizedString>
#include <KService>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QLocale>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QThread>
#include <QUrl>

#include <memory>
#include <QTimer>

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
        bus.connect(kPk, m_path, kPkTransaction, u"Finished"_s, this, SLOT(onFinished(uint, uint)));
        bus.connect(kPk, m_path, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this,
                    SLOT(onProperties(QString, QVariantMap, QStringList)));
        call(u"SetHints"_s, {QStringList{interactive ? u"interactive=true"_s : u"interactive=false"_s, u"locale=%1.UTF-8"_s.arg(QLocale().name())}});
    }
    bool valid() const { return !m_path.isEmpty(); }
    QString error() const { return m_error; }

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
    void done(bool ok);

private Q_SLOTS:
    void onPackage(uint info, const QString &id, const QString &summary) { Q_EMIT package(info, id, summary); }
    void onError(uint, const QString &details) { m_error = details; }
    void onDetails(const QVariantMap &values) { Q_EMIT details(values); }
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

// ------------------------------------------------------------------------
// install or remove a distribution package
class PackageJob : public Job
{
    Q_OBJECT
public:
    QString package;
    void start() override
    {
        status = action == "install"_L1 ? i18n("Looking up the package…") : i18n("Preparing…");
        Q_EMIT changed();
        auto *t = new PkTransaction(this);
        if (!t->valid()) return fail(t->error());
        auto ids = std::make_shared<QStringList>();
        connect(t, &PkTransaction::package, this, [ids](uint, const QString &id, const QString &) { ids->append(id); });
        connect(t, &PkTransaction::done, this, [this, t, ids](bool ok) {
            t->deleteLater();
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
    void fail(const QString &message) { Q_EMIT finished(false, message.isEmpty() ? i18n("PackageKit did not say why.") : message); }
};

// ------------------------------------------------------------------------
// the flatpak tool; progress read from its output
class FlatpakJob : public Job
{
    Q_OBJECT
public:
    QStringList arguments;
    void start() override
    {
        status = action == "install"_L1 ? i18n("Downloading…") : action == "remove"_L1 ? i18n("Removing…") : i18n("Updating apps…");
        Q_EMIT changed();
        connect(&m_proc, &QProcess::readyReadStandardOutput, this, [this] { read(m_proc.readAllStandardOutput()); });
        connect(&m_proc, &QProcess::readyReadStandardError, this, [this] { m_err += QString::fromUtf8(m_proc.readAllStandardError()); });
        connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus st) {
            if (st == QProcess::NormalExit && code == 0) Q_EMIT finished(true, {});
            else Q_EMIT finished(false, m_err.trimmed().section(u'\n', -1).trimmed());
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
    bool restartNeeded = false;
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

private:
    void step()
    {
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
        job->action = u"update"_s;
        job->arguments = QStringList{u"update"_s, s, u"-y"_s, u"--noninteractive"_s} + flatpaks.value(s);
        connect(job, &Job::changed, this, [this, job] { part(job->progress); });
        connect(job, &Job::finished, this, [this, job](bool ok, const QString &msg) {
            job->deleteLater();
            if (!ok && !msg.isEmpty()) m_errors.append(msg);
            step();
        });
        job->start();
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
        auto *t = new PkTransaction(this);
        if (!t->valid()) {
            m_errors.append(t->error());
            return step();
        }
        auto ids = std::make_shared<QStringList>();
        connect(t, &PkTransaction::package, this, [ids](uint, const QString &id, const QString &) { ids->append(id); });
        connect(t, &PkTransaction::done, this, [this, t, ids](bool ok) {
            t->deleteLater();
            if (!ok) m_errors.append(t->error());
            if (!ok || ids->isEmpty()) return step();
            download(*ids);
        });
        t->call(u"GetUpdates"_s, {QVariant::fromValue(quint64(0))});
    }
    void download(const QStringList &ids)
    {
        status = i18n("Downloading system updates…");
        Q_EMIT changed();
        auto *t = new PkTransaction(this);
        connect(t, &PkTransaction::percentage, this, [this](int p) { part(p); });
        connect(t, &PkTransaction::done, this, [this, t](bool ok) {
            t->deleteLater();
            if (!ok) {
                m_errors.append(t->error());
                return step();
            }
            // install them while the computer restarts
            auto msg = QDBusMessage::createMethodCall(kPk, kPkPath, u"org.freedesktop.PackageKit.Offline"_s, u"Trigger"_s);
            msg << u"reboot"_s;
            const QDBusMessage r = QDBusConnection::systemBus().call(msg, QDBus::Block, 120000);
            if (r.type() == QDBusMessage::ErrorMessage) m_errors.append(r.errorMessage());
            else restartNeeded = true;
            step();
        });
        t->call(u"UpdatePackages"_s, {QVariant::fromValue(kFlagOnlyTrusted | kFlagOnlyDownload), ids});
    }
    QStringList m_steps;
    QStringList m_errors;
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

    QProcess rpm;
    rpm.start(u"rpm"_s, {u"-qa"_s, u"--qf"_s, u"%{NAME}\\n"_s});
    rpm.waitForFinished(20000);
    const auto names = QString::fromUtf8(rpm.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
    m_rpms = QSet<QString>(names.begin(), names.end());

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
        });
    };
    if (m_running) add(m_running, true);
    for (const Job *j : m_queue) add(j, false);
    return out;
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
    connect(job, &Job::finished, this, [this, job](bool ok, const QString &msg) {
        const QString name = job->title;
        if (auto *u = qobject_cast<UpdateJob *>(job); u && u->restartNeeded) m_restartPending = true;
        m_running = nullptr;
        job->deleteLater();
        readInstalled();
        if (job->action == "update"_L1) {
            m_updates.clear();
            m_updatesChecked = false;
            Q_EMIT updatesChanged();
            if (ok) Q_EMIT message(m_restartPending ? i18n("Updates are ready. They are installed when you restart.") : i18n("Everything is up to date."), false);
        } else if (ok) {
            Q_EMIT message(job->action == "install"_L1 ? i18n("%1 is installed.", name) : i18n("%1 was removed.", name), false);
        }
        if (!ok) Q_EMIT message(msg.isEmpty() ? i18n("%1 did not work.", name) : msg, true);
        Q_EMIT jobsChanged();
        next();
    });
    Q_EMIT jobsChanged();
    job->start();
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

void Store::checkUpdates()
{
    if (m_checking > 0) return;
    m_updates.clear();
    m_checking = 3;
    Q_EMIT updatesChanged();
    auto done = [this] {
        if (--m_checking == 0) m_updatesChecked = true;
        Q_EMIT updatesChanged();
    };

    // Flatpaks of the user and of the system, per remote: one remote that
    // cannot be listed must not hide the updates of the others
    auto list = [this, done](const QString &where, const QString &remote) {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p, where, done] {
            const auto lines = QString::fromUtf8(p->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
            for (const QString &line : lines) {
                const QStringList f = line.split(u'\t');
                const QString id = f.value(0).trimmed();
                if (id.isEmpty()) continue;
                const bool known = std::any_of(m_updates.begin(), m_updates.end(), [&id](const QVariant &v) {
                    return v.toMap().value(u"id"_s).toString() == id;
                });
                if (known) continue;
                const int i = indexOf(id);
                m_updates.append(QVariantMap{
                    {u"kind"_s, u"flatpak"_s},
                    {u"id"_s, id},
                    {u"name"_s, i < 0 ? id : m_apps.at(i).name},
                    {u"icon"_s, i < 0 ? u"application-x-executable"_s : m_apps.at(i).icon},
                    {u"version"_s, f.value(1).trimmed()},
                    {u"detail"_s, i18n("%1 (Flatpak)", sourceName(f.value(2).trimmed()))},
                    {u"installation"_s, where},
                });
            }
            p->deleteLater();
            done();
        });
        p->start(u"flatpak"_s, {u"remote-ls"_s, where, u"--updates"_s, u"--app"_s, u"--columns=application,version,origin"_s, remote});
    };
    for (const QString &where : {u"--user"_s, u"--system"_s}) {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p, where, list, done] {
            const auto lines = QString::fromUtf8(p->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
            for (const QString &line : lines) {
                const QString name = line.section(u'\t', 0, 0).trimmed();
                const QString options = line.section(u'\t', 1);
                if (name.isEmpty() || options.contains("disabled"_L1) || options.contains("no-enumerate"_L1)) continue;
                ++m_checking;
                list(where, name);
            }
            p->deleteLater();
            done();
        });
        p->start(u"flatpak"_s, {u"remotes"_s, where, u"--columns=name,options"_s});
    }

    // distribution packages
    auto *t = new PkTransaction(this);
    if (!t->valid()) {
        t->deleteLater();
        done();
        return;
    }
    connect(t, &PkTransaction::package, this, [this](uint, const QString &pid, const QString &summary) {
        const QString pkg = pid.section(u';', 0, 0);
        // the app that comes with this package, if there is one
        QString name = pkg, icon = u"package-x-generic"_s;
        for (const App &a : std::as_const(m_apps)) {
            const bool match = std::any_of(a.offers.begin(), a.offers.end(), [&](const Offer &o) { return o.kind == "package"_L1 && o.ref == pkg; });
            if (match) {
                name = a.name;
                icon = a.icon;
                break;
            }
        }
        m_updates.append(QVariantMap{
            {u"kind"_s, u"package"_s},
            {u"id"_s, pkg},
            {u"name"_s, name},
            {u"icon"_s, icon},
            {u"version"_s, pid.section(u';', 1, 1)},
            {u"detail"_s, summary},
        });
    });
    connect(t, &PkTransaction::done, this, [t, done](bool) {
        t->deleteLater();
        done();
    });
    t->call(u"GetUpdates"_s, {QVariant::fromValue(quint64(0))});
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

void Store::updateAll()
{
    if (jobFor(QString()) || m_updates.isEmpty()) return;
    auto *job = new UpdateJob;
    for (const QVariant &v : std::as_const(m_updates)) {
        const QVariantMap u = v.toMap();
        if (u.value(u"kind"_s) == "flatpak"_L1) job->flatpaks[u.value(u"installation"_s).toString()].append(u.value(u"id"_s).toString());
        else job->packages = true;
    }
    job->action = u"update"_s;
    job->title = i18n("Updates");
    job->icon = u"update-none"_s;
    enqueue(job);
}

void Store::restart()
{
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
        for (int i = 0; i < apps.size(); ++i) {
            const App &a = apps.at(i);
            if (m_installedOnly && !a.installed()) continue;
            if (m_hideInstalled && a.installed()) continue;
            if (!m_kind.isEmpty() && std::none_of(a.offers.begin(), a.offers.end(), [this](const Offer &o) { return o.kind == m_kind; })) continue;
            if (!m_subcategory.isEmpty() && !a.categories.contains(m_subcategory)) continue;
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
