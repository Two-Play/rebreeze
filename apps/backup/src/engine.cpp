// SPDX-License-Identifier: GPL-2.0-or-later
#include "engine.h"
#include "common.h"
#include "secrets.h"

#include <KLocalizedString>

#include <QDir>
#include <QElapsedTimer>
#include <QStandardPaths>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QTemporaryFile>

#include <sys/stat.h>

using namespace Qt::StringLiterals;

namespace Backup
{
QVariantMap Snapshot::toMap() const
{
    return {{u"id"_s, id},         {u"shortId"_s, shortId}, {u"time"_s, time}, {u"paths"_s, paths},
            {u"added"_s, added},   {u"total"_s, total},     {u"files"_s, files}};
}

QVariantMap Entry::toMap() const
{
    return {{u"name"_s, name}, {u"path"_s, path}, {u"dir"_s, dir}, {u"size"_s, size}, {u"mtime"_s, mtime}, {u"snapshot"_s, snapshot}};
}

QStringList normalizedExcludes(const QStringList &patterns)
{
    QStringList out;
    for (const QString &p : patterns) {
        QString e = expandPath(p);
        while (e.size() > 1 && e.endsWith(u'/')) e.chop(1);
        if (!e.isEmpty() && !out.contains(e)) out << e;
    }
    return out;
}

int Engine::run(const QString &program, const QStringList &args, const QStringList &env, QByteArray *out, QByteArray *err,
                const std::function<void(const QByteArray &)> &onLine, int timeoutMs, qint64 maxOut)
{
    QProcess p;
    QProcessEnvironment e = QProcessEnvironment::systemEnvironment();
    for (const QString &kv : env) {
        const int eq = kv.indexOf(u'=');
        e.insert(kv.left(eq), kv.mid(eq + 1));
    }
    // the tools' messages in English: the app reads some of them
    e.insert(u"LC_ALL"_s, u"C.UTF-8"_s);
    p.setProcessEnvironment(e);
    // not in a folder that may go away during the backup
    p.setWorkingDirectory(u"/"_s);
    p.start(program, args);
    if (!p.waitForStarted(10000)) {
        if (err) *err = p.errorString().toUtf8();
        return -1;
    }
    p.closeWriteChannel();
    QByteArray buffer;
    QElapsedTimer t;
    t.start();
    bool cut = false;
    while (p.state() != QProcess::NotRunning) {
        p.waitForReadyRead(200);
        const QByteArray chunk = p.readAllStandardOutput();
        if (!chunk.isEmpty()) {
            if (onLine) {
                buffer += chunk;
                qsizetype nl;
                // rsync's progress ends its lines with \r
                while ((nl = buffer.indexOf('\n')) >= 0 || (nl = buffer.indexOf('\r')) >= 0) {
                    onLine(buffer.left(nl));
                    buffer.remove(0, nl + 1);
                }
            }
            if (out) out->append(chunk);
            if (maxOut >= 0 && out && out->size() >= maxOut) {
                cut = true;
                p.kill();
                p.waitForFinished(3000);
                break;
            }
        }
        if (err) err->append(p.readAllStandardError());
        else p.readAllStandardError();
        if (timeoutMs > 0 && t.elapsed() > timeoutMs) {
            p.kill();
            p.waitForFinished(3000);
            return -2;
        }
    }
    if (!cut && out) out->append(p.readAllStandardOutput());
    if (err) err->append(p.readAllStandardError());
    if (onLine && !buffer.isEmpty()) onLine(buffer);
    if (cut) return 0;
    return p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -3;
}

static QString lastLine(const QByteArray &text)
{
    const QStringList lines = QString::fromUtf8(text).split(u'\n', Qt::SkipEmptyParts);
    for (auto it = lines.crbegin(); it != lines.crend(); ++it) {
        const QString l = it->trimmed();
        if (!l.isEmpty() && !l.startsWith(u'{')) return l;
    }
    return lines.isEmpty() ? QString() : lines.last().trimmed();
}

// ---- restic -----------------------------------------------------------------------

class ResticEngine : public Engine
{
public:
    explicit ResticEngine(const Repo &repo)
        : m_repo(repo)
        , m_bin(resticPath())
    {
    }
    QString name() const override { return u"restic"_s; }
    bool available() const override { return !m_bin.isEmpty(); }

