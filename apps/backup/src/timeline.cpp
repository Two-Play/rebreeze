// SPDX-License-Identifier: GPL-2.0-or-later
#include "timeline.h"
#include "backups.h"
#include "common.h"
#include "engine.h"

#include <KLocalizedString>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStringDecoder>
#include <QUrl>
#include <QUuid>

using namespace Qt::StringLiterals;
using namespace Backup;

namespace
{
const QStringList kImages{u"png"_s, u"jpg"_s, u"jpeg"_s, u"gif"_s, u"webp"_s, u"bmp"_s, u"svg"_s};

QVariantList sorted(QList<Entry> list)
{
    std::sort(list.begin(), list.end(), [](const Entry &a, const Entry &b) {
        if (a.dir != b.dir) return a.dir;
        return QString::localeAwareCompare(a.name, b.name) < 0;
    });
    QVariantList out;
    for (const Entry &e : list) out << e.toMap();
    return out;
}

QString parentOf(const QString &path)
{
    const QString p = QFileInfo(path).path();
    return p.isEmpty() ? u"/"_s : p;
}

// removes a stage folder this app made (only what is below it, never
// across a mount)
void removeStage(const QString &stage)
{
    if (!QFileInfo(stage).fileName().startsWith(u".rebreeze-restore-"_s)) return;
    QProcess::execute(u"chmod"_s, {u"-R"_s, u"u+w"_s, stage});
    QProcess::execute(u"rm"_s, {u"-rf"_s, u"--one-file-system"_s, u"--"_s, stage});
}
}

QString placeRestored(const QString &stagedItem, const QString &originalPath, const QString &destination, const QString &mode,
                      const QDateTime &backupTime, QString *error)
{
    const QFileInfo orig(originalPath);
    QString target = destination.isEmpty() ? originalPath : destination + u'/' + orig.fileName();
    if (QFileInfo(target).exists() || QFileInfo(target).isSymLink()) {
        if (mode == u"replace") {
            if (!QFile::moveToTrash(target)) {
                if (error) *error = i18n("Could not move %1 to the trash.", prettyPath(target));
                return {};
            }
        } else {
            // keep both: "report (restored 2026-12-07 09.00).txt"
            const QFileInfo t(target);
            const bool dir = QFileInfo(stagedItem).isDir();
            const QString base = dir ? t.fileName() : t.completeBaseName();
            const QString ext = dir || t.suffix().isEmpty() ? QString() : u"."_s + t.suffix();
            const QString when = backupTime.toString(u"yyyy-MM-dd HH.mm"_s);
            int n = 1;
            do {
                const QString name = n == 1 ? i18nc("a restored copy: name (restored date)", "%1 (restored %2)", base, when)
                                            : i18nc("a restored copy: name (restored date) number", "%1 (restored %2) %3", base, when, n);
                target = t.path() + u'/' + name + ext;
                ++n;
            } while (QFileInfo::exists(target));
        }
    }
    QDir().mkpath(QFileInfo(target).path());
    if (!QDir().rename(stagedItem, target)) {
        if (error) *error = i18n("Could not put %1 in its place.", prettyPath(target));
        return {};
    }
    return target;
}

Timeline::Timeline(Backups *backups, QObject *parent)
    : QObject(parent)
    , m_backups(backups)
{
    // another target or other backups: start over
    connect(m_backups, &Backups::snapshotsChanged, this, [this] {
        if (m_snapshot.isEmpty()) return;
        for (const QVariant &v : m_backups->snapshots())
            if (v.toMap().value(u"id"_s).toString() == m_snapshot) return;
        m_snapshot.clear();
        m_entries.clear();
        m_path.clear();
        Q_EMIT browsed();
    });
}

