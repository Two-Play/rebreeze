/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "cleaners.h"
#include "sys.h"

#include <KLocalizedString>

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QUrl>

#include <algorithm>
#include <fts.h>
#include <functional>
#include <sys/stat.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
// ---- small tools ------------------------------------------------------------------------

QVariantMap item(const QString &key, const QString &name, const QString &detail, qint64 size, bool checked)
{
    return {{u"key"_s, key}, {u"name"_s, name}, {u"detail"_s, detail}, {u"size"_s, size}, {u"checked"_s, checked},
            {u"kept"_s, false}, {u"reason"_s, QString()}, {u"date"_s, qint64(0)}, {u"path"_s, QString()}};
}

QVariantMap kept(QVariantMap m, const QString &reason)
{
    m[u"kept"_s] = true;
    m[u"checked"_s] = false;
    m[u"reason"_s] = reason;
    return m;
}

int option(const QVariantMap &options, const QString &key, int fallback)
{
    bool ok = false;
    const int v = options.value(key).toInt(&ok);
    return ok ? v : fallback;
}

qint64 nowSecs()
{
    return QDateTime::currentSecsSinceEpoch();
}

// every file below dir: physical, never into another mounted file system
void walkFiles(const QString &dir, const std::function<bool(const QString &, const struct stat &)> &visit, bool skipHidden = false)
{
    QSet<QString> mounts;
    for (const QString &m : Fs::mountPoints()) mounts.insert(m);
    const QByteArray start = QFile::encodeName(QDir::cleanPath(dir));
    char *argv[] = {const_cast<char *>(start.constData()), nullptr};
    FTS *fts = fts_open(argv, FTS_PHYSICAL | FTS_NOCHDIR, nullptr);
    if (!fts) return;
    while (FTSENT *e = fts_read(fts)) {
        if (e->fts_info == FTS_D && e->fts_level > 0) {
            const QString path = QFile::decodeName(e->fts_path);
            if (mounts.contains(path) || (skipHidden && e->fts_name[0] == '.')) fts_set(fts, e, FTS_SKIP);
        } else if (e->fts_info == FTS_F) {
            if (skipHidden && e->fts_name[0] == '.') continue;
            if (!visit(QFile::decodeName(e->fts_path), *e->fts_statp)) break;
        }
    }
    fts_close(fts);
}

// ---- running programs -------------------------------------------------------------------

struct Proc {
    QString name;
    QString exe;
    QString cmdline;
};
struct ProcSnapshot {
    QList<Proc> procs;
    QStringList open;    // the files they have open
    QStringList openBy;  // … and by which program
};

ProcSnapshot readProcs()
{
    ProcSnapshot s;
    const QString procDir = Paths::sys(u"/proc"_s);
    const uint uid = getuid();
    const QFileInfoList entries = QDir(procDir).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
    static const QRegularExpression digits(u"^[0-9]+$"_s);
    for (const QFileInfo &fi : entries) {
        if (!digits.match(fi.fileName()).hasMatch()) continue;
        if (fi.ownerId() != uid) continue;
        const QString base = fi.absoluteFilePath();
        Proc p;
        QFile comm(base + u"/comm"_s);
        if (comm.open(QIODevice::ReadOnly)) p.name = QString::fromUtf8(comm.readAll()).trimmed();
        QFile cmd(base + u"/cmdline"_s);
        if (cmd.open(QIODevice::ReadOnly)) p.cmdline = QString::fromUtf8(cmd.readAll().replace('\0', ' ')).trimmed();
        p.exe = QFile::symLinkTarget(base + u"/exe"_s);
        if (p.exe.isEmpty()) p.exe = QFileInfo(base + u"/exe"_s).symLinkTarget();
        const QFileInfoList fds = QDir(base + u"/fd"_s).entryInfoList(QDir::Files | QDir::System | QDir::NoDotAndDotDot);
        for (const QFileInfo &fd : fds) {
            char buf[4096];
            const ssize_t n = readlink(QFile::encodeName(fd.absoluteFilePath()).constData(), buf, sizeof(buf) - 1);
            if (n <= 0 || buf[0] != '/') continue;
            buf[n] = 0;
            s.open << QFile::decodeName(buf);
            s.openBy << (p.name.isEmpty() ? QFileInfo(p.exe).fileName() : p.name);
        }
        s.procs << p;
    }
    return s;
}

QString usedBy(const ProcSnapshot &s, const QString &path)
{
    const QString clean = QDir::cleanPath(path);
    for (int i = 0; i < s.open.size(); ++i)
        if (s.open[i] == clean || s.open[i].startsWith(clean + u'/')) return s.openBy[i];
    const QString n = QFileInfo(clean).fileName().toLower();
    if (n.size() < 3) return QString();
    for (const Proc &p : s.procs) {
        const QString exeBase = QFileInfo(p.exe).fileName().toLower();
        if (p.name.toLower() == n || exeBase == n) return p.name.isEmpty() ? exeBase : p.name;
        if (n.size() >= 4 && p.cmdline.toLower().contains(u'/' + n + u'/')) return p.name.isEmpty() ? exeBase : p.name;
    }
    return QString();
}

// ---- the categories ---------------------------------------------------------------------

using Scan = Cleaners::ScanResult;
using Clean = Cleaners::CleanResult;

void addRemoved(Clean &r, const Fs::Removed &rm, const QString &key)
{
    r.freed += rm.bytes;
    if (rm.ok) {
        ++r.count;
        r.removedKeys << key;
    } else {
        r.ok = false;
        if (r.message.isEmpty()) r.message = rm.error;
    }
}

// ~/.cache, one item per app
Scan scanCaches(const QVariantMap &options)
{
    Scan s;
    const QString root = Paths::cache();
    const int days = option(options, u"olderThanDays"_s, 0);
    const qint64 cutoff = nowSecs() - qint64(days) * 86400;
    const ProcSnapshot procs = readProcs();
    const QFileInfoList entries = QDir(root).entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDir::Name);
    qint64 looseSize = 0, looseNewest = 0;
    int loose = 0;
    for (const QFileInfo &fi : entries) {
        if (fi.fileName() == u"thumbnails"_s) continue;    // its own category
        const Fs::Usage u = Fs::usage(fi.absoluteFilePath());
        if (!fi.isDir() || fi.isSymLink()) {
            looseSize += u.bytes;
            looseNewest = qMax(looseNewest, u.newest);
            ++loose;
            continue;
        }
        if (days > 0 && u.newest > cutoff) continue;
        QVariantMap m = item(fi.fileName(), fi.fileName(), QString(), u.bytes, true);
        m[u"path"_s] = fi.absoluteFilePath();
        m[u"date"_s] = u.newest * 1000;
        const QString user = usedBy(procs, fi.absoluteFilePath());
        if (fi.fileName() == u"rebreeze-storage"_s) m = kept(m, i18n("This app's own"));
        else if (!user.isEmpty()) m = kept(m, i18n("In use by %1", user));
        s.items << m;
    }
    if (loose > 0 && (days == 0 || looseNewest <= cutoff)) {
        QVariantMap m = item(u"*files"_s, i18n("Loose files"), i18np("%1 file directly in the cache folder", "%1 files directly in the cache folder", loose),
                             looseSize, true);
        m[u"date"_s] = looseNewest * 1000;
        s.items << m;
    }
    std::stable_sort(s.items.begin(), s.items.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"size"_s).toLongLong() > b.toMap().value(u"size"_s).toLongLong();
    });
    return s;
}

Clean cleanCaches(const QVariantList &items)
{
    Clean r;
    const QString root = Paths::cache();
    const ProcSnapshot procs = readProcs();
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString key = m.value(u"key"_s).toString();
        if (key == u"*files"_s) {
            for (const QFileInfo &fi : QDir(root).entryInfoList(QDir::Files | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot))
                addRemoved(r, Fs::removeTree(fi.absoluteFilePath(), root), QString());
            r.removedKeys << key;
            continue;
        }
        if (key.contains(u'/') || key == u"thumbnails"_s || key.isEmpty() || key == u"."_s || key == u".."_s) continue;
        const QString path = root + u'/' + key;
        // started in the meantime, or this app's own: stays
        if (key == u"rebreeze-storage"_s || !usedBy(procs, path).isEmpty()) continue;
        addRemoved(r, Fs::removeTree(path, root), key);
    }
    return r;
}

