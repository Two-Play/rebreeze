// SPDX-License-Identifier: GPL-2.0-or-later
#include "snapper.h"
#include "common.h"
#include "testhooks.h"
#include "timeline.h"

#include <KLocalizedString>

#include <QDir>
#include <QStandardPaths>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStorageInfo>
#include <QUuid>

using namespace Qt::StringLiterals;
using namespace Backup;

namespace
{
struct Out {
    int code = -1;
    QByteArray out, err;
};

// a program from the system's folders only, never through PATH: what runs
// as root (pkexec snapper) must not be one the user's PATH put first
QString systemProgram(const QString &name)
{
    return QStandardPaths::findExecutable(name, {u"/usr/bin"_s, u"/usr/sbin"_s, u"/bin"_s, u"/sbin"_s});
}

Out runTool(const QString &program, const QStringList &args, int timeout = 30000)
{
    Out o;
    if (program.isEmpty()) return o;
    QProcess p;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C.UTF-8"_s);
    p.setProcessEnvironment(env);
    p.start(program, args);
    if (!p.waitForStarted(5000)) return o;
    p.closeWriteChannel();
    p.waitForFinished(timeout);
    o.out = p.readAllStandardOutput();
    o.err = p.readAllStandardError();
    o.code = p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1;
    return o;
}

template<typename T>
void later(QObject *ctx, std::function<T()> job, std::function<void(T)> done)
{
    auto *w = new QFutureWatcher<T>(ctx);
    QObject::connect(w, &QFutureWatcherBase::finished, ctx, [w, done] {
        done(w->result());
        w->deleteLater();
    });
    w->setFuture(QtConcurrent::run(job));
}
}

Snapper::Snapper(QObject *parent)
    : QObject(parent)
{
}

QString Snapper::snapper() const
{
    // in the tests only the fake; never the system's snapper
    if (testMode()) return TEST_ENV("REBREEZE_BACKUP_SNAPPER");
    return systemProgram(u"snapper"_s);
}

bool Snapper::available() const
{
    return !snapper().isEmpty();
}

void Snapper::setConfig(const QString &c)
{
    if (c == m_config) return;
    m_config = c;
    m_browsing = -1;
    Q_EMIT browsed();
    refresh();
}

QString Snapper::subvolume() const
{
    for (const QVariant &v : m_configs)
        if (v.toMap().value(u"name"_s) == m_config) return v.toMap().value(u"subvolume"_s).toString();
    return {};
}

qint64 Snapper::snapshotsUsed() const
{
    qint64 sum = 0;
    bool known = false;
    for (const QVariant &v : m_snapshots) {
        const qint64 u = v.toMap().value(u"used"_s).toLongLong();
        if (u >= 0) {
            sum += u;
            known = true;
        }
    }
    return known ? sum : -1;
}

bool Snapper::diskLow() const
{
    if (m_total <= 0 || m_free < 0) return false;
    return m_free < m_total / 10 || m_free < qint64(5) * 1024 * 1024 * 1024;
}

