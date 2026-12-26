/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "library.h"
#include "config.h"

#include <KFileItem>
#include <KFileMetaData/EmbeddedImageData>
#include <KFileMetaData/ExtractorCollection>
#include <KFileMetaData/Extractor>
#include <KFileMetaData/SimpleExtractionResult>
#include <KIO/PreviewJob>
#include <KLocalizedString>

#include <QCollator>
#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QImageReader>
#include <QMimeDatabase>
#include <QPointer>
#include <QtConcurrentRun>

using namespace Qt::StringLiterals;
using namespace KFileMetaData;

namespace
{
// a few audio files are not audio/* (e.g. application/ogg)
bool isMediaMime(const QMimeType &mime, bool *video = nullptr)
{
    const QString name = mime.name();
    bool v = name.startsWith(u"video/"_s) || mime.inherits(u"video/mp4"_s) || name == u"application/x-matroska"_s
        || name == u"video/webm"_s;
    bool a = name.startsWith(u"audio/"_s) || name == u"application/ogg"_s || name == u"application/x-ogg"_s;
    // no playlists or cue sheets
    if (name == u"audio/x-mpegurl"_s || name == u"audio/x-scpls"_s || name == u"application/x-cue"_s
        || name == u"audio/x-ms-asx"_s || name == u"audio/mpegurl"_s)
        a = false;
    if (video) *video = v;
    return v || a;
}

QString coverFile(const QString &dir)
{
    static const QStringList names = {u"cover"_s, u"folder"_s, u"front"_s, u"album"_s, u"Cover"_s, u"Folder"_s, u"Front"_s, u"AlbumArt"_s};
    static const QStringList exts = {u"jpg"_s, u"jpeg"_s, u"png"_s, u"webp"_s};
    for (const QString &n : names)
        for (const QString &e : exts) {
            const QString p = dir + u'/' + n + u'.' + e;
            if (QFileInfo::exists(p)) return p;
        }
    return {};
}

QString albumKey(const QString &album, const QString &artist)
{
    return album.toCaseFolded() + u'\x1f' + artist.toCaseFolded();
}
}

Library::Library(Config *config, QObject *parent)
    : QObject(parent)
    , m_config(config)
{
    connect(&m_watcher, &QFutureWatcher<Result>::finished, this, &Library::finished);
    connect(config, &Config::foldersChanged, this, &Library::rescan);
}

void Library::rescan()
{
    if (m_watcher.isRunning()) {
        m_again = true;
        return;
    }
    m_watcher.setFuture(QtConcurrent::run(&Library::scan, m_config->musicFolders(), m_config->videoFolders()));
    Q_EMIT scanningChanged();
}

bool Library::isMedia(const QUrl &url)
{
    static QMimeDatabase db;
    return url.isLocalFile() && isMediaMime(db.mimeTypeForFile(url.toLocalFile()));
}

QUrl Library::urlFromArgument(const QString &arg)
{
    return QUrl::fromUserInput(arg, QDir::currentPath(), QUrl::AssumeLocalFile);
}

// the front cover inside the file (or any picture there)
QByteArray Library::embeddedCover(const QString &path)
{
    static thread_local QMimeDatabase db;
    static thread_local ExtractorCollection collection;
    const QString mime = db.mimeTypeForFile(path).name();
    SimpleExtractionResult result(path, mime, ExtractionResult::ExtractImageData);
    for (Extractor *ex : collection.fetchExtractors(mime)) ex->extract(&result);
    const auto images = result.imageData();
    if (images.isEmpty()) return {};
    return images.value(EmbeddedImageData::FrontCover, images.first());
}

bool Library::hasCover(const QString &path)
{
    // the front cover in the file, or a picture in its folder
    if (!coverFile(QFileInfo(path).absolutePath()).isEmpty()) return true;
    return !embeddedCover(path).isEmpty();
}