// ~/.cache/thumbnails
Scan scanThumbnails(const QVariantMap &)
{
    Scan s;
    const QString root = Paths::cache() + u"/thumbnails"_s;
    for (const QFileInfo &fi : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden, QDir::Name)) {
        if (fi.isSymLink()) continue;
        const Fs::Usage u = Fs::usage(fi.absoluteFilePath());
        const QString name = fi.fileName() == u"fail"_s ? i18n("Failed attempts") : i18n("Size: %1", fi.fileName());
        QVariantMap m = item(fi.fileName(), name, i18np("%1 picture", "%1 pictures", u.files), u.bytes, true);
        m[u"path"_s] = fi.absoluteFilePath();
        m[u"date"_s] = u.newest * 1000;
        s.items << m;
    }
    if (s.items.isEmpty()) s.unavailable = true;
    return s;
}

Clean cleanThumbnails(const QVariantList &items)
{
    Clean r;
    const QString root = Paths::cache() + u"/thumbnails"_s;
    for (const QVariant &v : items) {
        const QString key = v.toMap().value(u"key"_s).toString();
        if (key.isEmpty() || key.contains(u'/') || key.startsWith(u'.')) continue;
        addRemoved(r, Fs::removeTree(root + u'/' + key, root), key);
    }
    return r;
}

// ~/.local/share/JetBrains/<product><year>.<n>
Scan scanJetBrains(const QVariantMap &)
{
    Scan s;
    const QString root = Paths::data() + u"/JetBrains"_s;
    static const QRegularExpression re(u"^([A-Za-z][A-Za-z-]*?)(\\d{4})\\.(\\d+)$"_s);
    struct Version {
        QString name;
        int year, minor;
        qint64 size, newest;
    };
    QHash<QString, QList<Version>> products;
    for (const QFileInfo &fi : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (fi.isSymLink()) continue;
        const QRegularExpressionMatch m = re.match(fi.fileName());
        if (!m.hasMatch()) continue;
        const Fs::Usage u = Fs::usage(fi.absoluteFilePath());
        products[m.captured(1)] << Version{fi.fileName(), m.captured(2).toInt(), m.captured(3).toInt(), u.bytes, u.newest};
    }
    if (products.isEmpty()) {
        s.unavailable = true;
        return s;
    }
    const ProcSnapshot procs = readProcs();
    QStringList names = products.keys();
    names.sort();
    for (const QString &product : names) {
        QList<Version> list = products.value(product);
        std::sort(list.begin(), list.end(), [](const Version &a, const Version &b) { return a.year != b.year ? a.year > b.year : a.minor > b.minor; });
        for (int i = 0; i < list.size(); ++i) {
            const Version &v = list[i];
            QVariantMap m = item(v.name, v.name, QString(), v.size, i > 0);
            m[u"path"_s] = root + u'/' + v.name;
            m[u"date"_s] = v.newest * 1000;
            m[u"product"_s] = product;
            if (i == 0) m = kept(m, i18n("Newest version"));
            else {
                const QString user = usedBy(procs, root + u'/' + v.name);
                if (!user.isEmpty()) m = kept(m, i18n("In use by %1", user));
                else m[u"detail"_s] = i18n("Older version, newest is %1", list.first().name);
            }
            s.items << m;
        }
    }
    return s;
}

Clean cleanJetBrains(const QVariantList &items)
{
    Clean r;
    const QString root = Paths::data() + u"/JetBrains"_s;
    static const QRegularExpression re(u"^[A-Za-z][A-Za-z-]*?\\d{4}\\.\\d+$"_s);
    const ProcSnapshot procs = readProcs();
    for (const QVariant &v : items) {
        const QString key = v.toMap().value(u"key"_s).toString();
        if (!re.match(key).hasMatch()) continue;
        if (!usedBy(procs, root + u'/' + key).isEmpty()) continue;
        addRemoved(r, Fs::removeTree(root + u'/' + key, root), key);
    }
    return r;
}

// ~/.local/share/Trash
Scan scanTrash(const QVariantMap &options)
{
    Scan s;
    const QString root = Paths::trash();
    const int days = option(options, u"olderThanDays"_s, 0);
    const QDateTime cutoff = QDateTime::currentDateTime().addDays(-days);
    QSet<QString> listed;
    for (const QFileInfo &fi : QDir(root + u"/info"_s).entryInfoList({u"*.trashinfo"_s}, QDir::Files | QDir::Hidden)) {
        const QString base = fi.completeBaseName();
        QFile f(fi.absoluteFilePath());
        QString original;
        QDateTime deleted;
        if (f.open(QIODevice::ReadOnly)) {
            for (const QByteArray &line : f.readAll().split('\n')) {
                if (line.startsWith("Path=")) original = QUrl::fromPercentEncoding(line.mid(5).trimmed());
                else if (line.startsWith("DeletionDate=")) deleted = QDateTime::fromString(QString::fromLatin1(line.mid(13).trimmed()), Qt::ISODate);
            }
        }
        const QString file = root + u"/files/"_s + base;
        const Fs::Usage u = QFileInfo::exists(file) || QFileInfo(file).isSymLink() ? Fs::usage(file) : Fs::Usage{};
        const bool old = days <= 0 || !deleted.isValid() || deleted < cutoff;
        QVariantMap m = item(base, QFileInfo(original.isEmpty() ? base : original).fileName(),
                             original.isEmpty() ? QString() : i18n("From %1", QFileInfo(original).absolutePath()), u.bytes, old);
        m[u"date"_s] = deleted.isValid() ? deleted.toMSecsSinceEpoch() : qint64(0);
        m[u"path"_s] = file;
        if (!old) m[u"detail"_s] = i18np("Newer than %1 day", "Newer than %1 days", days);
        if (old || days <= 0) s.items << m;
        listed.insert(base);
    }
    // files without their information
    for (const QFileInfo &fi : QDir(root + u"/files"_s).entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot)) {
        if (listed.contains(fi.fileName())) continue;
        QVariantMap m = item(fi.fileName(), fi.fileName(), i18n("Without its deletion date"), Fs::usage(fi.absoluteFilePath()).bytes, true);
        m[u"path"_s] = fi.absoluteFilePath();
        s.items << m;
    }
    std::stable_sort(s.items.begin(), s.items.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"date"_s).toLongLong() < b.toMap().value(u"date"_s).toLongLong();
    });
    return s;
}

Clean cleanTrash(const QVariantList &items)
{
    Clean r;
    const QString root = Paths::trash();
    QSet<QString> gone;
    for (const QVariant &v : items) {
        const QString key = v.toMap().value(u"key"_s).toString();
        if (key.isEmpty() || key.contains(u'/') || key == u"."_s || key == u".."_s) continue;
        const QString file = root + u"/files/"_s + key;
        Fs::Removed rm;
        if (QFileInfo::exists(file) || QFileInfo(file).isSymLink()) rm = Fs::removeTree(file, root + u"/files"_s);
        if (rm.ok) QFile::remove(root + u"/info/"_s + key + u".trashinfo"_s);
        addRemoved(r, rm, key);
        if (rm.ok) gone.insert(key);
    }
    // the folder sizes the Trash keeps for itself
    QFile sizes(root + u"/directorysizes"_s);
    if (!gone.isEmpty() && sizes.open(QIODevice::ReadOnly)) {
        QByteArray kept;
        for (const QByteArray &line : sizes.readAll().split('\n')) {
            const QList<QByteArray> parts = line.split(' ');
            if (line.isEmpty() || (parts.size() >= 3 && gone.contains(QUrl::fromPercentEncoding(parts[2])))) continue;
            kept += line + '\n';
        }
        sizes.close();
        if (sizes.open(QIODevice::WriteOnly | QIODevice::Truncate)) sizes.write(kept);
    }
    return r;
}

// Flatpak: runtimes no app needs, and the data of removed apps
const QStringList keepPrefixes = {u"org.freedesktop.Platform.GL"_s,    u"org.freedesktop.Platform.VAAPI"_s, u"org.freedesktop.Platform.openh264"_s,
                                  u"org.freedesktop.Platform.codecs"_s, u"org.freedesktop.Platform.ffmpeg"_s, u"org.gtk.Gtk3theme."_s,
                                  u"org.kde.KStyle."_s,                u"org.kde.PlatformTheme."_s,          u"org.kde.WaylandDecoration."_s};

QList<QStringList> flatpakRows(const QStringList &args)
{
    QList<QStringList> rows;
    const Run::Result r = Run::exec(u"flatpak"_s, args);
    if (!r.ok()) return rows;
    for (const QString &line : r.out.split(u'\n', Qt::SkipEmptyParts)) {
        const QStringList cols = line.split(u'\t');
        if (cols.value(0) == u"Application ID"_s) continue;
        rows << cols;
    }
    return rows;
}