void Snapper::refresh()
{
    const QString bin = snapper();
    if (bin.isEmpty()) {
        m_error = i18n("snapper is not installed.");
        Q_EMIT changed();
        return;
    }
    m_loading = true;
    Q_EMIT changed();
    const int ticket = ++m_ticket;
    const QString wanted = m_config;
    struct Read {
        QVariantList configs, snapshots;
        QVariantMap settings;
        QString config, error;
        qint64 total = -1, free = -1;
    };
    later<Read>(
        this,
        [bin, wanted] {
            Read r;
            const Out c = runTool(bin, {u"--jsonout"_s, u"list-configs"_s});
            if (c.code != 0) {
                r.error = QString::fromUtf8(c.err).contains(u"No permissions"_s) || QString::fromUtf8(c.err).contains(u"permission"_s)
                    ? i18n("Your user may not read the snapshots. The administrator can allow it with ALLOW_USERS in the snapper configuration.")
                    : i18n("Could not read the snapshot configurations.");
                return r;
            }
            for (const QJsonValue &v : QJsonDocument::fromJson(c.out).object().value(u"configs"_s).toArray()) {
                const QJsonObject o = v.toObject();
                r.configs << QVariantMap{{u"name"_s, o.value(u"config"_s).toString()}, {u"subvolume"_s, o.value(u"subvolume"_s).toString()}};
            }
            if (r.configs.isEmpty()) return r;
            r.config = wanted;
            QString subvolume;
            for (const QVariant &v : std::as_const(r.configs))
                if (v.toMap().value(u"name"_s) == wanted) subvolume = v.toMap().value(u"subvolume"_s).toString();
            if (subvolume.isEmpty()) {
                r.config = r.configs.first().toMap().value(u"name"_s).toString();
                subvolume = r.configs.first().toMap().value(u"subvolume"_s).toString();
            }
            const Out l = runTool(bin, {u"--jsonout"_s, u"-c"_s, r.config, u"list"_s});
            if (l.code != 0) {
                r.error = i18n("Your user may not read the snapshots of %1. The administrator can allow it with ALLOW_USERS in the snapper configuration.", subvolume);
            } else {
                for (const QJsonValue &v : QJsonDocument::fromJson(l.out).object().value(r.config).toArray()) {
                    const QJsonObject o = v.toObject();
                    const int number = o.value(u"number"_s).toInt();
                    // 0 is the running system
                    if (number == 0) continue;
                    r.snapshots << QVariantMap{
                        {u"number"_s, number},
                        {u"date"_s, QDateTime::fromString(o.value(u"date"_s).toString(), u"yyyy-MM-dd HH:mm:ss"_s)},
                        {u"type"_s, o.value(u"type"_s).toString()},
                        {u"preNumber"_s, o.value(u"pre-number"_s).toInt()},
                        {u"description"_s, o.value(u"description"_s).toString()},
                        {u"cleanup"_s, o.value(u"cleanup"_s).toString()},
                        {u"used"_s, o.contains(u"used-space"_s) ? o.value(u"used-space"_s).toInteger(-1) : qint64(-1)},
                        {u"userdata"_s, o.value(u"userdata"_s).toObject().toVariantMap()},
                    };
                }
            }
            const Out g = runTool(bin, {u"--jsonout"_s, u"-c"_s, r.config, u"get-config"_s});
            if (g.code == 0) r.settings = QJsonDocument::fromJson(g.out).object().toVariantMap();
            // the disk: the test's numbers, or the subvolume's file system
            const QStringList test = TEST_ENV("REBREEZE_BACKUP_TEST_DISK").split(u',');
            if (testMode() && test.size() == 2) {
                r.total = test[0].toLongLong();
                r.free = test[1].toLongLong();
            } else if (!testMode()) {
                const QStorageInfo info(subvolume);
                r.total = info.bytesTotal();
                r.free = info.bytesAvailable();
            }
            return r;
        },
        [this, ticket](Read r) {
            if (ticket != m_ticket) return;
            m_configs = r.configs;
            m_config = r.config;
            m_snapshots = r.snapshots;
            m_settings = r.settings;
            m_error = r.error;
            m_total = r.total;
            m_free = r.free;
            m_loading = false;
            Q_EMIT changed();
        });
}

QString Snapper::snapshotRoot(int number) const
{
    QString sub = subvolume();
    if (sub == u"/") sub.clear();
    return sub + u"/.snapshots/%1/snapshot"_s.arg(number);
}

void Snapper::browse(int number, const QString &path)
{
    const QString root = snapshotRoot(number);
    const QString sub = subvolume();
    // the path as on the computer: /home/test/… for the home config
    const QString inside = path.isEmpty() ? sub : path;
    QString rel = inside.mid(sub == u"/" ? 0 : sub.size());
    const QString dir = QDir::cleanPath(root + u'/' + rel);
    m_browsing = number;
    m_browsePath = QDir::cleanPath(inside);
    m_entries.clear();
    m_browseError.clear();
    if (!dir.startsWith(root)) {
        Q_EMIT browsed();
        return;
    }
    QDir d(dir);
    if (!d.exists() || !QFileInfo(dir).isReadable()) {
        m_browseError = i18n("Only the administrator can open this snapshot.");
        Q_EMIT browsed();
        return;
    }
    auto infos = d.entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
    std::sort(infos.begin(), infos.end(), [](const QFileInfo &a, const QFileInfo &b) {
        if (a.isDir() != b.isDir()) return a.isDir();
        return QString::localeAwareCompare(a.fileName(), b.fileName()) < 0;
    });
    for (const QFileInfo &fi : infos) {
        m_entries << QVariantMap{{u"name"_s, fi.fileName()},
                                 {u"path"_s, QDir::cleanPath(m_browsePath + u'/' + fi.fileName())},
                                 {u"dir"_s, fi.isDir() && !fi.isSymLink()},
                                 {u"size"_s, fi.isSymLink() ? 0 : fi.size()},
                                 {u"mtime"_s, fi.lastModified()},
                                 {u"readable"_s, fi.isReadable()}};
    }
    Q_EMIT browsed();
}

void Snapper::closeBrowse()
{
    m_browsing = -1;
    m_entries.clear();
    Q_EMIT browsed();
}

bool Snapper::canRestoreInPlace(const QString &path) const
{
    // only into the user's own folders: the system's need the administrator
    // (cleaned first: "/home/me/../other" is not the user's)
    const QString home = QDir::homePath();
    if (!QDir::isAbsolutePath(path) || !QDir::cleanPath(path).startsWith(home + u'/')) return false;
    const QFileInfo parent(QFileInfo(path).path());
    return parent.exists() ? parent.isWritable() : true;
}