QVariantMap Library::read(const QString &path)
{
    static thread_local QMimeDatabase db;
    const QMimeType mime = db.mimeTypeForFile(path);
    bool video = false;
    isMediaMime(mime, &video);

    // a collection per thread: the extractors are not shared between threads
    static thread_local ExtractorCollection collection;
    SimpleExtractionResult result(path, mime.name(), ExtractionResult::ExtractMetaData);
    for (Extractor *ex : collection.fetchExtractors(mime.name())) ex->extract(&result);
    const PropertyMultiMap props = result.properties();
    auto text = [&props](Property::Property p) { return props.value(p).toString().trimmed(); };

    const QFileInfo fi(path);
    QVariantMap m;
    m[u"url"_s] = QUrl::fromLocalFile(path).toString();
    m[u"path"_s] = path;
    m[u"video"_s] = video;
    QString title = text(Property::Title);
    m[u"title"_s] = title.isEmpty() ? fi.completeBaseName() : title;
    m[u"artist"_s] = text(Property::Artist);
    m[u"album"_s] = text(Property::Album);
    m[u"albumArtist"_s] = text(Property::AlbumArtist);
    m[u"genre"_s] = text(Property::Genre);
    m[u"track"_s] = props.value(Property::TrackNumber).toInt();
    m[u"year"_s] = props.value(Property::ReleaseYear).toInt();
    m[u"duration"_s] = qint64(props.value(Property::Duration).toDouble() * 1000);
    m[u"width"_s] = props.value(Property::Width).toInt();
    m[u"height"_s] = props.value(Property::Height).toInt();
    m[u"size"_s] = fi.size();
    m[u"folder"_s] = fi.absolutePath();
    QString cover;
    if (!video && hasCover(path)) cover = u"image://cover/"_s + QString::fromLatin1(QUrl::toPercentEncoding(path));
    else if (video) cover = u"image://thumb/"_s + QString::fromLatin1(QUrl::toPercentEncoding(path));
    m[u"cover"_s] = cover;
    return m;
}

QVariantMap Library::info(const QUrl &url) const
{
    if (!url.isLocalFile()) {
        // streams: only the name
        return {{u"url"_s, url.toString()}, {u"path"_s, QString()}, {u"title"_s, url.fileName().isEmpty() ? url.toString() : url.fileName()},
                {u"artist"_s, QString()}, {u"album"_s, QString()}, {u"duration"_s, 0}, {u"video"_s, false}, {u"cover"_s, QString()}};
    }
    return read(url.toLocalFile());
}

