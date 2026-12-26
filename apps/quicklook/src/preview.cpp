/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "preview.h"
#include "testhooks.h"

#include <KApplicationTrader>
#include <KFormat>
#include <KIO/ApplicationLauncherJob>
#include <KIO/DirectorySizeJob>
#include <KIO/JobUiDelegateFactory>
#include <KIO/ListJob>
#include <KIO/OpenFileManagerWindowJob>
#include <KLocalizedString>
#include <KProtocolInfo>
#include <KService>
#include <KWindowSystem>

#include <QClipboard>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QImageReader>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QStringDecoder>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
// the most files of an archive that are listed (all are counted)
constexpr int kMaxEntries = 5000;

bool testing()
{
    return !TEST_ENV("REBREEZE_QUICKLOOK_TEST").isEmpty();
}

QString archiveProtocol(const QMimeType &mime)
{
    const QString name = mime.name();
    // documents that are zips inside open as documents, not as archives
    if (name.startsWith(u"application/vnd.oasis"_s) || name.startsWith(u"application/vnd.openxmlformats"_s)
        || name == u"application/x-webarchive"_s || name == u"application/java-archive"_s || name.startsWith(u"application/x-krita"_s)
        || name.startsWith(u"application/epub"_s))
        return {};
    for (const QString &protocol : {u"zip"_s, u"tar"_s, u"sevenz"_s, u"ar"_s}) {
        if (KProtocolInfo::archiveMimetypes(protocol).contains(name)) return protocol;
    }
    return {};
}

bool isOneOf(const QMimeType &mime, const QStringList &names)
{
    for (const QString &n : names) {
        if (mime.inherits(n)) return true;
    }
    return false;
}

QString kindOf(const QMimeType &mime, const QString &path, bool *animated)
{
    const QString name = mime.name();
    static const QStringList images = [] {
        QStringList out;
        for (const QByteArray &m : QImageReader::supportedMimeTypes()) out.append(QString::fromLatin1(m));
        return out;
    }();
    if (name.startsWith(u"image/"_s) && isOneOf(mime, images)) {
        QImageReader reader(path);
        *animated = reader.supportsAnimation() && reader.imageCount() != 1;
        return u"image"_s;
    }
    // playlists are text
    if (name.startsWith(u"video/"_s) && !mime.inherits(u"text/plain"_s)) return u"video"_s;
    if (name.startsWith(u"audio/"_s) && !mime.inherits(u"text/plain"_s)) return u"audio"_s;
    if (mime.inherits(u"application/pdf"_s)) return u"pdf"_s;
    if (isOneOf(mime, {u"text/markdown"_s, u"text/x-markdown"_s})) return u"markdown"_s;
    if (!archiveProtocol(mime).isEmpty()) return u"archive"_s;
    if (name.startsWith(u"font/"_s)
        || isOneOf(mime, {u"application/x-font-ttf"_s, u"application/x-font-otf"_s, u"application/vnd.ms-opentype"_s, u"font/woff"_s}))
        return u"font"_s;
    // what the 3D viewer opens (apps/modelviewer)
    static const QStringList models = {u"model/gltf+json"_s, u"model/gltf-binary"_s, u"model/obj"_s,     u"model/stl"_s,
                                       u"model/x.stl-binary"_s, u"model/x.stl-ascii"_s, u"model/x-ply"_s, u"model/x-fbx"_s,
                                       u"model/vnd.collada+xml"_s, u"model/3mf"_s, u"image/x-3ds"_s, u"application/x-tgif"_s};
    if (isOneOf(mime, models)) return u"model"_s;
    if (mime.inherits(u"text/plain"_s) || name == u"application/x-zerosize"_s) return u"text"_s;
    return u"other"_s;
}

QString dateText(const QDateTime &time)
{
    if (!time.isValid()) return {};
    // "Tuesday, 22 December 2026, 17:51": the date in full, the time short
    const QLocale locale;
    return i18nc("date, time", "%1, %2", locale.toString(time.date(), QLocale::LongFormat), locale.toString(time.time(), QLocale::ShortFormat));
}
}