Scan scanFlatpak(const QVariantMap &)
{
    Scan s;
    if (Run::find(u"flatpak"_s).isEmpty()) {
        s.unavailable = true;
        return s;
    }
    const QList<QStringList> apps = flatpakRows({u"list"_s, u"--app"_s, u"--columns=application,runtime,installation"_s});
    const QList<QStringList> runtimes = flatpakRows({u"list"_s, u"--runtime"_s, u"--columns=application,arch,branch,installation,size"_s});
    QSet<QString> appIds, usedRefs, usedIds;
    for (const QStringList &a : apps) {
        appIds.insert(a.value(0));
        usedRefs.insert(a.value(1));
        usedIds.insert(a.value(1).section(u'/', 0, 0));
    }
    for (const QStringList &rt : runtimes) {
        const QString id = rt.value(0), arch = rt.value(1), branch = rt.value(2), inst = rt.value(3);
        const QString ref = id + u'/' + arch + u'/' + branch;
        if (usedRefs.contains(ref)) continue;
        // extensions of a runtime or app in use (translations, plugins)
        const auto extends = [&](const QSet<QString> &set) {
            return std::any_of(set.cbegin(), set.cend(), [&](const QString &u) { return !u.isEmpty() && id.startsWith(u + u'.'); });
        };
        if (extends(usedIds) || extends(appIds)) continue;
        // graphics drivers, codecs and themes are shared by everything
        if (std::any_of(keepPrefixes.cbegin(), keepPrefixes.cend(), [&](const QString &p) { return id.startsWith(p); })) continue;
        QVariantMap m = item(u"rt:"_s + inst + u':' + ref, id, i18n("Runtime %1, %2 installation", branch, inst), Fs::parseSize(rt.value(4)), true);
        m[u"ref"_s] = u"runtime/"_s + ref;
        m[u"installation"_s] = inst;
        s.items << m;
    }
    // data of apps that are not installed any more
    const QString varApp = Paths::home() + u"/.var/app"_s;
    for (const QFileInfo &fi : QDir(varApp).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        if (fi.isSymLink() || appIds.contains(fi.fileName())) continue;
        const Fs::Usage u = Fs::usage(fi.absoluteFilePath());
        QVariantMap m = item(u"data:"_s + fi.fileName(), fi.fileName(), i18n("Data of a removed app"), u.bytes, false);
        m[u"path"_s] = fi.absoluteFilePath();
        m[u"date"_s] = u.newest * 1000;
        s.items << m;
    }
    return s;
}

Clean cleanFlatpak(const QVariantList &items)
{
    Clean r;
    QHash<QString, QStringList> refs;    // installation: refs
    QHash<QString, QStringList> keys;
    static const QRegularExpression refRe(u"^runtime/[A-Za-z0-9._-]+/[A-Za-z0-9_]+/[A-Za-z0-9._-]+$"_s);
    static const QRegularExpression instRe(u"^[A-Za-z0-9._-]+$"_s);
    const QString varApp = Paths::home() + u"/.var/app"_s;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString key = m.value(u"key"_s).toString();
        if (key.startsWith(u"data:"_s)) {
            const QString id = key.mid(5);
            if (id.isEmpty() || id.contains(u'/') || id.startsWith(u'.')) continue;
            addRemoved(r, Fs::removeTree(varApp + u'/' + id, varApp), key);
        } else if (key.startsWith(u"rt:"_s)) {
            const QString ref = m.value(u"ref"_s).toString(), inst = m.value(u"installation"_s).toString();
            if (!refRe.match(ref).hasMatch() || !instRe.match(inst).hasMatch()) continue;
            refs[inst] << ref;
            keys[inst] << key;
            r.freed += qMax<qint64>(0, m.value(u"size"_s).toLongLong());
        }
    }
    for (auto it = refs.cbegin(); it != refs.cend(); ++it) {
        const QString inst = it.key();
        const QString where = inst == u"user"_s ? u"--user"_s : inst == u"system"_s ? u"--system"_s : u"--installation="_s + inst;
        // flatpak asks polkit itself for the system's installation; it
        // refuses to remove what an app still needs
        const Run::Result res = Run::exec(u"flatpak"_s, QStringList{u"uninstall"_s, u"--noninteractive"_s, u"-y"_s, where} + it.value(), 30 * 60000);
        if (res.ok()) {
            r.count += it.value().size();
            r.removedKeys << keys.value(inst);
        } else {
            r.ok = false;
            r.message = i18n("Flatpak could not remove the runtimes: %1", (res.err + res.out).trimmed().section(u'\n', -2));
        }
    }
    return r;
}

// the system's journal (logs)
Scan scanJournal(const QVariantMap &options)
{
    Scan s;
    const int weeks = qBound(1, option(options, u"keepWeeks"_s, 4), 520);
    qint64 size = -1;
    const Run::Result r = Run::exec(u"journalctl"_s, {u"--disk-usage"_s});
    static const QRegularExpression re(u"take up ([0-9.,]+\\s*[A-Za-z]*)"_s);
    const QRegularExpressionMatch m = re.match(r.out);
    if (r.ok() && m.hasMatch()) size = Fs::parseSize(m.captured(1));
    else if (QFileInfo::exists(Paths::sys(u"/var/log/journal"_s))) size = Fs::usage(Paths::sys(u"/var/log/journal"_s)).bytes;
    if (size < 0 && Run::find(u"journalctl"_s).isEmpty()) {
        s.unavailable = true;
        return s;
    }
    QVariantMap it = item(u"vacuum"_s, i18np("Logs older than %1 week", "Logs older than %1 weeks", weeks), i18n("All logs together take this much"), size, true);
    it[u"weeks"_s] = weeks;
    s.items << it;
    return s;
}

Clean cleanJournal(const QVariantList &items, const QVariantMap &options)
{
    Clean r;
    if (items.isEmpty()) return r;
    const int weeks = qBound(1, option(options, u"keepWeeks"_s, 4), 520);
    const qint64 before = items.first().toMap().value(u"size"_s).toLongLong();
    const Elevate::Result e = Elevate::run(u"journalctl"_s, {u"--vacuum-time=%1weeks"_s.arg(weeks)});
    if (!e.ok()) {
        r.ok = false;
        r.message = Elevate::describe(e, i18n("Removing old logs"));
        return r;
    }
    const Scan after = scanJournal(options);
    const qint64 now = after.items.isEmpty() ? before : after.items.first().toMap().value(u"size"_s).toLongLong();
    r.freed = qMax<qint64>(0, before - now);
    r.count = 1;
    r.removedKeys << u"vacuum"_s;
    return r;
}

// dnf's cache
Scan scanDnf(const QVariantMap &)
{
    Scan s;
    qint64 size = 0;
    bool any = false;
    for (const QString &dir : {u"/var/cache/libdnf5"_s, u"/var/cache/dnf"_s}) {
        const QString p = Paths::sys(dir);
        if (!QFileInfo::exists(p)) continue;
        any = true;
        size += Fs::usage(p).bytes;
    }
    if (!any || Run::find(u"dnf"_s).isEmpty()) {
        s.unavailable = true;
        return s;
    }
    s.items << item(u"cache"_s, i18n("Downloaded packages and package lists"), i18n("Downloaded again when needed"), size, true);
    return s;
}

Clean cleanDnf(const QVariantList &items)
{
    Clean r;
    if (items.isEmpty()) return r;
    const Elevate::Result e = Elevate::run(u"dnf"_s, {u"clean"_s, u"all"_s});
    if (!e.ok()) {
        r.ok = false;
        r.message = Elevate::describe(e, i18n("Emptying the package cache"));
        return r;
    }
    r.freed = items.first().toMap().value(u"size"_s).toLongLong();
    r.count = 1;
    r.removedKeys << u"cache"_s;
    return r;
}

// old kernels
QString runningKernel()
{
    QFile f(Paths::sys(u"/proc/sys/kernel/osrelease"_s));
    if (!f.open(QIODevice::ReadOnly)) return QString();
    return QString::fromLatin1(f.readAll()).trimmed();
}

struct Kernel {
    QString vr;    // version-release.arch, as uname -r says it
    qint64 installed = 0;
    qint64 size = 0;
    QStringList packages;
};

