/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "properties.h"
#include "files.h"

#include <KApplicationTrader>
#include <KFormat>
#include <KIO/CopyJob>
#include <KIO/ChmodJob>
#include <KIO/DirectorySizeJob>
#include <KIO/FileUndoManager>
#include <KIO/JobUiDelegateFactory>
#include <KIO/PreviewJob>
#include <KIO/StatJob>
#include <KLocalizedString>
#include <KService>

#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QStorageInfo>

#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
QString shortPath(QString path)
{
    const QString home = QDir::homePath();
    if (path == home || path.startsWith(home + u'/')) path.replace(0, home.size(), u"~"_s);
    return path;
}

QString bytes(KIO::filesize_t n)
{
    // "1.2 MB (1,234,567 bytes)"
    return i18nc("size (exact bytes)", "%1 (%2 bytes)", KFormat().formatByteSize(n, 1, KFormat::JEDECBinaryDialect),
                 QLocale().toString(qulonglong(n)));
}
}

FileProperties::FileProperties(QObject *parent)
    : QObject(parent)
{
    m_poll.setInterval(250);
    connect(&m_poll, &QTimer::timeout, this, [this] {
        if (!m_sizeJob) return;
        m_size = m_sizeJob->totalSize();
        m_files = m_sizeJob->totalFiles();
        m_dirs = m_sizeJob->totalSubdirs();
        Q_EMIT sizeChanged();
    });
}

FileProperties::~FileProperties()
{
    if (m_sizeJob) m_sizeJob->kill();
}

void FileProperties::setUrls(const QList<QUrl> &urls)
{
    if (urls == m_urls) return;
    m_urls = urls;
    Q_EMIT urlsChanged();
    load();
}

void FileProperties::load()
{
    m_items.clear();
    m_ready = false;
    m_pending = m_urls.size();
    // answers of an earlier list of URLs are dropped
    const int generation = ++m_generation;
    Q_EMIT changed();
    for (const QUrl &url : std::as_const(m_urls)) {
        KIO::StatJob *job = KIO::stat(url, KIO::StatJob::SourceSide, KIO::StatDefaultDetails | KIO::StatMimeType, KIO::HideProgressInfo);
        connect(job, &KJob::result, this, [this, job, url, generation] {
            if (generation != m_generation) return;
            if (!job->error()) m_items.append(KFileItem(job->statResult(), url));
            if (--m_pending == 0) loaded();
        });
    }
}

void FileProperties::loaded()
{
    m_ready = true;
    m_apps.clear();
    m_defaultApp.clear();
    if (!m_items.isEmpty() && !allDirs()) {
        const QString mime = mimeType();
        if (const KService::Ptr def = KApplicationTrader::preferredService(mime)) m_defaultApp = def->storageId();
        for (const KService::Ptr &s : KApplicationTrader::queryByMimeType(mime)) {
            if (s->noDisplay()) continue;
            m_apps.append(QVariantMap{{u"id"_s, s->storageId()}, {u"name"_s, s->name()}, {u"iconName"_s, s->icon()}});
        }
    }
    Q_EMIT changed();
    countSize();
}

void FileProperties::countSize()
{
    if (m_sizeJob) m_sizeJob->kill();
    m_size = m_onDisk = m_files = m_dirs = 0;
    m_hasOnDisk = false;
    if (m_items.isEmpty()) return;
    if (m_items.size() == 1 && !m_items.first().isDir()) {
        // a single file: nothing to count
        m_size = m_items.first().size();
        Q_EMIT sizeChanged();
    }
    m_sizeJob = KIO::directorySize(m_items);
    connect(m_sizeJob, &KJob::result, this, [this](KJob *j) {
        auto *job = static_cast<KIO::DirectorySizeJob *>(j);
        m_size = job->totalSize();
        m_files = job->totalFiles();
        m_dirs = job->totalSubdirs();
        if (const auto disk = job->totalSizeOnDisk()) {
            m_onDisk = *disk;
            m_hasOnDisk = true;
        }
        m_poll.stop();
        m_sizeJob = nullptr;
        Q_EMIT sizeChanged();
    });
    m_poll.start();
    Q_EMIT sizeChanged();
}

// ---- what is shown ------------------------------------------------------------

QString FileProperties::name() const
{
    if (m_items.size() == 1) return m_items.first().name();
    return i18np("%1 item", "%1 items", m_items.size());
}

QString FileProperties::iconName() const
{
    if (m_items.size() == 1) return m_items.first().iconName();
    return allDirs() ? u"folder"_s : u"document-multiple"_s;
}

QUrl FileProperties::url() const
{
    return m_items.size() == 1 ? m_items.first().url() : QUrl();
}

QDateTime FileProperties::modifiedTime() const
{
    return m_items.size() == 1 ? m_items.first().time(KFileItem::ModificationTime) : QDateTime();
}

