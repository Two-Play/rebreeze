/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "sys.h"
#include "testhooks.h"

#include <KLocalizedString>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>

#include <fts.h>
#include <ftw.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

// ---- paths ------------------------------------------------------------------------------

bool Paths::testMode()
{
    // only a test build knows the switch (testhooks.h)
    return !TEST_ENV("REBREEZE_STORAGE_TEST").isEmpty();
}

QString Paths::sys(const QString &path)
{
    // the fake root counts only in test mode of a test build
    const QString root = testMode() ? TEST_ENV("REBREEZE_STORAGE_ROOT") : QString();
    if (root.isEmpty()) return path;
    return QDir::cleanPath(root + u'/' + path);
}

QString Paths::home()
{
    return QDir::homePath();
}
QString Paths::cache()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation);
}
QString Paths::data()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
}
QString Paths::config()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
}
QString Paths::trash()
{
    return data() + u"/Trash"_s;
}
QString Paths::downloads()
{
    return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
}
QString Paths::documents()
{
    return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
}
QString Paths::pictures()
{
    return QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
}
QString Paths::videos()
{
    return QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
}
QString Paths::music()
{
    return QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
}

// ---- programs ---------------------------------------------------------------------------

namespace
{
QString fakeBin()
{
    return Paths::testMode() ? TEST_ENV("REBREEZE_STORAGE_FAKEBIN") : QString();
}

// where a program that runs as root may come from: the system's folders
// only, never one the user can write to (~/.local/bin, a PATH entry)
const QStringList kSystemBin = {u"/usr/bin"_s, u"/usr/sbin"_s, u"/bin"_s, u"/sbin"_s};

QString systemProgram(const QString &program)
{
    if (program.startsWith(u'/')) {
        const QFileInfo fi(program);
        return fi.isExecutable() && kSystemBin.contains(fi.absolutePath()) ? program : QString();
    }
    return QStandardPaths::findExecutable(program, kSystemBin);
}

// in test mode a program counts only when it lies in the fake folder
bool allowed(const QString &path)
{
    if (!Paths::testMode()) return true;
    const QString bin = fakeBin();
    if (bin.isEmpty() || path.isEmpty()) return false;
    return QFileInfo(path).absolutePath() == QFileInfo(bin).absoluteFilePath();
}
}

QString Run::find(const QString &program)
{
    QString path;
    if (program.startsWith(u'/')) {
        path = QFileInfo(program).isExecutable() ? program : QString();
    } else if (Paths::testMode()) {
        path = fakeBin().isEmpty() ? QString() : QStandardPaths::findExecutable(program, {fakeBin()});
    } else {
        path = QStandardPaths::findExecutable(program);
    }
    return allowed(path) ? path : QString();
}

Run::Result Run::exec(const QString &program, const QStringList &arguments, int timeoutMs, const QByteArray &input)
{
    Result r;
    const QString path = find(program);
    if (path.isEmpty()) return r;
    QProcess proc;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    // output in a form that can be read
    env.insert(u"LC_ALL"_s, u"C.UTF-8"_s);
    env.insert(u"LANG"_s, u"C.UTF-8"_s);
    env.remove(u"LANGUAGE"_s);
    proc.setProcessEnvironment(env);
    proc.start(path, arguments);
    if (!proc.waitForStarted(10000)) return r;
    r.started = true;
    if (!input.isEmpty()) proc.write(input);
    proc.closeWriteChannel();
    if (!proc.waitForFinished(timeoutMs)) {
        proc.kill();
        proc.waitForFinished(2000);
        r.code = -1;
    } else {
        r.code = proc.exitStatus() == QProcess::NormalExit ? proc.exitCode() : -1;
    }
    r.out = QString::fromUtf8(proc.readAllStandardOutput());
    r.err = QString::fromUtf8(proc.readAllStandardError());
    return r;
}

// ---- administrator rights ---------------------------------------------------------------