QList<Kernel> installedKernels()
{
    QList<Kernel> out;
    const Run::Result r = Run::exec(u"rpm"_s, {u"-q"_s, u"kernel-core"_s, u"--qf"_s, u"%{VERSION}-%{RELEASE}.%{ARCH}|%{INSTALLTIME}\\n"_s});
    if (!r.ok()) return out;
    for (const QString &line : r.out.split(u'\n', Qt::SkipEmptyParts)) {
        Kernel k;
        k.vr = line.section(u'|', 0, 0).trimmed();
        k.installed = line.section(u'|', 1, 1).toLongLong();
        if (!k.vr.isEmpty()) out << k;
    }
    const Run::Result all = Run::exec(u"rpm"_s, {u"-qa"_s, u"--qf"_s, u"%{NAME}|%{VERSION}-%{RELEASE}.%{ARCH}|%{SIZE}\\n"_s, u"kernel*"_s});
    for (const QString &line : all.out.split(u'\n', Qt::SkipEmptyParts)) {
        const QString name = line.section(u'|', 0, 0), vr = line.section(u'|', 1, 1);
        for (Kernel &k : out) {
            if (k.vr != vr) continue;
            k.size += line.section(u'|', 2, 2).toLongLong();
            k.packages << name + u'-' + vr;
        }
    }
    std::sort(out.begin(), out.end(), [](const Kernel &a, const Kernel &b) { return Cleaners::compareVersions(a.vr, b.vr) > 0; });
    return out;
}

Scan scanKernels(const QVariantMap &options)
{
    Scan s;
    const int keep = qMax(1, option(options, u"keep"_s, 2));
    const QList<Kernel> kernels = installedKernels();
    if (kernels.isEmpty()) {
        s.unavailable = true;
        return s;
    }
    const QString running = runningKernel();
    s.info[u"running"_s] = running;
    for (int i = 0; i < kernels.size(); ++i) {
        const Kernel &k = kernels[i];
        QVariantMap m = item(k.vr, k.vr, i18np("%1 package", "%1 packages", k.packages.size()), k.size, true);
        m[u"date"_s] = k.installed * 1000;
        m[u"packages"_s] = k.packages;
        if (k.vr == running) m = kept(m, i18n("Running now"));
        else if (i < keep) m = kept(m, i18np("The newest", "One of the %1 newest", keep));
        s.items << m;
    }
    return s;
}

Clean cleanKernels(const QVariantList &items)
{
    Clean r;
    const QString running = runningKernel();
    static const QRegularExpression vrRe(u"^[0-9][A-Za-z0-9._+~^-]*$"_s);
    static const QRegularExpression pkgRe(u"^kernel[A-Za-z0-9._+-]*$"_s);
    QStringList packages, keys;
    // the packages as rpm lists them now, never from the page alone
    const QList<Kernel> installed = installedKernels();
    for (const QVariant &v : items) {
        const QString vr = v.toMap().value(u"key"_s).toString();
        if (!vrRe.match(vr).hasMatch() || vr == running || running.isEmpty()) continue;
        for (const Kernel &k : installed) {
            if (k.vr != vr) continue;
            for (const QString &p : k.packages)
                if (pkgRe.match(p).hasMatch() && p.endsWith(u'-' + vr)) packages << p;
            keys << vr;
            r.freed += k.size;
        }
    }
    if (packages.isEmpty()) {
        r.freed = 0;
        return r;
    }
    const Elevate::Result e = Elevate::run(u"dnf"_s, QStringList{u"remove"_s, u"-y"_s} + packages);
    if (!e.ok()) {
        r.ok = false;
        r.freed = 0;
        r.message = Elevate::describe(e, i18n("Removing old kernels"));
        return r;
    }
    r.count = keys.size();
    r.removedKeys = keys;
    return r;
}

// podman and docker
bool isHex(const QString &s)
{
    static const QRegularExpression re(u"^[0-9a-f]{6,64}$"_s);
    return re.match(s).hasMatch();
}

void scanPodman(Scan &s)
{
    const Run::Result ps = Run::exec(u"podman"_s, {u"ps"_s, u"-a"_s, u"--format"_s, u"json"_s});
    const Run::Result im = Run::exec(u"podman"_s, {u"images"_s, u"--format"_s, u"json"_s});
    if (!ps.ok() || !im.ok()) return;
    s.info[u"podman"_s] = true;
    QSet<QString> usedImages;
    for (const QJsonValue &v : QJsonDocument::fromJson(ps.out.toUtf8()).array()) {
        const QJsonObject c = v.toObject();
        const QString id = c.value(u"Id"_s).toString();
        const QString name = c.value(u"Names"_s).toArray().first().toString();
        const QString state = c.value(u"State"_s).toString();
        const bool toolbox = c.value(u"Labels"_s).toObject().value(u"com.github.containers.toolbox"_s).toString() == u"true"_s;
        usedImages.insert(c.value(u"ImageID"_s).toString());
        if (toolbox) {
            // toolboxes stay, running or not: they are the user's systems
            s.items << kept(item(u"podman:ctr:"_s + id, name, i18n("Toolbox"), -1, false), i18n("Toolbox: never removed"));
            continue;
        }
        if (state == u"running"_s || state == u"paused"_s) continue;
        QVariantMap m = item(u"podman:ctr:"_s + id, name, i18n("Stopped container of %1 (podman)", c.value(u"Image"_s).toString()), -1, false);
        m[u"id"_s] = id;
        m[u"tool"_s] = u"podman"_s;
        m[u"kind"_s] = u"container"_s;
        s.items << m;
    }
    for (const QJsonValue &v : QJsonDocument::fromJson(im.out.toUtf8()).array()) {
        const QJsonObject i = v.toObject();
        const QString id = i.value(u"Id"_s).toString();
        if (i.value(u"Containers"_s).toInt() > 0 || usedImages.contains(id)) continue;
        const bool dangling = i.value(u"Dangling"_s).toBool();
        const QString name = i.value(u"Names"_s).toArray().isEmpty() ? i18n("Untagged image") : i.value(u"Names"_s).toArray().first().toString();
        QVariantMap m = item(u"podman:img:"_s + id, name, dangling ? i18n("Left over from a build (podman)") : i18n("Not used by any container (podman)"),
                             qint64(i.value(u"Size"_s).toDouble()), dangling);
        m[u"id"_s] = id;
        m[u"tool"_s] = u"podman"_s;
        m[u"kind"_s] = u"image"_s;
        m[u"date"_s] = qint64(i.value(u"Created"_s).toDouble()) * 1000;
        s.items << m;
    }
}

QList<QJsonObject> jsonLines(const QString &out)
{
    QList<QJsonObject> rows;
    for (const QString &line : out.split(u'\n', Qt::SkipEmptyParts)) rows << QJsonDocument::fromJson(line.toUtf8()).object();
    return rows;
}

void scanDocker(Scan &s)
{
    const Run::Result ps = Run::exec(u"docker"_s, {u"ps"_s, u"-a"_s, u"--format"_s, u"{{json .}}"_s}, 20000);
    const Run::Result im = Run::exec(u"docker"_s, {u"images"_s, u"--format"_s, u"{{json .}}"_s}, 20000);
    if (!ps.ok() || !im.ok()) return;    // not installed, or its service does not run
    s.info[u"docker"_s] = true;
    QSet<QString> usedImages;
    for (const QJsonObject &c : jsonLines(ps.out)) {
        usedImages.insert(c.value(u"Image"_s).toString());
        const QString state = c.value(u"State"_s).toString();
        if (state == u"running"_s || state == u"paused"_s || state == u"restarting"_s) continue;
        QVariantMap m = item(u"docker:ctr:"_s + c.value(u"ID"_s).toString(), c.value(u"Names"_s).toString(),
                             i18n("Stopped container of %1 (Docker)", c.value(u"Image"_s).toString()), -1, false);
        m[u"id"_s] = c.value(u"ID"_s).toString();
        m[u"tool"_s] = u"docker"_s;
        m[u"kind"_s] = u"container"_s;
        s.items << m;
    }
    for (const QJsonObject &i : jsonLines(im.out)) {
        const QString repo = i.value(u"Repository"_s).toString(), tag = i.value(u"Tag"_s).toString(), id = i.value(u"ID"_s).toString();
        const QString name = repo + u':' + tag;
        if (usedImages.contains(name) || usedImages.contains(id) || (tag == u"latest"_s && usedImages.contains(repo))) continue;
        const bool dangling = repo == u"<none>"_s;
        QVariantMap m = item(u"docker:img:"_s + id, dangling ? i18n("Untagged image") : name,
                             dangling ? i18n("Left over from a build (Docker)") : i18n("Not used by any container (Docker)"), Fs::parseSize(i.value(u"Size"_s).toString()),
                             dangling);
        m[u"id"_s] = id;
        m[u"tool"_s] = u"docker"_s;
        m[u"kind"_s] = u"image"_s;
        s.items << m;
    }
}