Preview::Preview(QObject *parent)
    : QObject(parent)
{
}

void Preview::setFiles(const QStringList &files, int index)
{
    if (files.isEmpty()) return;
    index = qBound(0, index, int(files.size()) - 1);
    if (files == m_files && index == m_index) return;
    if (files != m_files) {
        m_files = files;
        m_index = -1;
        Q_EMIT filesChanged();
    }
    setIndex(index);
}

void Preview::setIndex(int index)
{
    if (m_files.isEmpty()) return;
    index = qBound(0, index, int(m_files.size()) - 1);
    if (index == m_index) return;
    m_index = index;
    describeCurrent();
}

void Preview::setShown(bool shown)
{
    if (m_shown == shown) return;
    m_shown = shown;
    if (!shown) stopJobs();
    else if (m_index >= 0) describeCurrent();
    Q_EMIT shownChanged(shown);
}

QVariantMap Preview::describe(const QUrl &url) const
{
    QVariantMap d;
    static const QMimeDatabase db;
    const bool local = url.isLocalFile();
    const QString path = local ? url.toLocalFile() : QString();
    const QFileInfo info(path);
    d[u"url"_s] = url.toString();
    d[u"path"_s] = path;
    d[u"local"_s] = local;
    QString name = local ? info.fileName() : url.fileName();
    if (name.isEmpty()) name = local ? path : url.toDisplayString();
    d[u"name"_s] = name;
    d[u"folder"_s] = local ? QDir::toNativeSeparators(info.absolutePath()) : url.adjusted(QUrl::RemoveFilename).toDisplayString();
    const bool exists = !local || info.exists();
    d[u"exists"_s] = exists;
    const QMimeType mime = local && exists ? db.mimeTypeForFile(info) : db.mimeTypeForFile(name, QMimeDatabase::MatchExtension);
    d[u"mime"_s] = mime.name();
    d[u"typeName"_s] = mime.comment();
    QString icon = mime.iconName();
    if (!QIcon::hasThemeIcon(icon)) icon = mime.genericIconName();
    d[u"icon"_s] = icon;
    const bool dir = local && info.isDir();
    d[u"isDir"_s] = dir;
    bool animated = false;
    QString kind = u"other"_s;
    if (!exists) kind = u"missing"_s;
    else if (dir) kind = u"folder"_s;
    else if (local && info.isReadable()) kind = kindOf(mime, path, &animated);
    d[u"kind"_s] = kind;
    d[u"animated"_s] = animated;
    if (local && exists) {
        if (!dir) {
            d[u"size"_s] = info.size();
            d[u"sizeText"_s] = KFormat().formatByteSize(double(info.size()));
        }
        d[u"modified"_s] = dateText(info.lastModified());
        d[u"created"_s] = dateText(info.birthTime());
    }
    // the app that opens it
    if (const KService::Ptr app = KApplicationTrader::preferredService(mime.name())) {
        d[u"appName"_s] = app->name();
        d[u"appIcon"_s] = app->icon();
        d[u"appId"_s] = app->storageId();
    }
    return d;
}

void Preview::describeCurrent()
{
    stopJobs();
    m_current = m_index >= 0 ? describe(QUrl(m_files.at(m_index))) : QVariantMap();
    m_entries.clear();
    m_entriesInfo.clear();
    m_folder.clear();
    Q_EMIT currentChanged();
    Q_EMIT entriesChanged();
    Q_EMIT folderChanged();
    if (!m_shown) return;
    const QString kind = m_current.value(u"kind"_s).toString();
    if (kind == u"archive"_s) loadEntries();
    else if (kind == u"folder"_s) loadFolder();
}

void Preview::stopJobs()
{
    if (m_entriesJob) m_entriesJob->kill(KJob::Quietly);
    if (m_folderJob) m_folderJob->kill(KJob::Quietly);
    m_entriesJob = nullptr;
    m_folderJob = nullptr;
}