bool FileProperties::canPreview() const
{
    if (m_items.size() != 1 || m_items.first().isDir()) return false;
    static const QStringList supported = KIO::PreviewJob::supportedMimeTypes();
    const QString mime = m_items.first().mimetype();
    for (const QString &s : supported) {
        if (s == mime || (s.endsWith(u"/*"_s) && mime.startsWith(QStringView(s).chopped(1)))) return true;
    }
    return false;
}

QString FileProperties::mimeType() const
{
    return m_items.isEmpty() ? QString() : m_items.first().mimetype();
}

QString FileProperties::typeText() const
{
    if (m_items.isEmpty()) return {};
    const QString first = m_items.first().mimeComment();
    for (const KFileItem &i : m_items) {
        if (i.mimeComment() != first) return i18n("Various types");
    }
    return first;
}

QUrl FileProperties::locationUrl() const
{
    if (m_items.isEmpty()) return {};
    const QUrl first = m_items.first().url().adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    for (const KFileItem &i : m_items) {
        if (i.url().adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) != first) return {};
    }
    return first;
}

QString FileProperties::location() const
{
    const QUrl u = locationUrl();
    if (u.isEmpty()) return m_items.size() > 1 ? i18n("Various folders") : QString();
    return u.isLocalFile() ? shortPath(u.toLocalFile()) : u.toDisplayString();
}

QString FileProperties::linkTarget() const
{
    return m_items.size() == 1 && m_items.first().isLink() ? m_items.first().linkDest() : QString();
}

QString FileProperties::dateOf(KFileItem::FileTimes which) const
{
    if (m_items.size() != 1) return {};
    const QDateTime dt = m_items.first().time(which);
    if (!dt.isValid()) return {};
    // "Saturday, 5 December 2026, 21:54" (without the time zone)
    const QLocale l;
    return i18nc("date, time", "%1, %2", l.toString(dt.date(), QLocale::LongFormat), l.toString(dt.time(), QLocale::ShortFormat));
}

QString FileProperties::created() const
{
    return dateOf(KFileItem::CreationTime);
}

QString FileProperties::modified() const
{
    return dateOf(KFileItem::ModificationTime);
}

QString FileProperties::accessed() const
{
    return dateOf(KFileItem::AccessTime);
}

QString FileProperties::owner() const
{
    return m_items.isEmpty() ? QString() : m_items.first().user();
}

QString FileProperties::group() const
{
    return m_items.isEmpty() ? QString() : m_items.first().group();
}

bool FileProperties::isDir() const
{
    return m_items.size() == 1 && m_items.first().isDir();
}

bool FileProperties::allDirs() const
{
    if (m_items.isEmpty()) return false;
    for (const KFileItem &i : m_items) {
        if (!i.isDir()) return false;
    }
    return true;
}

bool FileProperties::canRename() const
{
    if (m_items.size() != 1) return false;
    const QUrl u = m_items.first().url();
    if (u.scheme() == u"trash"_s) return false;
    if (u.isLocalFile()) return QFileInfo(QFileInfo(u.toLocalFile()).absolutePath()).isWritable();
    return true;
}

bool FileProperties::canChmod() const
{
    if (m_items.isEmpty()) return false;
    for (const KFileItem &i : m_items) {
        if (!i.isLocalFile() || i.isLink()) return false;
        if (QFileInfo(i.localPath()).ownerId() != ::getuid()) return false;
    }
    return true;
}

int FileProperties::access(int shift) const
{
    int level = -2;
    for (const KFileItem &i : m_items) {
        const int bits = (i.permissions() >> shift) & 07;
        const int l = (bits & 04) ? ((bits & 02) ? 2 : 1) : 0;
        if (level == -2) level = l;
        else if (level != l) return -1;
    }
    return level == -2 ? 0 : level;
}

bool FileProperties::executable() const
{
    for (const KFileItem &i : m_items) {
        if (!i.isDir() && !(i.permissions() & S_IXUSR)) return false;
    }
    return !allDirs() && !m_items.isEmpty();
}

QString FileProperties::permissionsText() const
{
    return m_items.size() == 1 ? m_items.first().permissionsString() : QString();
}

QString FileProperties::sizeText() const
{
    if (m_items.isEmpty()) return {};
    return bytes(m_size);
}

QString FileProperties::onDiskText() const
{
    return m_hasOnDisk ? bytes(m_onDisk) : QString();
}

QString FileProperties::containsText() const
{
    if (m_items.size() == 1 && !m_items.first().isDir()) return {};
    // the selected folders themselves are not counted as contents
    KIO::filesize_t dirs = m_dirs;
    for (const KFileItem &i : m_items) {
        if (i.isDir() && dirs > 0) --dirs;
    }
    return i18nc("files, folders", "%1, %2", i18np("%1 file", "%1 files", m_files), i18np("%1 folder", "%1 folders", dirs));
}