Scan scanContainers(const QVariantMap &)
{
    Scan s;
    scanPodman(s);
    scanDocker(s);
    if (!s.info.contains(u"podman"_s) && !s.info.contains(u"docker"_s)) s.unavailable = true;
    return s;
}

Clean cleanContainers(const QVariantList &items)
{
    Clean r;
    // containers first: an image can only go once nothing uses it
    for (const QString &kind : {u"container"_s, u"image"_s}) {
        for (const QString &tool : {u"podman"_s, u"docker"_s}) {
            QStringList ids, keys;
            qint64 size = 0;
            for (const QVariant &v : items) {
                const QVariantMap m = v.toMap();
                if (m.value(u"kept"_s).toBool() || m.value(u"tool"_s) != tool || m.value(u"kind"_s) != kind) continue;
                const QString id = m.value(u"id"_s).toString();
                if (!isHex(id)) continue;
                ids << id;
                keys << m.value(u"key"_s).toString();
                size += qMax<qint64>(0, m.value(u"size"_s).toLongLong());
            }
            if (ids.isEmpty()) continue;
            // toolboxes never, even if one was given: asked again here
            if (kind == u"container"_s && tool == u"podman"_s) {
                const Run::Result ps = Run::exec(u"podman"_s, {u"ps"_s, u"-a"_s, u"--format"_s, u"json"_s});
                for (const QJsonValue &v : QJsonDocument::fromJson(ps.out.toUtf8()).array()) {
                    const QJsonObject c = v.toObject();
                    if (c.value(u"Labels"_s).toObject().value(u"com.github.containers.toolbox"_s).toString() != u"true"_s) continue;
                    const QString tid = c.value(u"Id"_s).toString();
                    for (int i = ids.size() - 1; i >= 0; --i) {
                        if (tid.startsWith(ids[i])) {
                            ids.removeAt(i);
                            keys.removeAt(i);
                        }
                    }
                }
                if (ids.isEmpty()) continue;
            }
            const Run::Result res = Run::exec(tool, QStringList{kind == u"container"_s ? u"rm"_s : u"rmi"_s} + ids, 10 * 60000);
            if (res.ok()) {
                r.freed += size;
                r.count += ids.size();
                r.removedKeys << keys;
            } else {
                r.ok = false;
                r.message = (res.err + res.out).trimmed().section(u'\n', -2);
            }
        }
    }
    return r;
}

// Docker Desktop's virtual disk: only shown
Scan scanDockerVm(const QVariantMap &)
{
    Scan s;
    const QString path = Paths::home() + u"/.docker/desktop/vms/0/data/Docker.raw"_s;
    const QFileInfo fi(path);
    if (!fi.exists()) {
        s.unavailable = true;
        return s;
    }
    const qint64 onDisk = Fs::usage(path).bytes;
    QVariantMap m = item(u"vm"_s, i18n("Virtual disk of Docker Desktop"), i18n("Can grow up to its limit"), onDisk, false);
    m[u"limit"_s] = fi.size();
    m[u"path"_s] = path;
    s.items << kept(m, i18n("Change its limit in Docker Desktop's settings (Resources)"));
    s.info[u"limit"_s] = fi.size();
    return s;
}

// coredumps (/var/lib/systemd/coredump)
Scan scanCoredumps(const QVariantMap &)
{
    Scan s;
    const QString dir = Paths::sys(u"/var/lib/systemd/coredump"_s);
    if (!QFileInfo::exists(dir)) {
        s.unavailable = true;
        return s;
    }
    // the program's full path from coredumpctl, where it knows it
    QHash<QString, QString> exes;
    const Run::Result r = Run::exec(u"coredumpctl"_s, {u"--no-pager"_s, u"--json=short"_s, u"list"_s});
    if (r.ok()) {
        for (const QJsonValue &v : QJsonDocument::fromJson(r.out.toUtf8()).array()) {
            const QJsonObject o = v.toObject();
            exes.insert(QString::number(o.value(u"pid"_s).toInteger()), o.value(u"exe"_s).toString());
        }
    }
    for (const QFileInfo &fi : QDir(dir).entryInfoList({u"core.*"_s}, QDir::Files | QDir::Hidden, QDir::Time)) {
        if (fi.isSymLink()) continue;
        // core.<program>.<uid>.<boot>.<pid>.<time>[.zst]
        const QStringList parts = fi.fileName().split(u'.');
        const QString program = parts.value(1);
        const QString exe = exes.value(parts.value(4));
        QVariantMap m = item(fi.fileName(), exe.isEmpty() ? program : QFileInfo(exe).fileName(), exe.isEmpty() ? i18n("Crash report") : exe,
                             Fs::usage(fi.absoluteFilePath()).bytes, true);
        m[u"date"_s] = fi.lastModified().toMSecsSinceEpoch();
        m[u"path"_s] = fi.absoluteFilePath();
        s.items << m;
    }
    return s;
}

Clean cleanCoredumps(const QVariantList &items)
{
    Clean r;
    const QString dir = Paths::sys(u"/var/lib/systemd/coredump"_s);
    static const QRegularExpression nameRe(u"^core\\.[A-Za-z0-9._@:+-]+$"_s);
    QStringList paths, keys;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString key = m.value(u"key"_s).toString();
        if (!nameRe.match(key).hasMatch() || key.contains(u"/"_s) || key.contains(u".."_s)) continue;
        const QFileInfo fi(dir + u'/' + key);
        if (!fi.isFile() || fi.isSymLink()) continue;
        paths << fi.absoluteFilePath();
        keys << key;
        r.freed += qMax<qint64>(0, m.value(u"size"_s).toLongLong());
    }
    if (paths.isEmpty()) {
        r.freed = 0;
        return r;
    }
    const Elevate::Result e = Elevate::run(u"rm"_s, QStringList{u"-f"_s, u"--"_s} + paths);
    if (!e.ok()) {
        r.ok = false;
        r.freed = 0;
        r.message = Elevate::describe(e, i18n("Removing crash reports"));
        return r;
    }
    r.count = paths.size();
    r.removedKeys = keys;
    return r;
}

// old downloads: moved to the Trash
Scan scanDownloads(const QVariantMap &options)
{
    Scan s;
    const QString root = Paths::downloads();
    const int days = qMax(0, option(options, u"olderThanDays"_s, 90));
    const qint64 cutoff = nowSecs() - qint64(days) * 86400;
    if (root.isEmpty() || QDir::cleanPath(root) == QDir::cleanPath(Paths::home()) || !QFileInfo(root).isDir()) {
        s.unavailable = true;
        return s;
    }
    for (const QFileInfo &fi : QDir(root).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System, QDir::Time | QDir::Reversed)) {
        const qint64 mtime = fi.lastModified().toSecsSinceEpoch();
        if (mtime > cutoff) continue;
        QVariantMap m = item(fi.fileName(), fi.fileName(), fi.isDir() && !fi.isSymLink() ? i18n("Folder") : QString(), Fs::usage(fi.absoluteFilePath()).bytes, false);
        m[u"date"_s] = mtime * 1000;
        m[u"path"_s] = fi.absoluteFilePath();
        s.items << m;
    }
    return s;
}

Clean trashItems(const QVariantList &items, const QStringList &roots)
{
    Clean r;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString path = m.value(u"path"_s).toString();
        QString root;
        for (const QString &candidate : roots)
            if (!candidate.isEmpty() && Fs::isInside(path, candidate)) root = candidate;
        if (root.isEmpty()) {
            r.ok = false;
            r.message = i18n("%1 is not in a folder that was chosen: not moved.", path);
            continue;
        }
        addRemoved(r, Fs::moveToTrash(path, root), m.value(u"key"_s).toString());
    }
    return r;
}

// duplicate files, by their content
QStringList duplicateFolders(const QVariantMap &options)
{
    QStringList folders = options.value(u"folders"_s).toStringList();
    if (folders.isEmpty()) folders = {Paths::documents(), Paths::pictures(), Paths::downloads(), Paths::music(), Paths::videos()};
    QStringList out;
    const QString home = QDir::cleanPath(Paths::home());
    for (const QString &f : folders) {
        const QString clean = QDir::cleanPath(f);
        // only inside the home folder, never the whole of it twice
        if (clean == home || !Fs::isInside(clean, home) || !QFileInfo(clean).isDir() || out.contains(clean)) continue;
        out << clean;
    }
    return out;
}

