// SPDX-License-Identifier: GPL-2.0-or-later
#include "backups.h"
#include "common.h"
#include "retention.h"
#include "secrets.h"
#include "settings.h"
#include "system.h"

#include <KFormat>
#include <KLocalizedString>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLockFile>
#include <QStorageInfo>
#include <QUrl>

using namespace Qt::StringLiterals;
using namespace Backup;

namespace
{
QString stateFile()
{
    return stateDir() + u"/state.json"_s;
}

QDateTime dateOf(const QJsonObject &o, const char *key)
{
    return QDateTime::fromString(o.value(QLatin1String(key)).toString(), Qt::ISODate);
}

// a share (smb://, sftp://, …) as a local folder, through kio-fuse
QString fuseMount(const QString &url)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.KIOFuse"_s, u"/org/kde/KIOFuse"_s, u"org.kde.KIOFuse.VFS"_s, u"mountUrl"_s);
    msg << url;
    const QDBusReply<QString> reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 60000);
    return reply.isValid() ? reply.value() : QString();
}
}

Backups::Backups(Settings *settings, System *system, Drives *drives, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_system(system)
    , m_drives(drives)
{
    loadState();
    // the background part writes it: follow along
    if (!QFile::exists(stateFile())) saveState();
    m_watcher.addPath(stateFile());
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] {
        loadState();
        if (!m_watcher.files().contains(stateFile())) m_watcher.addPath(stateFile());
        Q_EMIT stateChanged();
    });
    connect(m_settings, &Settings::changed, this, [this] { Q_EMIT stateChanged(); });
    connect(m_drives, &Drives::changed, this, [this] {
        if (m_settings->targetKind() == u"drive") refresh();
    });
    m_passwordStored = Secrets::has(m_settings->repoId());
}

// ---- state ------------------------------------------------------------------------

void Backups::loadState()
{
    QFile f(stateFile());
    m_state = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
}

void Backups::saveState()
{
    QFile f(stateFile() + u".new"_s);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(QJsonDocument(m_state).toJson());
    f.close();
    QFile::remove(stateFile());
    f.rename(stateFile());
    if (!m_watcher.files().contains(stateFile())) m_watcher.addPath(stateFile());
}

QDateTime Backups::lastSuccess() const
{
    return dateOf(m_state, "lastSuccess");
}

QDateTime Backups::lastAttempt() const
{
    return dateOf(m_state, "lastAttempt");
}

QString Backups::lastError() const
{
    return m_state.value(u"lastError"_s).toString();
}

QString Backups::lastWarning() const
{
    return m_state.value(u"lastWarning"_s).toString();
}

QVariantList Backups::history() const
{
    QVariantList out;
    for (const QJsonValue &v : m_state.value(u"history"_s).toArray()) {
        QVariantMap m = v.toObject().toVariantMap();
        m.insert(u"time"_s, QDateTime::fromString(m.value(u"time"_s).toString(), Qt::ISODate));
        out.prepend(m);
    }
    return out;
}

QDateTime Backups::nextRun() const
{
    const qint64 every = m_settings->interval();
    if (!m_settings->configured() || every <= 0) return {};
    const QDateTime last = lastSuccess();
    if (!last.isValid()) return now();
    const QDateTime next = last.addSecs(every);
    return next < now() ? now() : next;
}

bool Backups::stale() const
{
    const int days = m_settings->warnDays();
    if (!m_settings->configured() || days <= 0) return false;
    const QDateTime last = lastSuccess();
    // never backed up: stale once it was set up that long ago
    const QDateTime since = last.isValid() ? last : dateOf(m_state, "configuredAt");
    return since.isValid() && since.addDays(days) < now();
}

void Backups::setPaused(const QString &reason)
{
    if (m_paused == reason) return;
    m_paused = reason;
    Q_EMIT stateChanged();
}

// ---- target -----------------------------------------------------------------------

QString Backups::resolveTarget(bool mount)
{
    const QString kind = m_settings->targetKind();
    if (kind == u"drive") {
        const QString p = m_drives->mountPath(m_settings->targetDrive(), mount);
        // on the drive in a folder of its own, if one was chosen
        const QString sub = m_settings->targetPath();
        return p.isEmpty() ? p : (sub.isEmpty() ? p : p + u'/' + sub);
    }
    const QString path = m_settings->targetPath();
    if (kind == u"network") {
        const QUrl url(path);
        // restic speaks SFTP itself
        if (url.scheme() == u"sftp" && m_settings->engineInUse() == u"restic") {
            QString user = url.userName().isEmpty() ? QString() : url.userName() + u'@';
            QString host = url.host() + (url.port() > 0 ? u":%1"_s.arg(url.port()) : QString());
            return u"sftp:%1%2:%3"_s.arg(user, host, url.path());
        }
        if (url.isLocalFile() || path.startsWith(u'/')) return QFileInfo(url.isLocalFile() ? url.toLocalFile() : path).isDir() ? path : QString();
        if (testMode()) return {};
        return fuseMount(path);
    }
    return QFileInfo(path).isDir() ? path : QString();
}