QVariantList Library::expand(const QVariantList &urls) const
{
    QVariantList out;
    QCollator coll;
    coll.setNumericMode(true);
    for (const QVariant &v : urls) {
        const QUrl url = v.canConvert<QUrl>() ? v.toUrl() : QUrl(v.toString());
        if (!url.isLocalFile()) {
            if (url.isValid() && !url.scheme().isEmpty()) out << info(url);
            continue;
        }
        const QString path = url.toLocalFile();
        if (QFileInfo(path).isDir()) {
            QStringList files;
            QDirIterator it(path, QDir::Files, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
            while (it.hasNext()) {
                const QString f = it.next();
                if (isMedia(QUrl::fromLocalFile(f))) files << f;
            }
            std::sort(files.begin(), files.end(), [&coll](const QString &a, const QString &b) { return coll.compare(a, b) < 0; });
            for (const QString &f : files) out << read(f);
        } else if (QFileInfo::exists(path) && isMedia(url)) {
            out << read(path);
        }
    }
    return out;
}

void Library::expandAsync(const QVariantList &urls, int id)
{
    auto *watcher = new QFutureWatcher<QVariantList>(this);
    connect(watcher, &QFutureWatcher<QVariantList>::finished, this, [this, watcher, id] {
        Q_EMIT expanded(id, watcher->result());
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run([this, urls] { return expand(urls); }));
}

Library::Result Library::scan(const QStringList &music, const QStringList &video)
{
    Result r;
    QSet<QString> seen;
    auto walk = [&seen, &r](const QStringList &folders, bool wantVideo, QVariantList &into) {
        for (const QString &folder : folders) {
            if (folder.isEmpty() || !QFileInfo(folder).isDir()) continue;
            QDirIterator it(folder, QDir::Files, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
            while (it.hasNext()) {
                const QString f = QFileInfo(it.next()).canonicalFilePath();
                if (f.isEmpty() || seen.contains(f)) continue;
                static thread_local QMimeDatabase db;
                bool isVideo = false;
                if (!isMediaMime(db.mimeTypeForFile(f), &isVideo)) continue;
                // a video in the music folder belongs to the videos, and the other way round
                seen.insert(f);
                QVariantMap m = read(f);
                if (isVideo == wantVideo) into << m;
                else if (!wantVideo) r.videos << m;
                else r.songs << m;
            }
        }
    };
    walk(music, false, r.songs);
    walk(video, true, r.videos);
    return r;
}

void Library::finished()
{
    Result r = m_watcher.result();
    QCollator coll;
    coll.setNumericMode(true);
    coll.setCaseSensitivity(Qt::CaseInsensitive);
    auto byText = [&coll](const QString &key) {
        return [&coll, key](const QVariant &a, const QVariant &b) { return coll.compare(a.toMap()[key].toString(), b.toMap()[key].toString()) < 0; };
    };
    std::sort(r.songs.begin(), r.songs.end(), byText(u"title"_s));
    std::sort(r.videos.begin(), r.videos.end(), byText(u"title"_s));
    m_songs = r.songs;
    m_videos = r.videos;

    // albums: by album and album artist (or artist)
    QHash<QString, QVariantMap> albums;
    QHash<QString, QVariantMap> artists;
    for (const QVariant &v : std::as_const(m_songs)) {
        const QVariantMap s = v.toMap();
        const QString artist = s[u"albumArtist"_s].toString().isEmpty() ? s[u"artist"_s].toString() : s[u"albumArtist"_s].toString();
        const QString album = s[u"album"_s].toString();
        const QString key = albumKey(album, artist);
        QVariantMap &a = albums[key];
        if (a.isEmpty()) {
            a[u"key"_s] = key;
            a[u"title"_s] = album.isEmpty() ? i18n("Unknown album") : album;
            a[u"artist"_s] = artist.isEmpty() ? i18n("Unknown artist") : artist;
            a[u"year"_s] = s[u"year"_s];
            a[u"cover"_s] = QString();
            a[u"count"_s] = 0;
        }
        a[u"count"_s] = a[u"count"_s].toInt() + 1;
        if (a[u"cover"_s].toString().isEmpty()) a[u"cover"_s] = s[u"cover"_s];
        if (a[u"year"_s].toInt() == 0) a[u"year"_s] = s[u"year"_s];

        const QString name = s[u"artist"_s].toString().isEmpty() ? i18n("Unknown artist") : s[u"artist"_s].toString();
        QVariantMap &ar = artists[name.toCaseFolded()];
        if (ar.isEmpty()) {
            ar[u"name"_s] = name;
            ar[u"count"_s] = 0;
            ar[u"cover"_s] = QString();
        }
        ar[u"count"_s] = ar[u"count"_s].toInt() + 1;
        if (ar[u"cover"_s].toString().isEmpty()) ar[u"cover"_s] = s[u"cover"_s];
    }
    m_albums.clear();
    for (const QVariantMap &a : std::as_const(albums)) m_albums << a;
    std::sort(m_albums.begin(), m_albums.end(), byText(u"title"_s));
    m_artists.clear();
    for (const QVariantMap &a : std::as_const(artists)) m_artists << a;
    std::sort(m_artists.begin(), m_artists.end(), byText(u"name"_s));

    m_ready = true;
    Q_EMIT changed();
    Q_EMIT scanningChanged();
    if (m_again) {
        m_again = false;
        rescan();
    }
}

QVariantList Library::albumSongs(const QString &key) const
{
    QVariantList out;
    for (const QVariant &v : m_songs) {
        const QVariantMap s = v.toMap();
        const QString artist = s[u"albumArtist"_s].toString().isEmpty() ? s[u"artist"_s].toString() : s[u"albumArtist"_s].toString();
        if (albumKey(s[u"album"_s].toString(), artist) == key) out << s;
    }
    // by track number, then by file name
    std::stable_sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        const int ta = a.toMap()[u"track"_s].toInt(), tb = b.toMap()[u"track"_s].toInt();
        if (ta != tb) return ta < tb;
        return a.toMap()[u"path"_s].toString() < b.toMap()[u"path"_s].toString();
    });
    return out;
}

QVariantList Library::artistSongs(const QString &artist) const
{
    QVariantList out;
    for (const QVariant &v : m_songs) {
        const QVariantMap s = v.toMap();
        const QString name = s[u"artist"_s].toString().isEmpty() ? i18n("Unknown artist") : s[u"artist"_s].toString();
        if (name.compare(artist, Qt::CaseInsensitive) == 0) out << s;
    }
    return out;
}

QString Library::formatTime(qint64 ms)
{
    if (ms < 0) ms = 0;
    const qint64 s = ms / 1000;
    if (s >= 3600) return u"%1:%2:%3"_s.arg(s / 3600).arg((s / 60) % 60, 2, 10, u'0').arg(s % 60, 2, 10, u'0');
    return u"%1:%2"_s.arg(s / 60).arg(s % 60, 2, 10, u'0');
}

// ---- pictures -------------------------------------------------------------

CoverProvider::CoverProvider()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
}