QByteArray hashOf(const QString &path, qint64 limit)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    QCryptographicHash h(QCryptographicHash::Sha256);
    if (limit > 0) h.addData(f.read(limit));
    else if (!h.addData(&f)) return {};
    return h.result();
}

Scan scanDuplicates(const QVariantMap &options)
{
    Scan s;
    const QStringList folders = duplicateFolders(options);
    s.info[u"folders"_s] = folders;
    if (!options.value(u"run"_s).toBool()) {
        s.info[u"notScanned"_s] = true;
        return s;
    }
    const qint64 minSize = qMax<qint64>(1, option(options, u"minKiB"_s, 64)) * 1024;
    QHash<qint64, QStringList> bySize;
    QSet<QPair<quint64, quint64>> inodes;
    for (const QString &folder : folders) {
        walkFiles(folder, [&](const QString &path, const struct stat &st) {
            if (st.st_size < minSize) return true;
            const auto key = qMakePair(quint64(st.st_dev), quint64(st.st_ino));
            if (inodes.contains(key)) return true;    // the same file twice (hard link)
            inodes.insert(key);
            bySize[st.st_size] << path;
            return true;
        });
    }
    int group = 0;
    qint64 extra = 0;
    QList<qint64> sizes = bySize.keys();
    std::sort(sizes.begin(), sizes.end(), std::greater<>());
    for (qint64 size : sizes) {
        const QStringList &paths = bySize.value(size);
        if (paths.size() < 2) continue;
        // the beginning first, the whole file only where that matches
        QHash<QByteArray, QStringList> byHead;
        for (const QString &p : paths) byHead[hashOf(p, 65536)] << p;
        for (const QStringList &same : std::as_const(byHead)) {
            if (same.size() < 2) continue;
            QHash<QByteArray, QStringList> byFull;
            for (const QString &p : same) {
                const QByteArray full = size <= 65536 ? hashOf(p, 65536) : hashOf(p, 0);
                if (!full.isEmpty()) byFull[full] << p;
            }
            for (QStringList copies : std::as_const(byFull)) {
                if (copies.size() < 2) continue;
                ++group;
                // the oldest copy stays
                std::sort(copies.begin(), copies.end(), [](const QString &a, const QString &b) {
                    const qint64 ta = QFileInfo(a).lastModified().toMSecsSinceEpoch(), tb = QFileInfo(b).lastModified().toMSecsSinceEpoch();
                    return ta != tb ? ta < tb : a < b;
                });
                for (int i = 0; i < copies.size(); ++i) {
                    const QFileInfo fi(copies[i]);
                    QVariantMap m = item(copies[i], fi.fileName(), fi.absolutePath(), qint64(QFileInfo(copies[i]).size()), i > 0);
                    m[u"path"_s] = copies[i];
                    m[u"date"_s] = fi.lastModified().toMSecsSinceEpoch();
                    m[u"group"_s] = group;
                    m[u"copies"_s] = copies;
                    if (i == 0) m = kept(m, i18n("Oldest copy: stays"));
                    else extra += fi.size();
                    s.items << m;
                }
            }
        }
    }
    s.info[u"groups"_s] = group;
    s.info[u"extra"_s] = extra;
    return s;
}

Clean cleanDuplicates(const QVariantList &items, const QVariantMap &options)
{
    // never every copy of a file: at least one of each stays
    QSet<QString> chosen;
    for (const QVariant &v : items) chosen.insert(v.toMap().value(u"path"_s).toString());
    QVariantList safe;
    for (const QVariant &v : items) {
        const QStringList copies = v.toMap().value(u"copies"_s).toStringList();
        const bool oneStays = std::any_of(copies.cbegin(), copies.cend(), [&](const QString &c) { return !chosen.contains(c) && QFileInfo::exists(c); });
        if (oneStays) safe << v;
    }
    Clean r = trashItems(safe, duplicateFolders(options));
    if (safe.size() < items.size()) {
        r.ok = false;
        r.message = i18n("One copy of every file stays: %1 not moved.", items.size() - safe.size());
    }
    return r;
}

// large files nobody has touched for a long time
Scan scanLargeOld(const QVariantMap &options)
{
    Scan s;
    const qint64 minSize = qMax<qint64>(1, option(options, u"minMiB"_s, 500)) * 1024 * 1024;
    const int days = qMax(1, option(options, u"olderThanDays"_s, 180));
    const qint64 cutoff = nowSecs() - qint64(days) * 86400;
    const QString trash = QDir::cleanPath(Paths::trash());
    // the person's own files: not inside hidden folders (apps' data, caches)
    walkFiles(Paths::home(), [&](const QString &path, const struct stat &st) {
        if (st.st_size < minSize) return true;
        const qint64 used = qMax(qint64(st.st_mtime), qint64(st.st_atime));
        if (used > cutoff || path.startsWith(trash + u'/')) return true;
        const QFileInfo fi(path);
        QVariantMap m = item(path, fi.fileName(), fi.absolutePath(), qint64(st.st_blocks) * 512, false);
        m[u"path"_s] = path;
        m[u"date"_s] = used * 1000;
        s.items << m;
        return true;
    }, true);
    std::sort(s.items.begin(), s.items.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"size"_s).toLongLong() > b.toMap().value(u"size"_s).toLongLong();
    });
    while (s.items.size() > 200) s.items.removeLast();
    return s;
}

// ---- snapshots --------------------------------------------------------------------------

bool validConfig(const QString &name)
{
    static const QRegularExpression re(u"^[A-Za-z0-9_][A-Za-z0-9_.-]*$"_s);
    return re.match(name).hasMatch();
}

Scan scanSnapshots(const QVariantMap &options)
{
    Scan s;
    if (Run::find(u"snapper"_s).isEmpty()) {
        s.unavailable = true;
        return s;
    }
    const bool elevated = options.value(u"elevated"_s).toBool();
    QJsonObject lists;
    QJsonArray configs;
    auto read = [&](const QStringList &args, QString *error) -> QByteArray {
        if (elevated) {
            const Elevate::Result e = Elevate::run(u"snapper"_s, args, 120000);
            if (!e.ok()) *error = Elevate::describe(e, i18n("Reading the snapshots"));
            return e.ok() ? e.output.toUtf8() : QByteArray();
        }
        const Run::Result r = Run::exec(u"snapper"_s, args, 120000);
        if (!r.ok()) *error = (r.err + r.out).trimmed();
        return r.ok() ? r.out.toUtf8() : QByteArray();
    };
    QString error;
    configs = QJsonDocument::fromJson(read({u"--jsonout"_s, u"list-configs"_s}, &error)).object().value(u"configs"_s).toArray();
    if (configs.isEmpty()) {
        if (error.isEmpty()) s.unavailable = true;    // snapper without configurations
        else {
            s.needsAuth = !elevated;
            s.message = elevated ? error : i18n("Snapper does not let this user read the snapshots.");
        }
        return s;
    }
    // all configurations in one go (one password prompt)
    lists = QJsonDocument::fromJson(read({u"--jsonout"_s, u"list"_s, u"--all-configs"_s}, &error)).object();
    if (lists.isEmpty()) {
        s.needsAuth = !elevated;
        s.message = elevated ? error : i18n("Snapper does not let this user read the snapshots.");
        return s;
    }
    QVariantList configInfo;
    for (const QJsonValue &cv : configs) {
        const QString name = cv.toObject().value(u"config"_s).toString();
        const QString subvolume = cv.toObject().value(u"subvolume"_s).toString();
        if (!validConfig(name)) continue;
        QVariantMap info{{u"config"_s, name}, {u"subvolume"_s, subvolume}};
        // the limits of the timeline
        QString limitError;
        const QJsonObject cfg = QJsonDocument::fromJson(read({u"--jsonout"_s, u"-c"_s, name, u"get-config"_s}, &limitError)).object();
        QVariantMap limits;
        for (const QString &k : {u"HOURLY"_s, u"DAILY"_s, u"WEEKLY"_s, u"MONTHLY"_s, u"YEARLY"_s}) {
            const QJsonValue v = cfg.value(u"TIMELINE_LIMIT_"_s + k);
            // "10" or "4-10" (a range): the upper end counts
            limits.insert(k.toLower(), v.isUndefined() ? QVariant() : QVariant(v.toString().section(u'-', -1).toInt()));
        }
        info[u"limits"_s] = limits;
        info[u"timeline"_s] = cfg.value(u"TIMELINE_CREATE"_s).toString() == u"yes"_s;
        qint64 total = 0;
        int count = 0, timeline = 0;
        bool sizeKnown = true;
        for (const QJsonValue &sv : lists.value(name).toArray()) {
            const QJsonObject o = sv.toObject();
            const int number = o.value(u"number"_s).toInt();
            // the current system and the one that boots stay
            if (number == 0 || o.value(u"default"_s).toBool() || o.value(u"active"_s).toBool()) continue;
            const QString cleanup = o.value(u"cleanup"_s).toString();
            const QString type = o.value(u"type"_s).toString();
            QString description = o.value(u"description"_s).toString();
            const QJsonValue used = o.value(u"used-space"_s);
            const qint64 size = used.isDouble() ? qint64(used.toDouble()) : -1;
            if (size < 0) sizeKnown = false;
            else total += size;
            const QDateTime date = QDateTime::fromString(o.value(u"date"_s).toString(), u"yyyy-MM-dd HH:mm:ss"_s);
            QString detail;
            if (cleanup == u"timeline"_s) {
                ++timeline;
                if (description.isEmpty() || description == u"timeline"_s) description = i18n("Timeline snapshot");
                detail = i18n("Made by the timeline (%1)", subvolume);
            } else if (cleanup == u"number"_s) {
                if (description.isEmpty()) description = type == u"pre"_s ? i18n("Before a change") : i18n("After a change");
                detail = i18n("Made around a software change (%1)", subvolume);
            } else {
                if (description.isEmpty()) description = i18n("Snapshot");
                detail = i18n("Made by hand (%1)", subvolume);
            }
            QVariantMap m = item(name + u':' + QString::number(number), description, detail, size, cleanup == u"timeline"_s);
            m[u"config"_s] = name;
            m[u"number"_s] = number;
            m[u"cleanup"_s] = cleanup;
            m[u"type"_s] = type;
            m[u"manual"_s] = cleanup.isEmpty();
            m[u"date"_s] = date.isValid() ? date.toMSecsSinceEpoch() : qint64(0);
            // kept unless chosen: made by hand on purpose
            if (cleanup.isEmpty()) m[u"reason"_s] = i18n("Made by hand: kept unless you choose it");
            s.items << m;
            ++count;
        }
        info[u"count"_s] = count;
        info[u"timelineCount"_s] = timeline;
        info[u"size"_s] = sizeKnown ? total : qint64(-1);
        configInfo << info;
    }
    s.info[u"configs"_s] = configInfo;
    s.info[u"elevated"_s] = elevated;
    return s;
}