void Snapper::restore(int number, const QString &path, const QString &destination, const QString &mode)
{
    if (destination.isEmpty() && !canRestoreInPlace(path)) {
        Q_EMIT restored(false, {}, i18n("Only the administrator may write there. Choose another folder."));
        return;
    }
    const QString sub = subvolume();
    const QString root = snapshotRoot(number);
    const QString src = QDir::cleanPath(root + u'/' + path.mid(sub == u"/" ? 0 : sub.size()));
    // only what lies in the snapshot ("..": nothing beside it)
    if (number <= 0 || !src.startsWith(root + u'/')) {
        Q_EMIT restored(false, {}, i18n("This is not in the snapshot."));
        return;
    }
    QDateTime time;
    for (const QVariant &v : std::as_const(m_snapshots))
        if (v.toMap().value(u"number"_s).toInt() == number) time = v.toMap().value(u"date"_s).toDateTime();
    struct Done {
        bool ok;
        QString where, message;
    };
    later<Done>(
        this,
        [src, path, destination, mode, time] {
            const QString parent = destination.isEmpty() ? QFileInfo(path).path() : destination;
            QDir().mkpath(parent);
            const QString stage = parent + u"/.rebreeze-restore-"_s + QUuid::createUuid().toString(QUuid::Id128).left(12);
            if (!QDir().mkpath(stage)) return Done{false, {}, i18n("Cannot write to %1.", prettyPath(parent))};
            const QString staged = stage + u'/' + QFileInfo(path).fileName();
            const Out c = runTool(u"cp"_s, {u"-a"_s, u"--reflink=auto"_s, u"--"_s, src, staged}, 600000);
            QString error;
            QString where;
            if (c.code == 0) where = placeRestored(staged, path, destination, mode, time, &error);
            else error = i18n("Could not copy from the snapshot: %1", QString::fromUtf8(c.err).trimmed());
            QProcess::execute(u"chmod"_s, {u"-R"_s, u"u+w"_s, stage});
            QProcess::execute(u"rm"_s, {u"-rf"_s, u"--one-file-system"_s, u"--"_s, stage});
            return where.isEmpty() ? Done{false, {}, error} : Done{true, where, {}};
        },
        [this](Done d) { Q_EMIT restored(d.ok, d.where, d.message); });
}

// ---- as the administrator ---------------------------------------------------------

void Snapper::runAsRoot(const QStringList &args)
{
    if (testMode()) {
        // never run in the tests: only recorded
        m_rootCommands << (QStringList{u"pkexec"_s, u"snapper"_s, u"-c"_s, m_config} + args).join(u' ');
        Q_EMIT rootCommandsChanged();
        Q_EMIT rootDone(true, {});
        return;
    }
    // full paths from the system's folders: pkexec would otherwise look
    // for snapper in the caller's PATH
    const QString pkexec = systemProgram(u"pkexec"_s), bin = systemProgram(u"snapper"_s);
    if (pkexec.isEmpty() || bin.isEmpty()) {
        Q_EMIT rootDone(false, i18n("pkexec or snapper is not installed."));
        return;
    }
    const QStringList command = QStringList{pkexec, bin, u"-c"_s, m_config} + args;
    m_rootBusy = true;
    Q_EMIT rootCommandsChanged();
    later<Out>(
        this, [command] { return runTool(command.first(), command.mid(1), 600000); },
        [this](Out o) {
            m_rootBusy = false;
            Q_EMIT rootCommandsChanged();
            // 126/127: polkit refused or was dismissed
            const QString msg = o.code == 0 ? QString()
                : (o.code == 126 || o.code == 127) ? i18n("Not allowed: the administrator password was not given.")
                                                   : QString::fromUtf8(o.err).trimmed();
            Q_EMIT rootDone(o.code == 0, msg);
            refresh();
        });
}

void Snapper::setLimits(int hourly, int daily, int weekly, int monthly, int yearly)
{
    if (m_config.isEmpty()) return;
    runAsRoot({u"set-config"_s, u"TIMELINE_LIMIT_HOURLY=%1"_s.arg(hourly), u"TIMELINE_LIMIT_DAILY=%1"_s.arg(daily),
               u"TIMELINE_LIMIT_WEEKLY=%1"_s.arg(weekly), u"TIMELINE_LIMIT_MONTHLY=%1"_s.arg(monthly),
               u"TIMELINE_LIMIT_YEARLY=%1"_s.arg(yearly)});
}

void Snapper::removeSnapshots(const QList<int> &numbers)
{
    if (m_config.isEmpty() || numbers.isEmpty()) return;
    QStringList args{u"delete"_s};
    for (int n : numbers)
        if (n > 0) args << QString::number(n);
    if (args.size() > 1) runAsRoot(args);
}

void Snapper::cleanUp()
{
    if (m_config.isEmpty()) return;
    runAsRoot({u"cleanup"_s, u"timeline"_s});
}