    QStringList env() const
    {
        QStringList e{u"RESTIC_REPOSITORY="_s + m_repo.location, u"RESTIC_CACHE_DIR="_s + cacheDir() + u"/restic"_s,
                      u"RESTIC_PROGRESS_FPS=2"_s};
        if (m_repo.encrypted) e << u"RESTIC_PASSWORD_COMMAND="_s + Secrets::lookupCommand(m_repo.secretId);
        return e;
    }
    QStringList args(QStringList a) const
    {
        if (!m_repo.encrypted) a << u"--insecure-no-password"_s;
        return a;
    }
    int restic(const QStringList &a, QByteArray *out, QByteArray *err, const std::function<void(const QByteArray &)> &onLine = {},
               qint64 maxOut = -1)
    {
        if (m_bin.isEmpty()) {
            if (err) *err = "restic is not installed";
            return -1;
        }
        return run(m_bin, args(a), env(), out, err, onLine, -1, maxOut);
    }
    Result failed(const QByteArray &err, const QString &what)
    {
        const QString e = QString::fromUtf8(err);
        if (e.contains(u"wrong password"_s) || e.contains(u"no key found"_s))
            return Result::fail(i18n("The password does not open this backup."), e);
        if (e.contains(u"password command failed"_s) || e.contains(u"empty password"_s))
            return Result::fail(i18n("The password is missing from the password store."), e);
        if (e.contains(u"repository does not exist"_s) || e.contains(u"unable to open config file"_s) || e.contains(u"Is there a repository"_s))
            return Result::fail(i18n("There is no backup at the target."), e);
        if (e.contains(u"already locked"_s)) return Result::fail(i18n("The backup is in use by another program."), e);
        return Result::fail(i18nc("what failed: the tool's message", "%1: %2", what, lastLine(err)), e);
    }

    bool exists() override
    {
        // a folder: its config file says it (a wrong password must not
        // look like "no backup", or the app would try to create one)
        if (m_repo.location.startsWith(u'/')) return QFileInfo::exists(m_repo.location + u"/config"_s);
        QByteArray out, err;
        // 10: there is no repository (restic 0.17 and later)
        return restic({u"cat"_s, u"config"_s}, &out, &err) != 10;
    }

    Result init() override
    {
        if (m_repo.location.startsWith(u'/')) QDir().mkpath(m_repo.location);
        QByteArray out, err;
        if (restic({u"init"_s}, &out, &err) != 0) return failed(err, i18n("Could not create the backup"));
        return {};
    }

    Result backup(const QStringList &sources, const QStringList &excludes, const QDateTime &time, const Progress &progress,
                  QString *snapshotId) override
    {
        QTemporaryFile rules(cacheDir() + u"/excludes-XXXXXX"_s);
        if (!rules.open()) return Result::fail(i18n("Could not write the exclusion list"));
        for (const QString &e : normalizedExcludes(excludes)) rules.write(e.toUtf8() + '\n');
        rules.flush();
        QStringList a{u"backup"_s, u"--json"_s, u"--host"_s, m_repo.host, u"--time"_s, time.toString(u"yyyy-MM-dd HH:mm:ss"_s),
                      u"--exclude-caches"_s, u"--exclude-file"_s, rules.fileName()};
        a << sources;
        QByteArray out, err;
        QString id;
        QStringList problems;
        const int code = restic(a, nullptr, &err, [&](const QByteArray &line) {
            const QJsonObject o = QJsonDocument::fromJson(line).object();
            const QString type = o.value(u"message_type"_s).toString();
            if (type == u"status" && progress) {
                const QJsonArray cur = o.value(u"current_files"_s).toArray();
                progress(o.value(u"percent_done"_s).toDouble(), cur.isEmpty() ? QString() : cur.first().toString());
            } else if (type == u"summary") {
                id = o.value(u"snapshot_id"_s).toString();
            } else if (type == u"error") {
                problems << o.value(u"item"_s).toString();
            }
        });
        if (snapshotId) *snapshotId = id;
        // 3: done, but some files could not be read
        if ((code == 0 || code == 3) && !id.isEmpty()) {
            if (code == 3) return {true, i18n("Some files could not be read: %1", problems.mid(0, 3).join(u", "_s)), QString::fromUtf8(err)};
            return {};
        }
        return failed(err, i18n("The backup failed"));
    }