Clean cleanSnapshots(const QVariantList &items)
{
    Clean r;
    QMap<QString, QStringList> numbers;
    QMap<QString, QStringList> keys;
    QMap<QString, qint64> sizes;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString config = m.value(u"config"_s).toString();
        const int number = m.value(u"number"_s).toInt();
        if (!validConfig(config) || number <= 0) continue;
        numbers[config] << QString::number(number);
        keys[config] << m.value(u"key"_s).toString();
        sizes[config] += qMax<qint64>(0, m.value(u"size"_s).toLongLong());
    }
    for (auto it = numbers.cbegin(); it != numbers.cend(); ++it) {
        // --sync: the space is free when it returns
        const Elevate::Result e = Elevate::run(u"snapper"_s, QStringList{u"-c"_s, it.key(), u"delete"_s, u"--sync"_s} + it.value());
        if (e.ok()) {
            r.count += it.value().size();
            r.freed += sizes.value(it.key());
            r.removedKeys << keys.value(it.key());
        } else {
            r.ok = false;
            r.message = Elevate::describe(e, i18n("Deleting snapshots of %1", it.key()));
            if (e.status == Elevate::Status::Cancelled) break;
        }
    }
    return r;
}
}

// ---- public -----------------------------------------------------------------------------

QStringList Cleaners::ids()
{
    return {u"trash"_s,     u"caches"_s,     u"thumbnails"_s, u"downloads"_s, u"snapshots"_s, u"flatpak"_s,   u"containers"_s, u"dockervm"_s,
            u"jetbrains"_s, u"journal"_s,    u"dnf"_s,        u"kernels"_s,   u"coredumps"_s,  u"duplicates"_s, u"largeold"_s};
}

QVariantMap Cleaners::describe(const QString &id)
{
    auto opt = [](const QString &key, const QString &label, int from, int to, int def, const QString &suffix) {
        return QVariantMap{{u"key"_s, key}, {u"label"_s, label}, {u"from"_s, from}, {u"to"_s, to}, {u"default"_s, def}, {u"suffix"_s, suffix}};
    };
    QVariantMap d{{u"id"_s, id}, {u"admin"_s, false}, {u"action"_s, u"delete"_s}, {u"options"_s, QVariantList()}};
    if (id == u"trash"_s) {
        d[u"title"_s] = i18n("Trash");
        d[u"icon"_s] = u"user-trash-full"_s;
        d[u"explanation"_s] = i18n("Files you deleted are kept in the Trash until it is emptied. Emptying removes them for good.");
        d[u"options"_s] = QVariantList{opt(u"olderThanDays"_s, i18n("Only what is in the Trash for longer than"), 0, 3650, 0, i18n(" days"))};
    } else if (id == u"caches"_s) {
        d[u"title"_s] = i18n("App caches");
        d[u"icon"_s] = u"folder-temp"_s;
        d[u"explanation"_s] = i18n("Apps keep downloaded and computed files here to be faster. They make them again when needed. Caches of running apps stay.");
    } else if (id == u"thumbnails"_s) {
        d[u"title"_s] = i18n("Thumbnails");
        d[u"icon"_s] = u"image-x-generic"_s;
        d[u"explanation"_s] = i18n("Small previews of pictures and videos. They are made again when a folder is opened.");
    } else if (id == u"downloads"_s) {
        d[u"title"_s] = i18n("Old downloads");
        d[u"icon"_s] = u"folder-download"_s;
        d[u"action"_s] = u"trash"_s;
        d[u"explanation"_s] = i18n("Files in the Downloads folder that have not changed for a long time. Nothing is chosen at first; what you choose goes to the Trash.");
        d[u"options"_s] = QVariantList{opt(u"olderThanDays"_s, i18n("Older than"), 1, 3650, 90, i18n(" days"))};
    } else if (id == u"snapshots"_s) {
        d[u"title"_s] = i18n("Btrfs snapshots");
        d[u"icon"_s] = u"document-save-all"_s;
        d[u"admin"_s] = true;
        d[u"action"_s] = u"admin"_s;
        d[u"explanation"_s] = i18n("Snapper keeps earlier states of the system and the home folder. Old ones can take a lot of space, because files that were changed or deleted since are still kept in them. Snapshots of the timeline are chosen; ones made by hand stay unless you choose them.");
    } else if (id == u"flatpak"_s) {
        d[u"title"_s] = i18n("Flatpak leftovers");
        d[u"icon"_s] = u"flatpak-discover"_s;
        d[u"action"_s] = u"own"_s;
        d[u"explanation"_s] = i18n("Runtimes no installed app needs any more, and the data that removed apps left in ~/.var/app. Graphics drivers and themes stay. The data of removed apps is not chosen at first: you may want it when you install the app again.");
    } else if (id == u"containers"_s) {
        d[u"title"_s] = i18n("Container images");
        d[u"icon"_s] = u"virtualbox"_s;
        d[u"action"_s] = u"own"_s;
        d[u"explanation"_s] = i18n("Images of podman and Docker that no container uses, and stopped containers. Images left over from builds are chosen; toolboxes always stay.");
    } else if (id == u"dockervm"_s) {
        d[u"title"_s] = i18n("Docker Desktop");
        d[u"icon"_s] = u"drive-harddisk"_s;
        d[u"action"_s] = u"info"_s;
        d[u"explanation"_s] = i18n("Docker Desktop keeps its images in one virtual disk. Removing images inside Docker Desktop makes room in it; the file itself only shrinks when its limit is lowered in Docker Desktop.");
    } else if (id == u"jetbrains"_s) {
        d[u"title"_s] = i18n("Old IDE versions");
        d[u"icon"_s] = u"code-context"_s;
        d[u"explanation"_s] = i18n("JetBrains IDEs keep a folder for every version, also after an update. The newest version of each IDE stays; its settings in ~/.config are not touched.");
    } else if (id == u"journal"_s) {
        d[u"title"_s] = i18n("System logs");
        d[u"icon"_s] = u"text-x-log"_s;
        d[u"admin"_s] = true;
        d[u"action"_s] = u"admin"_s;
        d[u"explanation"_s] = i18n("The journal keeps the messages of the system and its services. Older entries are only needed to look into past problems.");
        d[u"options"_s] = QVariantList{opt(u"keepWeeks"_s, i18n("Keep the logs of the last"), 1, 520, 4, i18n(" weeks"))};
    } else if (id == u"dnf"_s) {
        d[u"title"_s] = i18n("Package cache");
        d[u"icon"_s] = u"package-x-generic"_s;
        d[u"admin"_s] = true;
        d[u"action"_s] = u"admin"_s;
        d[u"explanation"_s] = i18n("Packages and package lists dnf downloaded for updates and installations.");
    } else if (id == u"kernels"_s) {
        d[u"title"_s] = i18n("Old kernels");
        d[u"icon"_s] = u"cpu"_s;
        d[u"admin"_s] = true;
        d[u"action"_s] = u"admin"_s;
        d[u"explanation"_s] = i18n("Earlier kernels stay installed so the computer can start one of them if a new kernel has a problem. The running kernel always stays.");
        d[u"options"_s] = QVariantList{opt(u"keep"_s, i18n("Keep the newest"), 1, 10, 2, QString())};
    } else if (id == u"coredumps"_s) {
        d[u"title"_s] = i18n("Crash reports");
        d[u"icon"_s] = u"tools-report-bug"_s;
        d[u"admin"_s] = true;
        d[u"action"_s] = u"admin"_s;
        d[u"explanation"_s] = i18n("Memory images of programs that crashed (core dumps). Only needed to look into those crashes.");
    } else if (id == u"duplicates"_s) {
        d[u"title"_s] = i18n("Duplicate files");
        d[u"icon"_s] = u"edit-copy"_s;
        d[u"action"_s] = u"trash"_s;
        d[u"explanation"_s] = i18n("Files with the same content in the chosen folders, compared by their content. The oldest copy of each stays; the others are chosen and go to the Trash.");
        d[u"options"_s] = QVariantList{opt(u"minKiB"_s, i18n("Files of at least"), 1, 1048576, 64, i18n(" KiB"))};
    } else if (id == u"largeold"_s) {
        d[u"title"_s] = i18n("Large old files");
        d[u"icon"_s] = u"document-open-recent"_s;
        d[u"action"_s] = u"trash"_s;
        d[u"explanation"_s] = i18n("Large files in your folders that were not opened or changed for a long time. Nothing is chosen at first; what you choose goes to the Trash.");
        d[u"options"_s] = QVariantList{opt(u"minMiB"_s, i18n("Larger than"), 1, 1048576, 500, i18n(" MiB")),
                                       opt(u"olderThanDays"_s, i18n("Not used for"), 1, 3650, 180, i18n(" days"))};
    }
    const QString action = d.value(u"action"_s).toString();
    d[u"actionText"_s] = action == u"trash"_s ? i18n("Move to Trash") : action == u"info"_s ? QString() : i18n("Delete");
    return d;
}