QString FileProperties::driveText() const
{
    if (m_items.isEmpty() || !m_items.first().isLocalFile()) return {};
    const QStorageInfo info(m_items.first().localPath());
    if (!info.isValid() || info.bytesTotal() <= 0) return {};
    KFormat f;
    QString name = info.displayName();
    if (name == u"/"_s) name = i18n("System drive");
    return i18nc("free space on drive", "%1 free of %2 on %3", f.formatByteSize(info.bytesAvailable(), 1, KFormat::JEDECBinaryDialect),
                 f.formatByteSize(info.bytesTotal(), 1, KFormat::JEDECBinaryDialect), name);
}

double FileProperties::driveUsed() const
{
    if (m_items.isEmpty() || !m_items.first().isLocalFile()) return -1;
    const QStorageInfo info(m_items.first().localPath());
    if (!info.isValid() || info.bytesTotal() <= 0) return -1;
    return 1.0 - double(info.bytesAvailable()) / double(info.bytesTotal());
}

// ---- changes --------------------------------------------------------------------

QString FileProperties::apply(const QString &newName, int owner, int group, int others, bool exec, const QString &appId)
{
    if (m_items.isEmpty()) return {};
    bool reload = false;

    // permissions first (the rename changes the URL)
    if (canChmod() && (owner >= 0 || group >= 0 || others >= 0 || exec != executable())) {
        KFileItemList files, dirs;
        for (const KFileItem &i : std::as_const(m_items)) (i.isDir() ? dirs : files).append(i);
        // a chmod that fails says so (the job's own error box)
        auto chmodJob = [](const KFileItemList &items, int perms, int mask) {
            KIO::ChmodJob *job = KIO::chmod(items, perms, mask, QString(), QString(), false, KIO::HideProgressInfo);
            job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        };
        // x is only touched when the switch was really used, and worked out per file
        const bool execChanged = exec != executable();
        auto bitsFor = [&](bool forDirs, int &perms, int &mask, int current) {
            perms = mask = 0;
            const int levels[3] = {owner, group, others};
            const int shifts[3] = {6, 3, 0};
            for (int k = 0; k < 3; ++k) {
                if (levels[k] < 0) continue;
                mask |= 06 << shifts[k];
                if (levels[k] >= 1) perms |= 04 << shifts[k];
                if (levels[k] >= 2) perms |= 02 << shifts[k];
                // folders need x to be opened: it follows "read"
                if (forDirs) {
                    mask |= 01 << shifts[k];
                    if (levels[k] >= 1) perms |= 01 << shifts[k];
                }
            }
            if (!forDirs && execChanged) {
                // "may run as a program": x for everyone who may read
                mask |= 0111;
                for (int k = 0; k < 3; ++k) {
                    const bool canRead = levels[k] >= 0 ? levels[k] >= 1 : bool((current >> shifts[k]) & 04);
                    if (exec && canRead) perms |= 01 << shifts[k];
                }
            }
        };
        int perms, mask;
        for (const KFileItem &f : std::as_const(files)) {
            bitsFor(false, perms, mask, f.permissions());
            if (mask) chmodJob(KFileItemList{f}, perms, mask);
        }
        if (!dirs.isEmpty()) {
            bitsFor(true, perms, mask, 0);
            if (mask) chmodJob(dirs, perms, mask);
        }
        reload = true;
    }

    // the app that opens this type
    if (!appId.isEmpty() && appId != m_defaultApp && !allDirs()) {
        if (const KService::Ptr s = KService::serviceByStorageId(appId)) {
            KApplicationTrader::setPreferredService(mimeType(), s);
            m_defaultApp = appId;
            Q_EMIT changed();
        }
    }

    // the name
    const QString name = newName.trimmed();
    if (m_items.size() == 1 && !name.isEmpty() && name != m_items.first().name()) {
        if (name.contains(u'/')) return i18n("The name cannot contain “/”.");
        if (name == u"."_s || name == u".."_s) return i18n("“%1” cannot be used as a name.", name);
        const QUrl from = m_items.first().url();
        QUrl to = from.adjusted(QUrl::RemoveFilename);
        to.setPath(joinPath(to.path(), name));
        if (to.isLocalFile() && QFileInfo::exists(to.toLocalFile()) && from.fileName().compare(name, Qt::CaseInsensitive) != 0) {
            return i18n("There is already an item called “%1” here.", name);
        }
        KIO::CopyJob *job = KIO::moveAs(from, to, KIO::HideProgressInfo);
        job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {from}, to, job);
        connect(job, &KJob::result, this, [this, to](KJob *j) {
            if (!j->error()) setUrls({to});
        });
        return {};
    }
    if (reload) QTimer::singleShot(300, this, &FileProperties::load);
    return {};
}