void Timeline::browse(const QString &snapshot, const QString &path)
{
    const Repo repo = m_backups->currentRepo();
    if (repo.location.isEmpty() || snapshot.isEmpty()) return;
    const int ticket = ++m_browseTicket;
    struct Listing {
        QVariantList entries;
        QString error;
    };
    async<Listing>(
        [repo, snapshot, path] {
            Result r;
            const QList<Entry> list = Engine::create(repo)->list(snapshot, path, &r);
            return Listing{sorted(list), r.ok ? QString() : r.error};
        },
        [this, ticket, snapshot, path](Listing l) {
            if (ticket != m_browseTicket) return;
            m_snapshot = snapshot;
            m_path = path;
            m_entries = l.entries;
            m_error = l.error;
            Q_EMIT browsed();
        });
}

void Timeline::up()
{
    if (m_path.isEmpty() || m_path == u"/") return;
    browse(m_snapshot, parentOf(m_path));
}

void Timeline::browseHome(const QString &snapshot)
{
    const Repo repo = m_backups->currentRepo();
    if (repo.location.isEmpty() || snapshot.isEmpty()) return;
    const int ticket = ++m_browseTicket;
    struct Listing {
        QString path;
        QVariantList entries;
        QString error;
    };
    async<Listing>(
        [repo, snapshot] {
            auto engine = Engine::create(repo);
            QString path = u"/"_s;
            Result r;
            QList<Entry> list = engine->list(snapshot, path, &r);
            // down through folders that hold only one folder (/home/test)
            for (int depth = 0; r.ok && depth < 8 && list.size() == 1 && list.first().dir; ++depth) {
                path = list.first().path;
                list = engine->list(snapshot, path, &r);
            }
            return Listing{path, sorted(list), r.ok ? QString() : r.error};
        },
        [this, ticket, snapshot](Listing l) {
            if (ticket != m_browseTicket) return;
            m_snapshot = snapshot;
            m_path = l.path;
            m_entries = l.entries;
            m_error = l.error;
            Q_EMIT browsed();
        });
}

void Timeline::search(const QString &text, bool allBackups)
{
    const Repo repo = m_backups->currentRepo();
    m_searchText = text.trimmed();
    if (repo.location.isEmpty() || m_searchText.isEmpty()) {
        m_results.clear();
        Q_EMIT searched();
        return;
    }
    const QString snapshot = allBackups ? QString() : m_snapshot;
    const QString t = m_searchText;
    async<QVariantList>(
        [repo, snapshot, t] {
            Result r;
            QList<Entry> found = Engine::create(repo)->find(snapshot, t, &r);
            if (found.size() > 500) found.resize(500);
            return sorted(found);
        },
        [this, t](QVariantList list) {
            if (t != m_searchText) return;
            m_results = list;
            Q_EMIT searched();
        });
}

void Timeline::clearSearch()
{
    m_searchText.clear();
    m_results.clear();
    Q_EMIT searched();
}

void Timeline::preview(const QString &snapshot, const QString &path, bool dir)
{
    const int ticket = ++m_previewTicket;
    m_previewPath = path;
    m_previewText.clear();
    m_previewImage.clear();
    if (dir) {
        m_previewKind = u"folder"_s;
        Q_EMIT previewed();
        return;
    }
    const Repo repo = m_backups->currentRepo();
    if (repo.location.isEmpty()) return;
    const QString ext = QFileInfo(path).suffix().toLower();
    const bool image = kImages.contains(ext);
    struct Shown {
        QString kind, text, image;
    };
    const QString file = cacheDir() + u"/preview-%1.%2"_s.arg(ticket).arg(ext);
    async<Shown>(
        [repo, snapshot, path, image, file] {
            Result r;
            const QByteArray data = Engine::create(repo)->read(snapshot, path, image ? 32 * 1024 * 1024 : 64 * 1024, &r);
            if (!r.ok) return Shown{u"none"_s, {}, {}};
            if (image) {
                QFile f(file);
                if (f.open(QIODevice::WriteOnly)) f.write(data);
                return Shown{u"image"_s, {}, QUrl::fromLocalFile(file).toString()};
            }
            if (data.left(8192).contains('\0')) return Shown{u"none"_s, {}, {}};
            QStringDecoder utf8(QStringDecoder::Utf8);
            QString text = utf8(data);
            if (utf8.hasError()) return Shown{u"none"_s, {}, {}};
            return Shown{u"text"_s, text, {}};
        },
        [this, ticket](Shown s) {
            if (ticket != m_previewTicket) return;
            // earlier preview pictures are no longer needed
            const QString old = QUrl(m_previewImage).toLocalFile();
            if (!old.isEmpty()) QFile::remove(old);
            m_previewKind = s.kind;
            m_previewText = s.text;
            m_previewImage = s.image;
            Q_EMIT previewed();
        });
}