void Preview::loadEntries()
{
    static const QMimeDatabase db;
    const QUrl file(m_current.value(u"url"_s).toString());
    QUrl root = file;
    root.setScheme(archiveProtocol(db.mimeTypeForName(m_current.value(u"mime"_s).toString())));
    root.setPath(file.path() + u'/');
    auto *job = KIO::listRecursive(root, KIO::HideProgressInfo, KIO::ListJob::ListFlag::IncludeHidden);
    m_entriesJob = job;
    auto counts = std::make_shared<QVariantMap>();
    auto list = std::make_shared<QList<QVariantMap>>();
    auto total = std::make_shared<qint64>(0);
    auto files = std::make_shared<int>(0);
    auto folders = std::make_shared<int>(0);
    connect(job, &KIO::ListJob::entries, this, [list, total, files, folders](KIO::Job *, const KIO::UDSEntryList &entries) {
        for (const KIO::UDSEntry &e : entries) {
            const QString path = e.stringValue(KIO::UDSEntry::UDS_NAME);
            if (path.isEmpty() || path == u"."_s) continue;
            const bool dir = e.isDir();
            const qint64 size = dir ? 0 : e.numberValue(KIO::UDSEntry::UDS_SIZE, 0);
            if (dir) ++*folders;
            else ++*files;
            *total += size;
            if (list->size() >= kMaxEntries) continue;
            const int slash = path.lastIndexOf(u'/');
            QString icon = u"inode-directory"_s;
            if (!dir) {
                const QMimeType mime = db.mimeTypeForFile(path, QMimeDatabase::MatchExtension);
                icon = QIcon::hasThemeIcon(mime.iconName()) ? mime.iconName() : mime.genericIconName();
            }
            list->append({{u"path"_s, path},
                          {u"name"_s, path.mid(slash + 1)},
                          {u"parent"_s, slash > 0 ? path.left(slash + 1) : QString()},
                          {u"depth"_s, int(path.count(u'/'))},
                          {u"dir"_s, dir},
                          {u"size"_s, size},
                          {u"sizeText"_s, dir ? QString() : KFormat().formatByteSize(double(size))},
                          {u"icon"_s, icon}});
        }
    });
    connect(job, &KJob::result, this, [this, job, list, total, files, folders] {
        if (m_entriesJob != job) return;
        m_entriesJob = nullptr;
        // folders first in each folder, by name, like the file manager
        std::sort(list->begin(), list->end(), [](const QVariantMap &a, const QVariantMap &b) {
            return QString::localeAwareCompare(a.value(u"path"_s).toString(), b.value(u"path"_s).toString()) < 0;
        });
        m_entries.clear();
        for (const QVariantMap &e : std::as_const(*list)) m_entries.append(e);
        m_entriesInfo = {{u"count"_s, *files + *folders},
                         {u"files"_s, *files},
                         {u"folders"_s, *folders},
                         {u"size"_s, *total},
                         {u"sizeText"_s, KFormat().formatByteSize(double(*total))},
                         {u"listed"_s, int(list->size())},
                         {u"error"_s, job->error() ? job->errorString() : QString()}};
        Q_EMIT entriesChanged();
    });
    Q_EMIT entriesChanged();
}

void Preview::loadFolder()
{
    const QString path = m_current.value(u"path"_s).toString();
    const QDir dir(path);
    const int items = int(dir.entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot).size());
    m_folder = {{u"items"_s, items}, {u"counting"_s, true}};
    Q_EMIT folderChanged();
    auto *job = KIO::directorySize(QUrl::fromLocalFile(path));
    m_folderJob = job;
    connect(job, &KJob::result, this, [this, job, items] {
        if (m_folderJob != job) return;
        m_folderJob = nullptr;
        m_folder = {{u"items"_s, items},
                    {u"counting"_s, false},
                    {u"files"_s, qint64(job->totalFiles())},
                    {u"folders"_s, qint64(job->totalSubdirs())},
                    {u"size"_s, qint64(job->totalSize())},
                    {u"sizeText"_s, KFormat().formatByteSize(double(job->totalSize()))}};
        Q_EMIT folderChanged();
    });
}

