/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "scan.h"
#include "sys.h"
#include "testhooks.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QVariantMap>

#include <algorithm>
#include <fts.h>
#include <sys/stat.h>
#include <sys/statvfs.h>

using namespace Qt::StringLiterals;

QVariantMap Volume::toMap() const
{
    return {{u"device"_s, device},
            {u"label"_s, label},
            {u"type"_s, type},
            {u"mountPoints"_s, mountPoints},
            {u"total"_s, total},
            {u"free"_s, free},
            {u"used"_s, used()},
            {u"system"_s, system},
            {u"home"_s, home},
            {u"freeRatio"_s, freeRatio()}};
}

// ---- volumes ----------------------------------------------------------------------------

namespace
{
const QSet<QString> diskTypes = {u"ext2"_s, u"ext3"_s, u"ext4"_s, u"btrfs"_s, u"xfs"_s, u"vfat"_s, u"exfat"_s, u"ntfs"_s, u"ntfs3"_s,
                                 u"fuseblk"_s, u"f2fs"_s, u"bcachefs"_s, u"zfs"_s, u"jfs"_s, u"reiserfs"_s};

QString unescape(const QByteArray &s)
{
    QByteArray out;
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

// the mount (of these) that holds path: the longest mount point before it
int holder(const QList<QPair<QString, int>> &mounts, const QString &path)
{
    int best = -1, bestLen = -1;
    for (const auto &[point, index] : mounts) {
        const bool inside = point == u"/"_s || path == point || path.startsWith(point + u'/');
        if (inside && point.size() > bestLen) {
            best = index;
            bestLen = point.size();
        }
    }
    return best;
}

QHash<QString, QString> labels()
{
    QHash<QString, QString> out;
    QDir dir(u"/dev/disk/by-label"_s);
    for (const QFileInfo &fi : dir.entryInfoList(QDir::System | QDir::Files | QDir::NoDotAndDotDot)) {
        // names are escaped like "My\x20Disk"
        QString name = fi.fileName();
        name.replace(u"\\x20"_s, u" "_s);
        out.insert(fi.canonicalFilePath(), name);
    }
    return out;
}
}

QList<Volume> Volumes::list()
{
    QList<Volume> out;
    QList<QPair<QString, int>> points;
    QString home = QDir::cleanPath(Paths::home());

    const QString fake = Paths::testMode() ? TEST_ENV("REBREEZE_STORAGE_MOUNTS") : QString();
    if (!fake.isEmpty()) {
        QFile f(fake);
        if (!f.open(QIODevice::ReadOnly)) return out;
        const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
        home = root.value(u"home"_s).toString(home);
        for (const QJsonValue &v : root.value(u"mounts"_s).toArray()) {
            const QJsonObject m = v.toObject();
            const QString device = m.value(u"device"_s).toString();
            auto it = std::find_if(out.begin(), out.end(), [&](const Volume &x) { return x.device == device; });
            if (it == out.end()) {
                Volume vol;
                vol.device = device;
                vol.label = m.value(u"label"_s).toString();
                vol.type = m.value(u"type"_s).toString();
                vol.total = qint64(m.value(u"total"_s).toDouble());
                vol.free = qint64(m.value(u"free"_s).toDouble());
                out << vol;
                it = out.end() - 1;
            }
            it->mountPoints << m.value(u"mount"_s).toString();
            points << qMakePair(m.value(u"mount"_s).toString(), int(it - out.begin()));
        }
    } else {
        QFile f(u"/proc/self/mounts"_s);
        if (!f.open(QIODevice::ReadOnly)) return out;
        const QHash<QString, QString> names = labels();
        for (const QByteArray &line : f.readAll().split('\n')) {
            const QList<QByteArray> parts = line.split(' ');
            if (parts.size() < 3) continue;
            const QString type = QString::fromLatin1(parts[2]);
            if (!diskTypes.contains(type)) continue;
            const QString device = unescape(parts[0]);
            const QString point = unescape(parts[1]);
            // the storage of containers and Flatpak's sandboxes are views of
            // a disk shown elsewhere
            if (point.startsWith(u"/run/"_s) || point.startsWith(u"/proc/"_s) || point.startsWith(u"/sys/"_s)) continue;
            auto it = std::find_if(out.begin(), out.end(), [&](const Volume &x) { return x.device == device; });
            if (it == out.end()) {
                struct statvfs vfs;
                if (statvfs(QFile::encodeName(point).constData(), &vfs) != 0) continue;
                Volume vol;
                vol.device = device;
                vol.type = type;
                vol.label = names.value(QFileInfo(device).canonicalFilePath());
                vol.total = qint64(vfs.f_blocks) * qint64(vfs.f_frsize);
                vol.free = qint64(vfs.f_bavail) * qint64(vfs.f_frsize);
                if (vol.total <= 0) continue;
                out << vol;
                it = out.end() - 1;
            }
            if (!it->mountPoints.contains(point)) it->mountPoints << point;
            points << qMakePair(point, int(it - out.begin()));
        }
    }
    const int sys = holder(points, u"/"_s);
    const int hom = holder(points, home);
    for (int i = 0; i < out.size(); ++i) {
        out[i].system = i == sys && std::any_of(points.cbegin(), points.cend(), [](const auto &p) { return p.first == u"/"_s; });
        out[i].home = i == hom;
        std::sort(out[i].mountPoints.begin(), out[i].mountPoints.end(), [](const QString &a, const QString &b) { return a.size() < b.size(); });
    }
    // the system first, then the home folder's, then by mount point
    std::stable_sort(out.begin(), out.end(), [](const Volume &a, const Volume &b) {
        if (a.system != b.system) return a.system;
        if (a.home != b.home) return a.home;
        return a.mountPoints.value(0) < b.mountPoints.value(0);
    });
    return out;
}

QList<Volume> Volumes::systemVolumes(const QList<Volume> &all)
{
    QList<Volume> out;
    for (const Volume &v : all)
        if (v.system || v.home) out << v;
    return out;
}

// ---- the home folder --------------------------------------------------------------------

namespace
{
struct Dir {
    qint64 size = 0;
    qint64 biggestChild = 0;
    int category = 0;
    QString path;
};
}

HomeScan Scanner::scanHome(int topCount, std::atomic<qint64> *progress, std::atomic<bool> *cancel)
{
    HomeScan out;
    const QString home = QDir::cleanPath(Paths::home());
    // category ids by index; 0: other
    const QStringList ids = {u"other"_s, u"documents"_s, u"pictures"_s, u"videos"_s, u"music"_s, u"downloads"_s, u"caches"_s, u"trash"_s, u"flatpak"_s};
    QList<QPair<QString, int>> prefixes = {
        {Paths::documents(), 1}, {Paths::pictures(), 2}, {Paths::videos(), 3}, {Paths::music(), 4}, {Paths::downloads(), 5},
        {Paths::cache(), 6}, {Paths::trash(), 7}, {Paths::data() + u"/flatpak"_s, 8}, {home + u"/.var/app"_s, 8},
    };
    // longest first: nested folders win
    prefixes.erase(std::remove_if(prefixes.begin(), prefixes.end(), [&](const auto &p) { return p.first.isEmpty() || QDir::cleanPath(p.first) == home; }),
                   prefixes.end());
    for (auto &p : prefixes) p.first = QDir::cleanPath(p.first);
    std::sort(prefixes.begin(), prefixes.end(), [](const auto &a, const auto &b) { return a.first.size() > b.first.size(); });

    QSet<QString> mounts;
    for (const QString &m : Fs::mountPoints()) mounts.insert(m);
    QSet<QPair<quint64, quint64>> seen;
    QVector<qint64> perCategory(ids.size(), 0);
    QList<Dir> stack;
    struct Folder {
        QString path;
        qint64 size;
        qint64 biggestChild;
        int depth;
    };
    QList<Folder> folders;
    struct File {
        QString path;
        qint64 size;
        qint64 mtime;
    };
    QList<File> files;    // kept sorted, largest first, at most topCount

    const QByteArray start = QFile::encodeName(home);
    char *argv[] = {const_cast<char *>(start.constData()), nullptr};
    FTS *fts = fts_open(argv, FTS_PHYSICAL | FTS_NOCHDIR, nullptr);
    if (!fts) return out;
    while (FTSENT *e = fts_read(fts)) {
        if (cancel && cancel->load()) {
            out.cancelled = true;
            break;
        }
        switch (e->fts_info) {
        case FTS_D: {
            const QString path = QFile::decodeName(e->fts_path);
            if (e->fts_level > 0 && mounts.contains(path)) {
                fts_set(fts, e, FTS_SKIP);
                break;
            }
            Dir d;
            d.path = path;
            d.category = stack.isEmpty() ? 0 : stack.last().category;
            for (const auto &[prefix, cat] : prefixes) {
                if (path == prefix || path.startsWith(prefix + u'/')) {
                    d.category = cat;
                    break;
                }
            }
            d.size = qint64(e->fts_statp->st_blocks) * 512;
            perCategory[d.category] += d.size;
            stack << d;
            break;
        }
        case FTS_DP:
        case FTS_DNR: {
            if (stack.isEmpty()) break;
            const Dir d = stack.takeLast();
            const int depth = int(e->fts_level);
            if (depth >= 1 && depth <= 6) folders << Folder{d.path, d.size, d.biggestChild, depth};
            if (!stack.isEmpty()) {
                stack.last().size += d.size;
                stack.last().biggestChild = qMax(stack.last().biggestChild, d.size);
            } else {
                out.total = d.size;
            }
            break;
        }
        case FTS_F:
        case FTS_SL:
        case FTS_SLNONE:
        case FTS_DEFAULT: {
            const struct stat *st = e->fts_statp;
            if (st->st_nlink > 1) {
                const auto key = qMakePair(quint64(st->st_dev), quint64(st->st_ino));
                if (seen.contains(key)) break;
                seen.insert(key);
            }
            const qint64 size = qint64(st->st_blocks) * 512;
            const int cat = stack.isEmpty() ? 0 : stack.last().category;
            perCategory[cat] += size;
            if (!stack.isEmpty()) stack.last().size += size;
            ++out.files;
            if (progress && (out.files & 255) == 0) progress->store(out.files);
            if (e->fts_info == FTS_F && (files.size() < topCount || size > files.last().size)) {
                File f{QFile::decodeName(e->fts_path), size, qint64(st->st_mtime)};
                auto at = std::upper_bound(files.begin(), files.end(), f, [](const File &a, const File &b) { return a.size > b.size; });
                files.insert(at, f);
                if (files.size() > topCount) files.removeLast();
            }
            break;
        }
        default:
            break;
        }
    }
    fts_close(fts);
    if (progress) progress->store(out.files);

    for (int i = 0; i < ids.size(); ++i) out.bytes.insert(ids[i], perCategory[i]);
    for (const File &f : files)
        out.largeFiles << QVariantMap{{u"path"_s, f.path}, {u"name"_s, QFileInfo(f.path).fileName()}, {u"size"_s, f.size}, {u"modified"_s, f.mtime * 1000}};

    // the folders where the space really is: not one whose content is
    // mostly in a single subfolder (that one is shown instead), and not
    // one inside a folder already shown
    std::sort(folders.begin(), folders.end(), [](const Folder &a, const Folder &b) { return a.size > b.size; });
    QStringList picked;
    for (const Folder &f : folders) {
        if (picked.size() >= topCount) break;
        if (f.size <= 0) break;
        if (f.biggestChild > f.size * 7 / 10) continue;
        if (std::any_of(picked.cbegin(), picked.cend(), [&](const QString &p) { return f.path.startsWith(p + u'/') || p.startsWith(f.path + u'/'); }))
            continue;
        picked << f.path;
        out.largeFolders << QVariantMap{{u"path"_s, f.path}, {u"name"_s, QFileInfo(f.path).fileName()}, {u"size"_s, f.size}};
    }
    return out;
}

qint64 Scanner::rpmBytes()
{
    const Run::Result r = Run::exec(u"rpm"_s, {u"-qa"_s, u"--qf"_s, u"%{SIZE}\\n"_s}, 120000);
    if (!r.ok()) return -1;
    qint64 sum = 0;
    for (const QString &line : r.out.split(u'\n', Qt::SkipEmptyParts)) sum += line.trimmed().toLongLong();
    return sum;
}

qint64 Scanner::flatpakSystemBytes()
{
    const QString dir = Paths::sys(u"/var/lib/flatpak"_s);
    if (!QFileInfo::exists(dir)) return 0;
    return Fs::usage(dir).bytes;
}

QVariantList Scanner::breakdown(const QList<Volume> &systemVolumes, const HomeScan &home, qint64 rpm, qint64 flatpakSystem, qint64 snapshots)
{
    qint64 used = 0;
    for (const Volume &v : systemVolumes) used += v.used();
    const qint64 flatpak = qMax<qint64>(0, flatpakSystem) + home.bytes.value(u"flatpak"_s);
    const QStringList homeIds = {u"documents"_s, u"pictures"_s, u"videos"_s, u"music"_s, u"downloads"_s, u"caches"_s, u"trash"_s};
    qint64 known = qMax<qint64>(0, rpm) + flatpak + qMax<qint64>(0, snapshots);
    QVariantList out;
    out << QVariantMap{{u"id"_s, u"rpm"_s}, {u"bytes"_s, qMax<qint64>(0, rpm)}, {u"known"_s, rpm >= 0}};
    out << QVariantMap{{u"id"_s, u"flatpak"_s}, {u"bytes"_s, flatpak}, {u"known"_s, true}};
    out << QVariantMap{{u"id"_s, u"system"_s}, {u"bytes"_s, 0}, {u"known"_s, true}};    // filled in below
    out << QVariantMap{{u"id"_s, u"snapshots"_s}, {u"bytes"_s, qMax<qint64>(0, snapshots)}, {u"known"_s, snapshots >= 0}};
    for (const QString &id : homeIds) {
        const qint64 b = home.bytes.value(id);
        known += b;
        out << QVariantMap{{u"id"_s, id}, {u"bytes"_s, b}, {u"known"_s, true}};
    }
    const qint64 other = home.bytes.value(u"other"_s);
    known += other;
    out << QVariantMap{{u"id"_s, u"other"_s}, {u"bytes"_s, other}, {u"known"_s, true}};
    QVariantMap sys = out[2].toMap();
    sys[u"bytes"_s] = qMax<qint64>(0, used - known);
    out[2] = sys;
    return out;
}