Elevate::Result Elevate::run(const QString &program, const QStringList &arguments, int timeoutMs)
{
    Result r;
    QString helper;
    QString path;
    if (Paths::testMode()) {
        // tests never get a real password prompt: only the fake helper
        // in the fake folder (a test build only, testhooks.h)
        helper = TEST_ENV("REBREEZE_STORAGE_ELEVATE");
        if (helper.isEmpty() || !allowed(QFileInfo(helper).absoluteFilePath())) {
            r.status = Status::Blocked;
            return r;
        }
        path = Run::find(program);
    } else {
        // pkexec and the program from the system's folders, never through
        // PATH: a program the user (or anything running as the user) put
        // in an earlier PATH folder must not get root rights
        helper = systemProgram(u"pkexec"_s);
        path = systemProgram(program);
    }
    // the program with its full path: pkexec runs it as root
    if (helper.isEmpty() || path.isEmpty()) {
        r.status = Status::Missing;
        return r;
    }
    r.command = (QStringList{path} + arguments).join(u' ');
    QProcess proc;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"LC_ALL"_s, u"C.UTF-8"_s);
    proc.setProcessEnvironment(env);
    proc.start(helper, QStringList{path} + arguments);
    if (!proc.waitForStarted(10000)) {
        r.status = Status::CannotStart;
        return r;
    }
    if (!proc.waitForFinished(timeoutMs)) {
        proc.kill();
        proc.waitForFinished(2000);
        r.status = Status::Failed;
        r.output = i18n("It took too long and was stopped.");
        return r;
    }
    const int code = proc.exitStatus() == QProcess::NormalExit ? proc.exitCode() : -1;
    // the answer (JSON) alone when it worked, the complaint as well when not
    const QString out = QString::fromLocal8Bit(proc.readAllStandardOutput()).trimmed();
    const QString err = QString::fromLocal8Bit(proc.readAllStandardError()).trimmed();
    r.output = code == 0 ? out : (err + u'\n' + out).trimmed();
    if (code == 0) r.status = Status::Ok;
    else if (code == 126) r.status = Status::Cancelled;    // the password dialog was closed
    else if (code == 127) r.status = Status::NotAuthorized;
    else r.status = Status::Failed;
    return r;
}

QString Elevate::describe(const Result &result, const QString &what)
{
    switch (result.status) {
    case Status::Ok:
        return QString();
    case Status::Cancelled:
        return i18n("%1 was cancelled: the password was not entered.", what);
    case Status::NotAuthorized:
        return i18n("%1 is not allowed for this user.", what);
    case Status::CannotStart:
        return i18n("%1 failed: pkexec could not be started.", what);
    case Status::Missing:
        return i18n("%1 failed: a program it needs is not installed.", what);
    case Status::Blocked:
        return i18n("%1 was not done: administrator actions are blocked in test mode.", what);
    case Status::Failed:
        break;
    }
    QString out = result.output.section(u'\n', -3).trimmed();
    return out.isEmpty() ? i18n("%1 failed.", what) : i18n("%1 failed: %2", what, out);
}

// ---- files ------------------------------------------------------------------------------

namespace
{
QString unescapeMount(const QByteArray &s)
{
    QByteArray out;
    out.reserve(s.size());
    for (int i = 0; i < s.size(); ++i) {
        if (s[i] == '\\' && i + 3 < s.size()) {
            out += char(s.mid(i + 1, 3).toInt(nullptr, 8));
            i += 3;
        } else {
            out += s[i];
        }
    }
    return QString::fromUtf8(out);
}
}

QStringList Fs::mountPoints()
{
    QStringList points;
    QFile f(u"/proc/self/mounts"_s);
    if (!f.open(QIODevice::ReadOnly)) return points;
    for (const QByteArray &line : f.readAll().split('\n')) {
        const QList<QByteArray> parts = line.split(' ');
        if (parts.size() >= 2) points << unescapeMount(parts[1]);
    }
    return points;
}

bool Fs::isMountPoint(const QString &path)
{
    return mountPoints().contains(QDir::cleanPath(path));
}

Fs::Usage Fs::usage(const QString &path)
{
    Usage u;
    const QByteArray start = QFile::encodeName(QDir::cleanPath(path));
    QSet<QString> mounts;
    for (const QString &m : mountPoints()) mounts.insert(m);
    QSet<QPair<quint64, quint64>> seen;    // hard links once
    char *argv[] = {const_cast<char *>(start.constData()), nullptr};
    FTS *fts = fts_open(argv, FTS_PHYSICAL | FTS_NOCHDIR, nullptr);
    if (!fts) return u;
    while (FTSENT *e = fts_read(fts)) {
        switch (e->fts_info) {
        case FTS_D:
            if (e->fts_level > 0 && mounts.contains(QFile::decodeName(e->fts_path))) {
                fts_set(fts, e, FTS_SKIP);
                break;
            }
            [[fallthrough]];
        case FTS_F:
        case FTS_SL:
        case FTS_SLNONE:
        case FTS_DEFAULT: {
            const struct stat *st = e->fts_statp;
            if (st->st_nlink > 1 && !S_ISDIR(st->st_mode)) {
                const auto key = qMakePair(quint64(st->st_dev), quint64(st->st_ino));
                if (seen.contains(key)) break;
                seen.insert(key);
            }
            u.bytes += qint64(st->st_blocks) * 512;
            // the newest file: when the content was last written
            if (!S_ISDIR(st->st_mode)) {
                ++u.files;
                u.newest = qMax(u.newest, qint64(st->st_mtime));
            }
            break;
        }
        default:
            break;
        }
    }
    fts_close(fts);
    return u;
}