void Preview::next()
{
    if (m_index + 1 >= m_files.size()) return;
    setIndex(m_index + 1);
    Q_EMIT fileChanged(m_files.at(m_index));
}

void Preview::previous()
{
    if (m_index <= 0) return;
    setIndex(m_index - 1);
    Q_EMIT fileChanged(m_files.at(m_index));
}

void Preview::openDefault()
{
    if (m_index < 0) return;
    const QUrl url(m_files.at(m_index));
    if (testing()) {
        // the test opens no apps
        m_current[u"opened"_s] = true;
        Q_EMIT opened();
        return;
    }
    const KService::Ptr app = KService::serviceByStorageId(m_current.value(u"appId"_s).toString());
    // without an app KIO asks which one to use
    auto *job = app ? new KIO::ApplicationLauncherJob(app) : new KIO::ApplicationLauncherJob();
    job->setUrls({url});
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->start();
    Q_EMIT opened();
}

void Preview::copy()
{
    if (m_index < 0) return;
    const QUrl url(m_files.at(m_index));
    auto *data = new QMimeData;
    data->setUrls({url});
    data->setText(url.isLocalFile() ? url.toLocalFile() : url.toString());
    // a copy, not a cut (the file manager reads this)
    data->setData(u"application/x-kde-cutselection"_s, "0");
    QGuiApplication::clipboard()->setMimeData(data);
}

QStringList Preview::clipboardUrls() const
{
    QStringList out;
    if (const QMimeData *data = QGuiApplication::clipboard()->mimeData()) {
        for (const QUrl &u : data->urls()) out.append(u.toString());
    }
    return out;
}

void Preview::showLocation()
{
    if (m_index < 0) return;
    if (testing()) {
        m_current[u"located"_s] = true;
        return;
    }
    KIO::highlightInFileManager({QUrl(m_files.at(m_index))});
}

QVariantMap Preview::readText(int maxBytes) const
{
    QVariantMap out;
    QFile f(m_current.value(u"path"_s).toString());
    if (!f.open(QIODevice::ReadOnly)) {
        out[u"error"_s] = f.errorString();
        return out;
    }
    QByteArray data = f.read(qint64(maxBytes) + 1);
    const bool truncated = data.size() > maxBytes;
    if (truncated) {
        data.truncate(maxBytes);
        // not in the middle of a line (or of a character)
        const int nl = int(data.lastIndexOf('\n'));
        if (nl > maxBytes / 2) data.truncate(nl + 1);
    }
    out[u"truncated"_s] = truncated;
    out[u"binary"_s] = data.left(8192).contains('\0');
    auto encoding = QStringConverter::encodingForData(data);
    QStringDecoder decoder(encoding.value_or(QStringConverter::Utf8));
    QString text = decoder.decode(data);
    if (decoder.hasError()) text = QString::fromLatin1(data);
    out[u"text"_s] = text;
    return out;
}

void Preview::activate(QWindow *window)
{
    if (!window) return;
    if (!m_token.isEmpty()) KWindowSystem::setCurrentXdgActivationToken(m_token);
    m_token.clear();
    KWindowSystem::activateWindow(window);
    window->requestActivate();
}

void Preview::show(const QStringList &files, int index, const QString &token)
{
    setFiles(files, index);
    m_token = token;
    setShown(true);
    Q_EMIT activateRequested();
}

void Preview::toggle(const QStringList &files, int index, const QString &token)
{
    if (m_shown) hide();
    else show(files, index, token);
}

void Preview::update(const QStringList &files, int index)
{
    if (m_shown) setFiles(files, index);
}

void Preview::hide()
{
    setShown(false);
}