Repo Backups::currentRepo(bool mount)
{
    const QString target = resolveTarget(mount);
    if (target.isEmpty()) return {};
    Repo r = m_settings->repoAt(target);
    if (r.encrypted) r.location += u"-encrypted"_s;
    return r;
}

QStringList Backups::excludesFor(const QString &target) const
{
    QStringList ex = m_settings->effectiveExcludes();
    // never the backup into itself
    if (target.startsWith(u'/')) ex << target;
    return ex;
}

void Backups::updateTarget()
{
    const QString folder = resolveTarget(false);
    m_targetFolder = folder;
    m_free = m_total = -1;
    if (folder.startsWith(u'/')) {
        if (m_settings->targetKind() == u"drive") {
            for (const QVariant &v : m_drives->list()) {
                const QVariantMap d = v.toMap();
                if (d.value(u"uuid"_s) != m_settings->targetDrive()) continue;
                m_free = d.value(u"free"_s).toLongLong();
                m_total = d.value(u"size"_s).toLongLong();
            }
        }
        if (m_total < 0) {
            const QStorageInfo info(folder);
            m_free = info.bytesAvailable();
            m_total = info.bytesTotal();
        }
    }
    Q_EMIT targetChanged();
}

// ---- reading the target -----------------------------------------------------------

void Backups::refresh()
{
    updateTarget();
    m_passwordStored = Secrets::has(m_settings->repoId());
    Q_EMIT passwordChanged();
    const Repo repo = currentRepo();
    if (repo.location.isEmpty()) {
        m_snapshots.clear();
        m_snapshotsError.clear();
        m_repoSize = -1;
        Q_EMIT snapshotsChanged();
        Q_EMIT targetChanged();
        return;
    }
    m_loading = true;
    Q_EMIT snapshotsChanged();
    const int ticket = ++m_refreshes;
    struct Read {
        QVariantList list;
        QString error;
        qint64 size = -1;
    };
    async<Read>(
        [repo] {
            Read r;
            auto engine = Engine::create(repo);
            // a target without backups yet is not an error
            if (!engine->available() || !engine->exists()) return r;
            Result res;
            const QList<Snapshot> snaps = engine->snapshots(&res);
            if (!res.ok) {
                r.error = res.error;
                return r;
            }
            for (const Snapshot &s : snaps) {
                QVariantMap m = s.toMap();
                m.insert(u"frees"_s, engine->freedBy(s.id));
                r.list << m;
            }
            r.size = engine->repoSize();
            return r;
        },
        [this, ticket](Read r) {
            if (ticket != m_refreshes) return;
            // which ones the retention rules keep
            QList<QDateTime> times;
            for (const QVariant &v : r.list) times << v.toMap().value(u"time"_s).toDateTime();
            const QSet<int> kept = keep(times, m_settings->policy());
            for (int i = 0; i < r.list.size(); ++i) {
                QVariantMap m = r.list[i].toMap();
                m.insert(u"kept"_s, kept.contains(i));
                r.list[i] = m;
            }
            m_snapshots = r.list;
            m_snapshotsError = r.error;
            m_repoSize = r.size;
            m_loading = false;
            Q_EMIT snapshotsChanged();
            Q_EMIT targetChanged();
        });
}

int Backups::pruneCount() const
{
    int n = 0;
    for (const QVariant &v : m_snapshots)
        if (!v.toMap().value(u"kept"_s).toBool()) ++n;
    return n;
}

int Backups::wouldRemove(int hourly, int daily, int weekly, int monthly) const
{
    QList<QDateTime> times;
    for (const QVariant &v : m_snapshots) times << v.toMap().value(u"time"_s).toDateTime();
    return times.size() - keep(times, {hourly, daily, weekly, monthly}).size();
}

bool Backups::resticInstalled() const
{
    return !Engine::resticPath().isEmpty();
}

QString Backups::resticVersion() const
{
    static const QString v = Engine::resticVersion();
    return v;
}

bool Backups::rsyncInstalled() const
{
    return Engine::rsyncAvailable();
}

bool Backups::secretsAvailable() const
{
    return Secrets::available();
}

// ---- the password -----------------------------------------------------------------

bool Backups::setPassword(const QString &password)
{
    if (password.isEmpty()) return false;
    QString id = m_settings->repoId();
    if (id.isEmpty()) {
        id = m_settings->newRepoId();
        m_settings->setRepoId(id);
    }
    QString error;
    const bool ok = Secrets::store(id, password, &error);
    m_passwordStored = ok && Secrets::has(id);
    Q_EMIT passwordChanged();
    return m_passwordStored;
}