QVariantMap Cleaners::defaultOptions(const QString &id)
{
    QVariantMap out;
    for (const QVariant &v : describe(id).value(u"options"_s).toList()) out.insert(v.toMap().value(u"key"_s).toString(), v.toMap().value(u"default"_s));
    return out;
}

Cleaners::ScanResult Cleaners::scan(const QString &id, const QVariantMap &given)
{
    QVariantMap options = defaultOptions(id);
    for (auto it = given.cbegin(); it != given.cend(); ++it) options.insert(it.key(), it.value());
    if (id == u"trash"_s) return scanTrash(options);
    if (id == u"caches"_s) return scanCaches(options);
    if (id == u"thumbnails"_s) return scanThumbnails(options);
    if (id == u"downloads"_s) return scanDownloads(options);
    if (id == u"snapshots"_s) return scanSnapshots(options);
    if (id == u"flatpak"_s) return scanFlatpak(options);
    if (id == u"containers"_s) return scanContainers(options);
    if (id == u"dockervm"_s) return scanDockerVm(options);
    if (id == u"jetbrains"_s) return scanJetBrains(options);
    if (id == u"journal"_s) return scanJournal(options);
    if (id == u"dnf"_s) return scanDnf(options);
    if (id == u"kernels"_s) return scanKernels(options);
    if (id == u"coredumps"_s) return scanCoredumps(options);
    if (id == u"duplicates"_s) return scanDuplicates(options);
    if (id == u"largeold"_s) return scanLargeOld(options);
    ScanResult none;
    none.unavailable = true;
    return none;
}

Cleaners::CleanResult Cleaners::clean(const QString &id, const QVariantList &given, const QVariantMap &givenOptions)
{
    QVariantMap options = defaultOptions(id);
    for (auto it = givenOptions.cbegin(); it != givenOptions.cend(); ++it) options.insert(it.key(), it.value());
    // what must stay never goes, whatever was asked (made by hand counts
    // as kept only while it was not chosen)
    QVariantList items;
    for (const QVariant &v : given)
        if (!v.toMap().value(u"kept"_s).toBool()) items << v;
    if (id == u"trash"_s) return cleanTrash(items);
    if (id == u"caches"_s) return cleanCaches(items);
    if (id == u"thumbnails"_s) return cleanThumbnails(items);
    if (id == u"downloads"_s) return trashItems(items, {Paths::downloads()});
    if (id == u"snapshots"_s) return cleanSnapshots(items);
    if (id == u"flatpak"_s) return cleanFlatpak(items);
    if (id == u"containers"_s) return cleanContainers(items);
    if (id == u"jetbrains"_s) return cleanJetBrains(items);
    if (id == u"journal"_s) return cleanJournal(items, options);
    if (id == u"dnf"_s) return cleanDnf(items);
    if (id == u"kernels"_s) return cleanKernels(items);
    if (id == u"coredumps"_s) return cleanCoredumps(items);
    if (id == u"duplicates"_s) return cleanDuplicates(items, options);
    if (id == u"largeold"_s) return trashItems(items, {Paths::home()});
    return CleanResult{};
}

Cleaners::CleanResult Cleaners::setTimelineLimits(const QString &config, const QVariantMap &limits)
{
    CleanResult r;
    if (!validConfig(config)) {
        r.ok = false;
        return r;
    }
    QStringList args{u"-c"_s, config, u"set-config"_s};
    for (const QString &k : {u"hourly"_s, u"daily"_s, u"weekly"_s, u"monthly"_s, u"yearly"_s}) {
        if (!limits.contains(k)) continue;
        args << u"TIMELINE_LIMIT_%1=%2"_s.arg(k.toUpper()).arg(qBound(0, limits.value(k).toInt(), 1000));
    }
    if (args.size() == 3) return r;
    const Elevate::Result e = Elevate::run(u"snapper"_s, args, 120000);
    if (!e.ok()) {
        r.ok = false;
        r.message = Elevate::describe(e, i18n("Changing the timeline limits of %1", config));
    }
    return r;
}

QString Cleaners::usedBy(const QString &path)
{
    return ::usedBy(readProcs(), path);
}

int Cleaners::compareVersions(const QString &a, const QString &b)
{
    // RPM's way: runs of digits by their value, runs of letters by their
    // letters, digits newer than letters
    static const QRegularExpression seg(u"[0-9]+|[A-Za-z]+"_s);
    auto parts = [](const QString &s) {
        QStringList out;
        auto it = seg.globalMatch(s);
        while (it.hasNext()) out << it.next().captured(0);
        return out;
    };
    const QStringList pa = parts(a), pb = parts(b);
    for (int i = 0; i < qMin(pa.size(), pb.size()); ++i) {
        const bool da = pa[i][0].isDigit(), db = pb[i][0].isDigit();
        if (da != db) return da ? 1 : -1;
        if (da) {
            const QString x = QString(pa[i]).remove(QRegularExpression(u"^0+"_s)), y = QString(pb[i]).remove(QRegularExpression(u"^0+"_s));
            if (x.size() != y.size()) return x.size() < y.size() ? -1 : 1;
            if (x != y) return x < y ? -1 : 1;
        } else if (pa[i] != pb[i]) {
            return pa[i] < pb[i] ? -1 : 1;
        }
    }
    return pa.size() == pb.size() ? 0 : (pa.size() < pb.size() ? -1 : 1);
}

Cleaners::CleanResult Cleaners::removeOlderFiles(const QString &dir, int days, const QString &root)
{
    CleanResult r;
    const qint64 cutoff = nowSecs() - qint64(days) * 86400;
    QStringList old;
    walkFiles(dir, [&](const QString &path, const struct stat &st) {
        if (qint64(st.st_mtime) < cutoff) old << path;
        return true;
    });
    for (const QString &p : old) addRemoved(r, Fs::removeTree(p, root), p);
    return r;
}