    QList<Snapshot> snapshots(Result *result) override
    {
        QByteArray out, err;
        QList<Snapshot> list;
        if (restic({u"snapshots"_s, u"--json"_s, u"--host"_s, m_repo.host}, &out, &err) != 0) {
            if (result) *result = failed(err, i18n("Could not read the backups"));
            return list;
        }
        for (const QJsonValue &v : QJsonDocument::fromJson(out).array()) {
            const QJsonObject o = v.toObject();
            Snapshot s;
            s.id = o.value(u"id"_s).toString();
            s.shortId = o.value(u"short_id"_s).toString();
            s.time = QDateTime::fromString(o.value(u"time"_s).toString(), Qt::ISODateWithMs).toLocalTime();
            for (const QJsonValue &p : o.value(u"paths"_s).toArray()) s.paths << p.toString();
            const QJsonObject sum = o.value(u"summary"_s).toObject();
            if (!sum.isEmpty()) {
                s.added = sum.value(u"data_added"_s).toInteger(-1);
                s.total = sum.value(u"total_bytes_processed"_s).toInteger(-1);
                s.files = sum.value(u"total_files_processed"_s).toInteger(-1);
            }
            list << s;
        }
        std::sort(list.begin(), list.end(), [](const Snapshot &a, const Snapshot &b) { return a.time < b.time; });
        return list;
    }

    static Entry node(const QJsonObject &o)
    {
        Entry e;
        e.name = o.value(u"name"_s).toString();
        e.path = o.value(u"path"_s).toString();
        e.dir = o.value(u"type"_s).toString() == u"dir";
        e.size = o.value(u"size"_s).toInteger();
        e.mtime = QDateTime::fromString(o.value(u"mtime"_s).toString(), Qt::ISODateWithMs).toLocalTime();
        return e;
    }

    QList<Entry> list(const QString &snapshot, const QString &dir, Result *result) override
    {
        QByteArray out, err;
        QList<Entry> list;
        if (restic({u"ls"_s, u"--json"_s, snapshot, dir}, &out, &err) != 0) {
            if (result) *result = failed(err, i18n("Could not read the backup"));
            return list;
        }
        QString d = dir;
        while (d.size() > 1 && d.endsWith(u'/')) d.chop(1);
        for (const QByteArray &line : out.split('\n')) {
            const QJsonObject o = QJsonDocument::fromJson(line).object();
            if (o.value(u"struct_type"_s).toString() == u"snapshot" || o.value(u"message_type"_s).toString() == u"snapshot") continue;
            if (!o.contains(u"name"_s) || !o.contains(u"path"_s)) continue;
            Entry e = node(o);
            if (e.path == d || QFileInfo(e.path).path() != d) continue;
            e.snapshot = snapshot;
            list << e;
        }
        return list;
    }

    QList<Entry> find(const QString &snapshot, const QString &text, Result *result) override
    {
        QByteArray out, err;
        QList<Entry> list;
        QStringList a{u"find"_s, u"--json"_s, u"-i"_s, u"--host"_s, m_repo.host};
        if (!snapshot.isEmpty()) a << u"--snapshot"_s << snapshot;
        a << u"*"_s + text + u"*"_s;
        if (restic(a, &out, &err) != 0) {
            if (result) *result = failed(err, i18n("The search failed"));
            return list;
        }
        for (const QJsonValue &v : QJsonDocument::fromJson(out).array()) {
            const QJsonObject o = v.toObject();
            for (const QJsonValue &m : o.value(u"matches"_s).toArray()) {
                Entry e = node(m.toObject());
                if (e.name.isEmpty()) e.name = QFileInfo(e.path).fileName();
                if (!e.name.contains(text, Qt::CaseInsensitive)) continue;
                e.snapshot = o.value(u"snapshot"_s).toString();
                list << e;
            }
        }
        return list;
    }

