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
    explicit PkTransaction(QObject *parent)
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
        bus.connect(kPk, m_path, kPkTransaction, u"Finished"_s, this, SLOT(onFinished(uint, uint)));
        bus.connect(kPk, m_path, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this,
                    SLOT(onProperties(QString, QVariantMap, QStringList)));
        call(u"SetHints"_s, {QStringList{u"interactive=true"_s, u"locale=%1.UTF-8"_s.arg(QLocale().name())}});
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
    void done(bool ok);

private Q_SLOTS:
    void onPackage(uint info, const QString &id, const QString &summary) { Q_EMIT package(info, id, summary); }
    void onError(uint, const QString &details) { m_error = details; }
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
        connect(t, &PkTransaction::percentage, this, [this](int p) {
            progress = p;
            Q_EMIT changed();
        });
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
    void read(const QByteArray &chunk)
    {
        static const QRegularExpression percent(u"(\\d{1,3})%"_s);
        const QString text = QString::fromUtf8(chunk);
        int p = -1;
        auto it = percent.globalMatch(text);
        while (it.hasNext()) p = it.next().captured(1).toInt();
        if (p >= 0 && p <= 100) {
            progress = p;
            Q_EMIT changed();
        }
    }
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
        progress = -1;
        if (s == "packages"_L1) return updatePackages();
        status = i18n("Updating apps…");
        Q_EMIT changed();
        auto *job = new FlatpakJob;
        job->setParent(this);
        job->action = u"update"_s;
        job->arguments = QStringList{u"update"_s, s, u"-y"_s, u"--noninteractive"_s} + flatpaks.value(s);
        connect(job, &Job::changed, this, [this, job] {
            progress = job->progress;
            Q_EMIT changed();
        });
        connect(job, &Job::finished, this, [this, job](bool ok, const QString &msg) {
            job->deleteLater();
            if (!ok && !msg.isEmpty()) m_errors.append(msg);
            step();
        });
        job->start();
    }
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
        connect(t, &PkTransaction::percentage, this, [this](int p) {
            progress = p;
            Q_EMIT changed();
        });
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

// ==========================================================================

Store::Store(QObject *parent)
    : QObject(parent)
{
    s_instance = this;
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
    for (int i = 0; i < m_apps.size(); ++i) m_index.insert(m_apps.at(i).id, i);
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
    };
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
    if (i < 0 || jobFor(id)) return;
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
    job->appId = id;
    job->action = u"install"_s;
    job->title = a.name;
    job->icon = a.icon;
    enqueue(job);
}

void Store::remove(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0 || jobFor(id)) return;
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
        job->appId = id;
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
        if (m_installedOnly) refilter();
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
            if (!m_category.isEmpty()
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
        } else {
            std::stable_sort(rows.begin(), rows.end(), [&](int x, int y) { return apps.at(x).name.localeAwareCompare(apps.at(y).name) < 0; });
        }
    }
    if (m_limit > 0 && rows.size() > m_limit) rows.resize(m_limit);

    beginResetModel();
    m_rows = rows;
    endResetModel();
    Q_EMIT countChanged();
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