void Backups::forgetPassword()
{
    Secrets::clear(m_settings->repoId());
    m_passwordStored = false;
    Q_EMIT passwordChanged();
}

// ---- a backup ---------------------------------------------------------------------

Backups::Outcome Backups::work(const Repo &repo, const QStringList &sources, const QStringList &excludes, const QDateTime &time,
                               const Policy &policy)
{
    Outcome o;
    QElapsedTimer clock;
    clock.start();
    auto engine = Engine::create(repo);
    if (!engine->available()) {
        o.result = Result::fail(repo.engine == u"restic" ? i18n("restic is not installed. Install it from the Store, or choose rsync.")
                                                          : i18n("rsync is not installed."));
        return o;
    }
    if (repo.encrypted && !Secrets::has(repo.secretId)) {
        o.result = Result::fail(i18n("The password of the encrypted backup is not in the password store."));
        return o;
    }
    if (!engine->exists()) {
        o.result = engine->init();
        if (!o.result.ok) return o;
    }
    QMetaObject::invokeMethod(this, [this] {
        m_phase = u"backup"_s;
        Q_EMIT runningChanged();
    });
    o.result = engine->backup(sources, excludes, time,
                              [this](double f, const QString &file) {
                                  QMetaObject::invokeMethod(this, [this, f, file] {
                                      m_progress = f;
                                      if (!file.isEmpty()) m_currentFile = file;
                                      Q_EMIT progressChanged();
                                  });
                              },
                              &o.id);
    if (!o.result.ok) return o;
    // the retention rules
    QMetaObject::invokeMethod(this, [this] {
        m_phase = u"cleanup"_s;
        Q_EMIT runningChanged();
    });
    Result r;
    const QList<Snapshot> snaps = engine->snapshots(&r);
    QList<QDateTime> times;
    for (const Snapshot &s : snaps) {
        times << s.time;
        if (s.id == o.id) o.added = s.added;
    }
    const QSet<int> kept = keep(times, policy);
    QStringList drop;
    for (int i = 0; i < snaps.size(); ++i)
        if (!kept.contains(i)) drop << snaps[i].id;
    if (!drop.isEmpty()) {
        const Result removed = engine->remove(drop);
        if (removed.ok) o.removed = drop.size();
        else if (o.result.error.isEmpty()) o.result.error = removed.error;
    }
    o.seconds = clock.elapsed() / 1000;
    return o;
}

void Backups::record(const Outcome &o, const QDateTime &time)
{
    loadState();
    m_state.insert(u"lastAttempt"_s, time.toString(Qt::ISODate));
    if (o.result.ok) {
        m_state.insert(u"lastSuccess"_s, time.toString(Qt::ISODate));
        m_state.insert(u"lastError"_s, QString());
        m_state.insert(u"lastWarning"_s, o.result.error);
        m_state.insert(u"staleWarned"_s, QString());
    } else {
        m_state.insert(u"lastError"_s, o.result.error);
    }
    QJsonArray h = m_state.value(u"history"_s).toArray();
    h.append(QJsonObject{{u"time"_s, time.toString(Qt::ISODate)},
                         {u"ok"_s, o.result.ok},
                         {u"error"_s, o.result.error},
                         {u"added"_s, o.added},
                         {u"seconds"_s, o.seconds},
                         {u"removed"_s, o.removed}});
    while (h.size() > 50) h.removeFirst();
    m_state.insert(u"history"_s, h);
    saveState();
    if (!o.result.ok) {
        m_system->notify(i18n("Backup failed"), o.result.error, u"dialog-error"_s, 2);
    }
    Q_EMIT stateChanged();
}

void Backups::backupNow()
{
    if (m_running || !m_settings->configured()) return;
    if (!m_state.contains(u"configuredAt"_s)) m_state.insert(u"configuredAt"_s, now().toString(Qt::ISODate));
    const Repo repo = currentRepo(true);
    const QDateTime time = now();
    if (repo.location.isEmpty()) {
        Outcome o;
        o.result = Result::fail(m_settings->targetKind() == u"drive" ? i18n("The backup drive is not plugged in.")
                                                                      : i18n("The backup target cannot be reached."));
        record(o, time);
        Q_EMIT finished(false, o.result.error);
        return;
    }
    auto lock = std::make_shared<QLockFile>(stateDir() + u"/run.lock"_s);
    lock->setStaleLockTime(0);
    if (!lock->tryLock(0)) {
        Q_EMIT finished(false, i18n("A backup is running already."));
        return;
    }
    m_running = true;
    m_progress = 0;
    m_currentFile.clear();
    m_phase = u"backup"_s;
    Q_EMIT runningChanged();
    Q_EMIT progressChanged();
    const QStringList sources = m_settings->effectiveSources();
    const QStringList excludes = excludesFor(repo.location);
    const Policy policy = m_settings->policy();
    async<Outcome>([this, repo, sources, excludes, time, policy] { return work(repo, sources, excludes, time, policy); },
                   [this, time, lock](Outcome o) {
                       lock->unlock();
                       m_running = false;
                       m_phase.clear();
                       Q_EMIT runningChanged();
                       record(o, time);
                       Q_EMIT finished(o.result.ok, o.result.ok ? o.result.error : o.result.error);
                       refresh();
                   });
}