    QByteArray read(const QString &snapshot, const QString &path, qint64 max, Result *result) override
    {
        QByteArray out, err;
        const int code = restic({u"dump"_s, snapshot, path}, &out, &err, {}, max);
        if (code != 0 && out.isEmpty() && result) *result = failed(err, i18n("Could not read the file"));
        return out.left(max);
    }

    Result restore(const QString &snapshot, const QString &path, const QString &stage) override
    {
        QByteArray out, err;
        if (restic({u"restore"_s, snapshot, u"--target"_s, stage, u"--include"_s, path}, &out, &err) != 0)
            return failed(err, i18n("Could not restore"));
        if (!QFileInfo::exists(stage + path)) return Result::fail(i18n("The backup has no %1", prettyPath(path)));
        return {};
    }

    Result remove(const QStringList &ids) override
    {
        if (ids.isEmpty()) return {};
        QByteArray out, err;
        if (restic(QStringList{u"forget"_s} + ids + QStringList{u"--prune"_s}, &out, &err) != 0)
            return failed(err, i18n("Could not remove old backups"));
        return {};
    }

    qint64 repoSize() override
    {
        QByteArray out, err;
        if (restic({u"stats"_s, u"--json"_s, u"--mode"_s, u"raw-data"_s}, &out, &err) != 0) return -1;
        return QJsonDocument::fromJson(out).object().value(u"total_size"_s).toInteger(-1);
    }

    qint64 freedBy(const QString &) override { return -1; }

private:
    Repo m_repo;
    QString m_bin;
};

// ---- rsync ------------------------------------------------------------------------

class RsyncEngine : public Engine
{
public:
    explicit RsyncEngine(const Repo &repo)
        : m_repo(repo)
        , m_base(repo.location + u"/rebreeze-backup-rsync/"_s + repo.host)
    {
    }
    QString name() const override { return u"rsync"_s; }
    bool available() const override { return rsyncAvailable(); }
    bool exists() override { return QFileInfo(m_base).isDir() && !m_repo.encrypted; }

    Result init() override
    {
        if (m_repo.encrypted) return Result::fail(i18n("Encrypted backups need restic."));
        if (!m_repo.location.startsWith(u'/')) return Result::fail(i18n("rsync backs up only to folders."));
        if (!QDir().mkpath(m_base)) return Result::fail(i18n("Could not create %1", m_base));
        return {};
    }

    static bool isStamp(const QString &name)
    {
        static const QRegularExpression re(u"^\\d{4}-\\d\\d-\\d\\dT\\d{6}$"_s);
        return re.match(name).hasMatch();
    }
    QStringList stamps() const
    {
        QStringList out;
        const auto names = QDir(m_base).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
        for (const QString &n : names)
            if (isStamp(n)) out << n;
        return out;
    }

    // the sizes of a backup: all of it, and what is only in it (files with
    // one link: new or changed since the backup before)
    static void measure(const QString &root, qint64 *total, qint64 *unique, qint64 *files)
    {
        *total = *unique = *files = 0;
        QDirIterator it(root, QDir::Files | QDir::Hidden | QDir::System | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString f = it.next();
            struct stat st;
            if (::lstat(QFile::encodeName(f).constData(), &st) != 0 || !S_ISREG(st.st_mode)) continue;
            *total += st.st_size;
            ++*files;
            if (st.st_nlink == 1) *unique += st.st_size;
        }
    }