bool Fs::isInside(const QString &path, const QString &root)
{
    if (path.isEmpty() || root.isEmpty() || !QDir::isAbsolutePath(path)) return false;
    const QString cleanPath = QDir::cleanPath(path);
    const QString cleanRoot = QDir::cleanPath(root);
    if (!cleanPath.startsWith(cleanRoot + u'/')) return false;
    // the folder it is in, with links resolved, must still be inside
    const QString realRoot = QFileInfo(cleanRoot).canonicalFilePath();
    const QString realParent = QFileInfo(QFileInfo(cleanPath).absolutePath()).canonicalFilePath();
    if (realRoot.isEmpty() || realParent.isEmpty()) return false;
    return realParent == realRoot || realParent.startsWith(realRoot + u'/');
}

namespace
{
thread_local Fs::Removed *t_removed = nullptr;

int makeWritable(const char *path, const struct stat *st, int type, struct FTW *)
{
    // folders without write rights for their owner (read-only module
    // caches): their content could not be removed
    if (type == FTW_D && st->st_uid == geteuid() && (st->st_mode & (S_IWUSR | S_IXUSR)) != (S_IWUSR | S_IXUSR))
        chmod(path, st->st_mode | S_IWUSR | S_IXUSR | S_IRUSR);
    return 0;
}

int removeOne(const char *path, const struct stat *st, int type, struct FTW *)
{
    Fs::Removed *r = t_removed;
    int rc = 0;
    if (type == FTW_DP) {
        rc = rmdir(path);
    } else if (type == FTW_DNR || type == FTW_NS) {
        rc = -1;
        errno = EACCES;
    } else {
        rc = unlink(path);
        if (rc == 0) {
            ++r->files;
            if (st->st_nlink <= 1) r->bytes += qint64(st->st_blocks) * 512;
        }
    }
    if (rc != 0 && r->error.isEmpty()) {
        r->ok = false;
        r->error = QFile::decodeName(path) + u": "_s + QString::fromLocal8Bit(strerror(errno));
    }
    return 0;    // go on with the rest
}
}

Fs::Removed Fs::removeTree(const QString &path, const QString &root)
{
    Removed r;
    const QString clean = QDir::cleanPath(path);
    if (!isInside(clean, root)) {
        r.ok = false;
        r.error = i18n("%1 is not inside %2: not removed.", clean, root);
        return r;
    }
    if (isMountPoint(clean)) {
        r.ok = false;
        r.error = i18n("%1 is a mounted file system: not removed.", clean);
        return r;
    }
    const QByteArray p = QFile::encodeName(clean);
    struct stat st;
    if (lstat(p.constData(), &st) != 0) return r;    // already gone
    if (!S_ISDIR(st.st_mode)) {
        if (unlink(p.constData()) != 0) {
            r.ok = false;
            r.error = clean + u": "_s + QString::fromLocal8Bit(strerror(errno));
        } else {
            r.files = 1;
            if (st.st_nlink <= 1) r.bytes = qint64(st.st_blocks) * 512;
        }
        return r;
    }
    nftw(p.constData(), makeWritable, 32, FTW_PHYS | FTW_MOUNT);
    t_removed = &r;
    nftw(p.constData(), removeOne, 32, FTW_PHYS | FTW_MOUNT | FTW_DEPTH);
    t_removed = nullptr;
    return r;
}

Fs::Removed Fs::moveToTrash(const QString &path, const QString &root)
{
    Removed r;
    const QString clean = QDir::cleanPath(path);
    if (!isInside(clean, root) || isMountPoint(clean)) {
        r.ok = false;
        r.error = i18n("%1 is not inside %2: not moved.", clean, root);
        return r;
    }
    const Usage u = usage(clean);
    if (!QFile::moveToTrash(clean)) {
        r.ok = false;
        r.error = i18n("%1 could not be moved to the Trash.", clean);
        return r;
    }
    r.bytes = u.bytes;
    r.files = qMax<qint64>(1, u.files);
    return r;
}

qint64 Fs::parseSize(const QString &text)
{
    static const QRegularExpression re(u"([0-9]+(?:[.,][0-9]+)?)\\s*([kKMGTP]?)(i?)(B?)"_s);
    const QRegularExpressionMatch m = re.match(text.trimmed());
    if (!m.hasMatch()) return 0;
    double value = QString(m.captured(1)).replace(u',', u'.').toDouble();
    const QString unit = m.captured(2).toUpper();
    // "1.5G" (journalctl) and "KiB" count in 1024, "kB"/"GB" in 1000
    const bool binary = !m.captured(3).isEmpty() || m.captured(4).isEmpty();
    const double base = binary ? 1024.0 : 1000.0;
    const int power = QStringLiteral("KMGTP").indexOf(unit) + 1;
    for (int i = 0; i < power && !unit.isEmpty(); ++i) value *= base;
    return qint64(value);
}