void Timeline::findVersions(const QString &path)
{
    const Repo repo = m_backups->currentRepo();
    m_versionsPath = path;
    m_versions.clear();
    Q_EMIT versionsChanged();
    if (repo.location.isEmpty()) return;
    QHash<QString, QDateTime> times;
    for (const QVariant &v : m_backups->snapshots()) {
        const QVariantMap m = v.toMap();
        times.insert(m.value(u"id"_s).toString(), m.value(u"time"_s).toDateTime());
    }
    async<QVariantList>(
        [repo, path, times] {
            Result r;
            const QList<Entry> found = Engine::create(repo)->find(QString(), QFileInfo(path).fileName(), &r);
            QList<Entry> hits;
            for (const Entry &e : found)
                if (e.path == path && !e.dir) hits << e;
            // newest backup first; one entry per distinct version (size and
            // time of change), the newest backup that holds it
            std::sort(hits.begin(), hits.end(), [&](const Entry &a, const Entry &b) { return times.value(a.snapshot) > times.value(b.snapshot); });
            QVariantList out;
            QSet<QString> seen;
            for (const Entry &e : hits) {
                const QString key = QString::number(e.size) + u'@' + QString::number(e.mtime.toSecsSinceEpoch());
                if (seen.contains(key)) continue;
                seen.insert(key);
                QVariantMap m = e.toMap();
                m.insert(u"time"_s, times.value(e.snapshot));
                out << m;
            }
            return out;
        },
        [this, path](QVariantList list) {
            if (path != m_versionsPath) return;
            m_versions = list;
            Q_EMIT versionsChanged();
        });
}

bool Timeline::existsNow(const QString &path) const
{
    return QFileInfo::exists(path);
}

void Timeline::restore(const QString &snapshot, const QString &original, const QString &destination, const QString &mode)
{
    // an absolute path without "..": the stage + path below stays in the stage
    if (!QDir::isAbsolutePath(original) || original.split(u'/').contains(u".."_s)) {
        Q_EMIT restored(false, {}, i18n("Could not restore: %1", original));
        return;
    }
    const QString path = QDir::cleanPath(original);
    const Repo repo = m_backups->currentRepo();
    if (repo.location.isEmpty()) {
        Q_EMIT restored(false, {}, i18n("The backup target cannot be reached."));
        return;
    }
    QDateTime time;
    for (const QVariant &v : m_backups->snapshots())
        if (v.toMap().value(u"id"_s).toString() == snapshot) time = v.toMap().value(u"time"_s).toDateTime();
    struct Done {
        bool ok;
        QString where, message;
    };
    async<Done>(
        [repo, snapshot, path, destination, mode, time] {
            const QString parent = destination.isEmpty() ? parentOf(path) : destination;
            if (!QDir().mkpath(parent)) return Done{false, {}, i18n("Could not create %1.", prettyPath(parent))};
            // next to its place: the move into place is a rename
            const QString stage = parent + u"/.rebreeze-restore-"_s + QUuid::createUuid().toString(QUuid::Id128).left(12);
            if (!QDir().mkpath(stage)) return Done{false, {}, i18n("Cannot write to %1.", prettyPath(parent))};
            const Result r = Engine::create(repo)->restore(snapshot, path, stage);
            if (!r.ok) {
                removeStage(stage);
                return Done{false, {}, r.error};
            }
            QString error;
            const QString where = placeRestored(stage + path, path, destination, mode, time, &error);
            removeStage(stage);
            if (where.isEmpty()) return Done{false, {}, error};
            return Done{true, where, {}};
        },
        [this](Done d) { Q_EMIT restored(d.ok, d.where, d.message); });
}
