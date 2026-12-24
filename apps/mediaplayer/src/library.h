/*
    The media library: the songs and videos in the music and video folders
    (XDG folders unless set otherwise), read in the background with
    KFileMetaData (title, artist, album, track, year, length, size), and
    the albums made from the songs.

    Every item is a map:
        { url, path, title, artist, album, albumArtist, genre, track, year,
          duration (ms), video (bool), cover ("image://cover/…" or "") }

    CoverProvider ("image://cover/<path>") gives the embedded front cover
    of a file or the cover.jpg / folder.jpg next to it; ThumbnailProvider
    ("image://thumb/<path>") a frame of a video (KIO's previews).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QFutureWatcher>
#include <QObject>
#include <QQuickAsyncImageProvider>
#include <QQuickImageProvider>
#include <QUrl>
#include <QVariant>

class Config;

class Library : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList songs READ songs NOTIFY changed)
    Q_PROPERTY(QVariantList albums READ albums NOTIFY changed)
    Q_PROPERTY(QVariantList artists READ artists NOTIFY changed)
    Q_PROPERTY(QVariantList videos READ videos NOTIFY changed)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    // whether a scan has finished at least once
    Q_PROPERTY(bool ready READ ready NOTIFY changed)

public:
    explicit Library(Config *config, QObject *parent = nullptr);

    QVariantList songs() const { return m_songs; }
    QVariantList albums() const { return m_albums; }
    QVariantList artists() const { return m_artists; }
    QVariantList videos() const { return m_videos; }
    bool scanning() const { return m_watcher.isRunning(); }
    bool ready() const { return m_ready; }

    // reads the folders again
    Q_INVOKABLE void rescan();
    // the item of one file (also outside the library)
    Q_INVOKABLE QVariantMap info(const QUrl &url) const;
    // files and folders (drag and drop, command line) as items: folders
    // with all media files in them, sorted; other files are left out
    Q_INVOKABLE QVariantList expand(const QVariantList &urls) const;
    // the same in a worker thread (reading the tags of a big folder takes
    // a while): the result comes with expanded(id, items)
    Q_INVOKABLE void expandAsync(const QVariantList &urls, int id);
    // a file or folder from the command line, relative to the start folder
    Q_INVOKABLE static QUrl urlFromArgument(const QString &arg);
    Q_INVOKABLE static QUrl localUrl(const QString &path) { return QUrl::fromLocalFile(path); }
    // whether the file is audio or video
    Q_INVOKABLE static bool isMedia(const QUrl &url);
    // "3:07", "1:02:03"
    Q_INVOKABLE static QString formatTime(qint64 ms);
    // the songs of an album (albums()[i].key)
    Q_INVOKABLE QVariantList albumSongs(const QString &key) const;
    Q_INVOKABLE QVariantList artistSongs(const QString &artist) const;

    // the work of one file, also used by the scan
    static QVariantMap read(const QString &path);
    static bool hasCover(const QString &path);
    static QByteArray embeddedCover(const QString &path);

Q_SIGNALS:
    void expanded(int id, const QVariantList &items);
    void changed();
    void scanningChanged();

private:
    struct Result {
        QVariantList songs, videos;
    };
    static Result scan(const QStringList &music, const QStringList &video);
    void finished();

    Config *m_config;
    QFutureWatcher<Result> m_watcher;
    QVariantList m_songs, m_albums, m_artists, m_videos;
    bool m_ready = false;
    bool m_again = false;
};

class CoverProvider : public QQuickImageProvider
{
public:
    CoverProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

class ThumbnailProvider : public QQuickAsyncImageProvider
{
public:
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;
};