QImage CoverProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    const QString path = QUrl::fromPercentEncoding(id.toUtf8());
    QImage img;
    const QByteArray data = Library::embeddedCover(path);
    if (!data.isEmpty()) img.loadFromData(data);
    if (img.isNull()) {
        const QString file = coverFile(QFileInfo(path).absolutePath());
        if (!file.isEmpty()) {
            QImageReader reader(file);
            reader.setAutoTransform(true);
            img = reader.read();
        }
    }
    if (size) *size = img.size();
    // only one side asked for (0): the other follows the picture
    QSize want = requestedSize;
    if (!img.isNull() && want.width() > 0 && want.height() <= 0) want.setHeight(img.height() * want.width() / std::max(1, img.width()));
    if (!img.isNull() && want.height() > 0 && want.width() <= 0) want.setWidth(img.width() * want.height() / std::max(1, img.height()));
    if (!img.isNull() && want.width() > 0 && want.height() > 0 && (img.width() > want.width() || img.height() > want.height()))
        img = img.scaled(want, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    return img;
}

namespace
{
class ThumbnailResponse : public QQuickImageResponse
{
public:
    ThumbnailResponse(const QString &path, const QSize &size)
    {
        QPointer<ThumbnailResponse> self(this);
        const QSize want = size.isValid() ? size : QSize(320, 180);
        // KIO jobs belong to the main thread
        QMetaObject::invokeMethod(qApp, [self, path, want] {
            if (!self) return;
            KFileItem item(QUrl::fromLocalFile(path));
            const QStringList plugins = KIO::PreviewJob::availablePlugins();
            auto *job = KIO::filePreview(KFileItemList{item}, want, &plugins);
            job->setScaleType(KIO::PreviewJob::Scaled);
            job->setIgnoreMaximumSize(true);
            QObject::connect(job, &KIO::PreviewJob::gotPreview, qApp, [self](const KFileItem &, const QPixmap &pix) {
                if (self) self->done(pix.toImage());
            });
            QObject::connect(job, &KIO::PreviewJob::failed, qApp, [self](const KFileItem &) {
                if (self) self->done({});
            });
        }, Qt::QueuedConnection);
    }
    void done(const QImage &img)
    {
        if (m_done) return;
        m_done = true;
        m_image = img;
        Q_EMIT finished();
    }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? u"no preview"_s : QString(); }

private:
    QImage m_image;
    bool m_done = false;
};
}

QQuickImageResponse *ThumbnailProvider::requestImageResponse(const QString &id, const QSize &requestedSize)
{
    return new ThumbnailResponse(QUrl::fromPercentEncoding(id.toUtf8()), requestedSize);
}