    Result backup(const QStringList &sources, const QStringList &excludes, const QDateTime &time, const Progress &progress,
                  QString *snapshotId) override
    {
        if (!rsyncAvailable()) return Result::fail(i18n("rsync is not installed."));
        if (Result r = init(); !r.ok) return r;
        const QString stamp = time.toString(u"yyyy-MM-ddTHHmmss"_s);
        const QString dest = m_base + u'/' + stamp;
        if (QFileInfo::exists(dest)) return Result::fail(i18n("There is already a backup from this second."));
        const QString partial = dest + u".partial"_s;
        QTemporaryFile rules(cacheDir() + u"/excludes-XXXXXX"_s);
        if (!rules.open()) return Result::fail(i18n("Could not write the exclusion list"));
        for (const QString &e : normalizedExcludes(excludes)) rules.write("- " + e.toUtf8() + '\n');
        rules.flush();
        QStringList a{u"-a"_s, u"-H"_s, u"--relative"_s, u"--delete"_s, u"--numeric-ids"_s, u"--info=progress2"_s, u"--no-inc-recursive"_s,
                      u"--exclude-from="_s + rules.fileName()};
        const QStringList before = stamps();
        if (!before.isEmpty()) a << u"--link-dest="_s + m_base + u'/' + before.last();
        for (QString s : sources) {
            while (s.size() > 1 && s.endsWith(u'/')) s.chop(1);
            a << s;
        }
        a << partial + u'/';
        QByteArray err;
        static const QRegularExpression pct(u"(\\d+)%"_s);
        const int code = run(u"rsync"_s, a, {}, nullptr, &err, [&](const QByteArray &line) {
            const auto m = pct.match(QString::fromUtf8(line));
            if (m.hasMatch() && progress) progress(m.captured(1).toDouble() / 100.0, QString());
        });
        // 24: files vanished during the backup; 23: some could not be read
        if (code != 0 && code != 23 && code != 24) {
            qWarning().noquote() << "rsync" << a.join(u' ') << "failed:" << code << err;
            return Result::fail(i18n("The backup failed: %1", lastLine(err)), QString::fromUtf8(err));
        }
        qint64 total, unique, files;
        measure(partial, &total, &unique, &files);
        QJsonObject info{{u"time"_s, time.toString(Qt::ISODate)}, {u"paths"_s, QJsonArray::fromStringList(sources)},
                         {u"added"_s, unique}, {u"total"_s, total}, {u"files"_s, files}};
        QFile meta(dest + u".json"_s);
        if (meta.open(QIODevice::WriteOnly)) meta.write(QJsonDocument(info).toJson());
        if (!QDir().rename(partial, dest)) return Result::fail(i18n("Could not finish the backup folder"));
        if (snapshotId) *snapshotId = stamp;
        if (code == 23) return {true, i18n("Some files could not be read."), QString::fromUtf8(err)};
        return {};
    }

    QList<Snapshot> snapshots(Result *) override
    {
        QList<Snapshot> list;
        for (const QString &n : stamps()) {
            Snapshot s;
            s.id = n;
            s.shortId = n;
            s.time = QDateTime::fromString(n, u"yyyy-MM-ddTHHmmss"_s);
            QFile meta(m_base + u'/' + n + u".json"_s);
            if (meta.open(QIODevice::ReadOnly)) {
                const QJsonObject o = QJsonDocument::fromJson(meta.readAll()).object();
                for (const QJsonValue &p : o.value(u"paths"_s).toArray()) s.paths << p.toString();
                s.added = o.value(u"added"_s).toInteger(-1);
                s.total = o.value(u"total"_s).toInteger(-1);
                s.files = o.value(u"files"_s).toInteger(-1);
            }
            list << s;
        }
        return list;
    }

    // a path in a backup, only below the backup's folder
    QString local(const QString &snapshot, const QString &path) const
    {
        if (!isStamp(snapshot)) return {};
        const QString root = m_base + u'/' + snapshot;
        const QString p = QDir::cleanPath(root + u'/' + path);
        if (p != root && !p.startsWith(root + u'/')) return {};
        return p;
    }

    static Entry entry(const QFileInfo &fi, const QString &root, const QString &snapshot)
    {
        Entry e;
        e.name = fi.fileName();
        e.path = fi.absoluteFilePath().mid(root.size());
        e.dir = fi.isDir() && !fi.isSymLink();
        e.size = fi.isSymLink() ? 0 : fi.size();
        e.mtime = fi.lastModified();
        e.snapshot = snapshot;
        return e;
    }

    QList<Entry> list(const QString &snapshot, const QString &dir, Result *result) override
    {
        QList<Entry> out;
        const QString p = local(snapshot, dir);
        if (p.isEmpty() || !QFileInfo(p).isDir()) {
            if (result) *result = Result::fail(i18n("The backup has no %1", prettyPath(dir)));
            return out;
        }
        const QString root = m_base + u'/' + snapshot;
        const auto infos = QDir(p).entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
        for (const QFileInfo &fi : infos) out << entry(fi, root, snapshot);
        return out;
    }