void Backups::cleanUp()
{
    if (m_running) return;
    const Repo repo = currentRepo(true);
    if (repo.location.isEmpty()) return;
    QStringList drop;
    for (const QVariant &v : std::as_const(m_snapshots))
        if (!v.toMap().value(u"kept"_s).toBool()) drop << v.toMap().value(u"id"_s).toString();
    if (drop.isEmpty()) return;
    m_running = true;
    m_phase = u"cleanup"_s;
    Q_EMIT runningChanged();
    async<Result>([repo, drop] { return Engine::create(repo)->remove(drop); },
                  [this](Result r) {
                      m_running = false;
                      m_phase.clear();
                      Q_EMIT runningChanged();
                      Q_EMIT finished(r.ok, r.error);
                      refresh();
                  });
}

void Backups::removeSnapshot(const QString &id)
{
    if (m_running) return;
    const Repo repo = currentRepo(true);
    if (repo.location.isEmpty()) return;
    m_running = true;
    m_phase = u"cleanup"_s;
    Q_EMIT runningChanged();
    async<Result>([repo, id] { return Engine::create(repo)->remove({id}); },
                  [this](Result r) {
                      m_running = false;
                      m_phase.clear();
                      Q_EMIT runningChanged();
                      Q_EMIT finished(r.ok, r.error);
                      refresh();
                  });
}

// ---- the background part ----------------------------------------------------------

void Backups::warnIfStale()
{
    if (!stale()) return;
    // once a day at most
    const QDateTime warned = dateOf(m_state, "staleWarned");
    if (warned.isValid() && warned.addDays(1) > now()) return;
    const QDateTime last = lastSuccess();
    m_system->notify(i18n("No recent backup"),
                     last.isValid() ? i18n("The last backup was %1.", KFormat().formatRelativeDate(last.date(), QLocale::LongFormat))
                                    : i18n("There has been no backup yet."),
                     u"dialog-warning"_s, 1);
    m_state.insert(u"staleWarned"_s, now().toString(Qt::ISODate));
    saveState();
}

int Backups::runScheduled(bool plugEvent)
{
    loadState();
    if (!m_settings->configured()) return 0;
    if (!m_state.contains(u"configuredAt"_s)) {
        m_state.insert(u"configuredAt"_s, now().toString(Qt::ISODate));
        saveState();
    }
    const QDateTime t = now();
    const qint64 every = m_settings->interval();
    bool due = false;
    if (every > 0) {
        const QDateTime last = lastSuccess();
        const QDateTime tried = lastAttempt();
        // after a failure, try again after an hour at most
        due = (!last.isValid() || last.addSecs(every) <= t) && (!tried.isValid() || tried.addSecs(qMin<qint64>(every, 3600)) <= t);
    } else if (m_settings->schedule() == u"plug") {
        // once per plug-in, and at most hourly
        const QDateTime last = lastSuccess();
        due = plugEvent && (!last.isValid() || last.addSecs(3600) <= t);
    }
    if (!due) {
        warnIfStale();
        return 0;
    }
    if (m_settings->pauseOnBattery() && m_system->onBattery()) {
        setPaused(u"battery"_s);
        warnIfStale();
        return 0;
    }
    if (m_settings->pauseOnMetered() && m_settings->targetKind() == u"network" && m_system->metered()) {
        setPaused(u"metered"_s);
        warnIfStale();
        return 0;
    }
    setPaused(QString());
    const Repo repo = currentRepo(true);
    if (repo.location.isEmpty()) {
        // a drive that is not plugged in is no failure: it waits
        if (m_settings->targetKind() == u"drive") {
            warnIfStale();
            return 0;
        }
        Outcome o;
        o.result = Result::fail(i18n("The backup target cannot be reached."));
        record(o, t);
        return 1;
    }
    QLockFile lock(stateDir() + u"/run.lock"_s);
    lock.setStaleLockTime(0);
    if (!lock.tryLock(0)) return 0;
    const Outcome o = work(repo, m_settings->effectiveSources(), excludesFor(repo.location), t, m_settings->policy());
    QCoreApplication::processEvents();
    record(o, t);
    return o.result.ok ? 0 : 1;
}
