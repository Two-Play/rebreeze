/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "mpris.h"
#include "async.h"
#include "library.h"

#include <KLocalizedString>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QString kPath = u"/org/mpris/MediaPlayer2"_s;
const QString kRoot = u"org.mpris.MediaPlayer2"_s;
const QString kPlayer = u"org.mpris.MediaPlayer2.Player"_s;
}

Mpris::Mpris(QObject *parent)
    : QObject(parent)
{
    new MprisRootAdaptor(this);
    new MprisPlayerAdaptor(this);
    auto bus = QDBusConnection::sessionBus();
    bus.registerObject(kPath, this);
    m_registered = bus.registerService(serviceName());
    // a second window (opened with --new-window) gets its own name
    if (!m_registered) m_registered = bus.registerService(serviceName() + u".instance"_s + QString::number(getpid()));
}

QString Mpris::serviceName() const
{
    return u"org.mpris.MediaPlayer2.rebreeze_mediaplayer"_s;
}

void Mpris::setPlaybackStatus(const QString &s)
{
    if (s == m_status) return;
    m_status = s;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setLoopStatus(const QString &s)
{
    if (s == m_loop) return;
    m_loop = s;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setShuffle(bool on)
{
    if (on == m_shuffle) return;
    m_shuffle = on;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setVolume(qreal v)
{
    if (qFuzzyCompare(v, m_volume)) return;
    m_volume = v;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setCanGoNext(bool on)
{
    if (on == m_canNext) return;
    m_canNext = on;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setCanGoPrevious(bool on)
{
    if (on == m_canPrevious) return;
    m_canPrevious = on;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setCanSeek(bool on)
{
    if (on == m_canSeek) return;
    m_canSeek = on;
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setTrack(const QVariantMap &track)
{
    if (track == m_track) return;
    if (track.value(u"url"_s) != m_track.value(u"url"_s)) {
        ++m_trackNumber;
        m_length = 0;
        m_position = 0;
    }
    m_track = track;
    updateArt();
    Q_EMIT stateChanged();
    notifyPlayer();
}
void Mpris::setLength(qint64 ms)
{
    if (ms == m_length) return;
    m_length = ms;
    Q_EMIT stateChanged();
    notifyPlayer();
}

void Mpris::seeked(qint64 ms)
{
    m_position = ms;
    Q_EMIT seekedSignal(ms * 1000);
}

QDBusObjectPath Mpris::trackId() const
{
    if (m_track.isEmpty()) return QDBusObjectPath(u"/org/mpris/MediaPlayer2/TrackList/NoTrack"_s);
    return QDBusObjectPath(u"/org/kde/rebreeze/mediaplayer/track/"_s + QString::number(m_trackNumber));
}

// the cover cache keeps the newest `keep` files (it would only grow otherwise)
int Mpris::pruneCovers(const QString &dir, int keep)
{
    const QFileInfoList files = QDir(dir).entryInfoList({u"*.png"_s}, QDir::Files, QDir::Time);
    for (int i = keep; i < files.size(); ++i) QFile::remove(files.at(i).absoluteFilePath());
    return int(std::min<qsizetype>(files.size(), keep));
}

// a cover inside the file is written to the cache: MPRIS wants a file
void Mpris::updateArt()
{
    const QString cover = m_track.value(u"cover"_s).toString();
    if (!cover.startsWith(u"image://cover/"_s)) {
        m_artFor.clear();
        m_artCache.clear();
        return;
    }
    const QString path = QUrl::fromPercentEncoding(cover.mid(14).toUtf8());
    if (path == m_artFor) return;
    m_artFor = path;
    m_artCache.clear();
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + u"/covers"_s;
    // the key: path, time of change and size, so a changed file gets its new cover
    const QFileInfo info(path);
    const QString key = path + u'|' + QString::number(info.lastModified().toMSecsSinceEpoch()) + u'|' + QString::number(info.size());
    const QString file = dir + u'/' + QString::fromLatin1(QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Md5).toHex()) + u".png"_s;
    if (QFileInfo::exists(file)) {
        m_artCache = QUrl::fromLocalFile(file).toString();
        return;
    }
    // a new one: read from the music file and written in a worker thread
    // (whole, or not at all); MPRIS hears of it once it is there
    Async::onWorker(this, [id = cover.mid(14), dir, file] {
        CoverProvider provider;
        QSize size;
        const QImage img = provider.requestImage(id, &size, QSize(512, 512));
        QSaveFile out(file);
        if (img.isNull() || !QDir().mkpath(dir) || !out.open(QIODevice::WriteOnly) || !img.save(&out, "PNG") || !out.commit()) return QString();
        pruneCovers(dir, 200);
        return file;
    }, [this, path](const QString &file) {
        // another track meanwhile: that one has its own
        if (file.isEmpty() || path != m_artFor) return;
        m_artCache = QUrl::fromLocalFile(file).toString();
        notifyPlayer();
    });
}

QVariantMap Mpris::metadata() const
{
    QVariantMap m;
    m[u"mpris:trackid"_s] = QVariant::fromValue(trackId());
    if (m_track.isEmpty()) return m;
    const qint64 length = m_length > 0 ? m_length : m_track.value(u"duration"_s).toLongLong();
    if (length > 0) m[u"mpris:length"_s] = qlonglong(length * 1000);
    m[u"xesam:title"_s] = m_track.value(u"title"_s).toString();
    const QString artist = m_track.value(u"artist"_s).toString();
    if (!artist.isEmpty()) m[u"xesam:artist"_s] = QStringList{artist};
    const QString album = m_track.value(u"album"_s).toString();
    if (!album.isEmpty()) m[u"xesam:album"_s] = album;
    const QString albumArtist = m_track.value(u"albumArtist"_s).toString();
    if (!albumArtist.isEmpty()) m[u"xesam:albumArtist"_s] = QStringList{albumArtist};
    if (m_track.value(u"track"_s).toInt() > 0) m[u"xesam:trackNumber"_s] = m_track.value(u"track"_s).toInt();
    m[u"xesam:url"_s] = m_track.value(u"url"_s).toString();
    if (!m_artCache.isEmpty()) m[u"mpris:artUrl"_s] = m_artCache;
    return m;
}

void Mpris::notifyPlayer()
{
    QVariantMap now{
        {u"PlaybackStatus"_s, m_status},
        {u"LoopStatus"_s, m_loop},
        {u"Shuffle"_s, m_shuffle},
        {u"Volume"_s, m_volume},
        {u"Metadata"_s, metadata()},
        {u"CanGoNext"_s, m_canNext},
        {u"CanGoPrevious"_s, m_canPrevious},
        {u"CanPlay"_s, canPlay()},
        {u"CanPause"_s, canPlay()},
        {u"CanSeek"_s, canSeekNow()},
    };
    QVariantMap changed;
    for (auto it = now.cbegin(); it != now.cend(); ++it)
        if (m_lastSent.value(it.key()) != it.value()) changed.insert(it.key(), it.value());
    m_lastSent = now;
    if (!changed.isEmpty()) notify(kPlayer, changed);
}

void Mpris::notify(const QString &interface, const QVariantMap &changed)
{
    QDBusMessage msg = QDBusMessage::createSignal(kPath, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s);
    msg << interface << changed << QStringList();
    QDBusConnection::sessionBus().send(msg);
}

// ---- adaptors -------------------------------------------------------------

MprisRootAdaptor::MprisRootAdaptor(Mpris *parent)
    : QDBusAbstractAdaptor(parent)
    , m_mpris(parent)
{
}

QString MprisRootAdaptor::identity() const
{
    return i18n("Media Player");
}
QString MprisRootAdaptor::desktopEntry() const
{
    return u"org.kde.rebreeze.mediaplayer"_s;
}
QStringList MprisRootAdaptor::uriSchemes() const
{
    return {u"file"_s, u"http"_s, u"https"_s};
}
QStringList MprisRootAdaptor::mimeTypes() const
{
    return {u"audio/mpeg"_s, u"audio/flac"_s, u"audio/ogg"_s, u"audio/x-vorbis+ogg"_s, u"audio/x-opus+ogg"_s, u"audio/mp4"_s, u"audio/x-wav"_s,
            u"video/mp4"_s, u"video/webm"_s, u"video/x-matroska"_s, u"video/ogg"_s, u"video/quicktime"_s};
}
void MprisRootAdaptor::Raise()
{
    Q_EMIT m_mpris->raiseRequested();
}
void MprisRootAdaptor::Quit()
{
    Q_EMIT m_mpris->quitRequested();
}

MprisPlayerAdaptor::MprisPlayerAdaptor(Mpris *parent)
    : QDBusAbstractAdaptor(parent)
    , m_mpris(parent)
{
    connect(parent, &Mpris::seekedSignal, this, &MprisPlayerAdaptor::Seeked);
}

void MprisPlayerAdaptor::SetPosition(const QDBusObjectPath &trackId, qlonglong us)
{
    // only for the track that plays (the spec: else ignore it)
    if (trackId != m_mpris->trackId()) return;
    Q_EMIT m_mpris->setPositionRequested(us / 1000);
}