    QList<Entry> find(const QString &snapshot, const QString &text, Result *) override
    {
        QList<Entry> out;
        const QStringList which = snapshot.isEmpty() ? stamps() : QStringList{snapshot};
        for (const QString &s : which) {
            const QString root = m_base + u'/' + s;
            if (!isStamp(s)) continue;
            QDirIterator it(root, QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
            while (it.hasNext() && out.size() < 2000) {
                it.next();
                if (it.fileName().contains(text, Qt::CaseInsensitive)) out << entry(it.fileInfo(), root, s);
            }
        }
        return out;
    }

    QByteArray read(const QString &snapshot, const QString &path, qint64 max, Result *result) override
    {
        QFile f(local(snapshot, path));
        if (!f.open(QIODevice::ReadOnly)) {
            if (result) *result = Result::fail(i18n("Could not read the file"));
            return {};
        }
        return f.read(max);
    }

    Result restore(const QString &snapshot, const QString &path, const QString &stage) override
    {
        const QString p = local(snapshot, path);
        if (p.isEmpty() || !QFileInfo::exists(p)) return Result::fail(i18n("The backup has no %1", prettyPath(path)));
        QByteArray err;
        // "root/./path": --relative keeps the part after the dot
        const QString src = m_base + u'/' + snapshot + u"/."_s + QDir::cleanPath(path);
        if (run(u"rsync"_s, {u"-a"_s, u"-H"_s, u"--relative"_s, src, stage + u'/'}, {}, nullptr, &err) != 0)
            return Result::fail(i18n("Could not restore: %1", lastLine(err)), QString::fromUtf8(err));
        return {};
    }

    Result remove(const QStringList &ids) override
    {
        for (const QString &id : ids) {
            const QString dir = local(id, u"/"_s);
            const QFileInfo fi(dir);
            if (dir.isEmpty() || !fi.isDir() || fi.isSymLink()) continue;
            // backups keep read-only folders read-only: make them writable
            // for the owner first; never across into another file system
            QByteArray err;
            run(u"chmod"_s, {u"-R"_s, u"u+w"_s, dir}, {}, nullptr, &err);
            if (run(u"rm"_s, {u"-rf"_s, u"--one-file-system"_s, u"--"_s, dir}, {}, nullptr, &err) != 0)
                return Result::fail(i18n("Could not remove %1", id), QString::fromUtf8(err));
            QFile::remove(m_base + u'/' + id + u".json"_s);
        }
        return {};
    }

    qint64 repoSize() override
    {
        if (!QFileInfo(m_base).isDir()) return 0;
        QByteArray out, err;
        // du counts hard links once: the real use
        if (run(u"du"_s, {u"-sb"_s, m_base}, {}, &out, &err) != 0) return -1;
        return out.split('\t').value(0).trimmed().toLongLong();
    }

    qint64 freedBy(const QString &snapshot) override
    {
        const QString dir = local(snapshot, u"/"_s);
        if (dir.isEmpty()) return -1;
        qint64 total, unique, files;
        measure(dir, &total, &unique, &files);
        return unique;
    }

private:
    Repo m_repo;
    QString m_base;
};

// ---- choice -----------------------------------------------------------------------

std::unique_ptr<Engine> Engine::create(const Repo &repo)
{
    if (repo.engine == u"rsync") return std::make_unique<RsyncEngine>(repo);
    return std::make_unique<ResticEngine>(repo);
}

QString Engine::resticPath()
{
    return findProgram(u"restic"_s);
}

QString Engine::resticVersion()
{
    const QString bin = resticPath();
    if (bin.isEmpty()) return {};
    QByteArray out, err;
    if (run(bin, {u"version"_s}, {}, &out, &err, {}, 5000) != 0) return {};
    // "restic 0.19.1 compiled with go…"
    return QString::fromUtf8(out).section(u' ', 1, 1);
}

bool Engine::rsyncAvailable()
{
    return !QStandardPaths::findExecutable(u"rsync"_s).isEmpty();
}
}
