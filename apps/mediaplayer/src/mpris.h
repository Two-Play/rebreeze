/*
    MPRIS (org.mpris.MediaPlayer2.rebreeze_mediaplayer): the media
    controls of Plasma (tray, lock screen, media keys) see what plays and
    can control it. QML sets the state; the requests from the bus come
    back as signals that QML carries out on its player.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDBusAbstractAdaptor>
#include <QDBusObjectPath>
#include <QObject>
#include <QVariantMap>

class Mpris : public QObject
{
    Q_OBJECT
    // "Playing", "Paused" or "Stopped"
    Q_PROPERTY(QString playbackStatus MEMBER m_status WRITE setPlaybackStatus NOTIFY stateChanged)
    // "None", "Track" or "Playlist"
    Q_PROPERTY(QString loopStatus MEMBER m_loop WRITE setLoopStatus NOTIFY stateChanged)
    Q_PROPERTY(bool shuffle MEMBER m_shuffle WRITE setShuffle NOTIFY stateChanged)
    Q_PROPERTY(qreal volume MEMBER m_volume WRITE setVolume NOTIFY stateChanged)
    Q_PROPERTY(bool canGoNext MEMBER m_canNext WRITE setCanGoNext NOTIFY stateChanged)
    Q_PROPERTY(bool canGoPrevious MEMBER m_canPrevious WRITE setCanGoPrevious NOTIFY stateChanged)
    Q_PROPERTY(bool canSeek MEMBER m_canSeek WRITE setCanSeek NOTIFY stateChanged)
    // the item that plays (see Library), or an empty map
    Q_PROPERTY(QVariantMap track MEMBER m_track WRITE setTrack NOTIFY stateChanged)
    // length when known only once playing (ms)
    Q_PROPERTY(qint64 length MEMBER m_length WRITE setLength NOTIFY stateChanged)
    // read by the bus when asked (no signal, as MPRIS wants)
    Q_PROPERTY(qint64 position MEMBER m_position)
    Q_PROPERTY(bool registered READ registered CONSTANT)
    Q_PROPERTY(QString serviceName READ serviceName CONSTANT)

public:
    explicit Mpris(QObject *parent = nullptr);

    void setPlaybackStatus(const QString &s);
    void setLoopStatus(const QString &s);
    void setShuffle(bool on);
    void setVolume(qreal v);
    void setCanGoNext(bool on);
    void setCanGoPrevious(bool on);
    void setCanSeek(bool on);
    void setTrack(const QVariantMap &track);
    void setLength(qint64 ms);
    bool registered() const { return m_registered; }
    QString serviceName() const;

    // after a jump (not during normal playback)
    Q_INVOKABLE void seeked(qint64 ms);
    // keeps the newest `keep` covers in the cache folder, removes the rest; what is left
    Q_INVOKABLE static int pruneCovers(const QString &dir, int keep);

    // for the adaptors
    QString status() const { return m_status; }
    QString loop() const { return m_loop; }
    bool shuffleOn() const { return m_shuffle; }
    qreal vol() const { return m_volume; }
    qint64 positionUs() const { return m_position * 1000; }
    bool canNext() const { return m_canNext; }
    bool canPrevious() const { return m_canPrevious; }
    bool canPlay() const { return !m_track.isEmpty(); }
    bool canSeekNow() const { return m_canSeek && !m_track.isEmpty(); }
    QVariantMap metadata() const;
    QDBusObjectPath trackId() const;

Q_SIGNALS:
    void stateChanged();
    // from the bus
    void raiseRequested();
    void quitRequested();
    void playRequested();
    void pauseRequested();
    void playPauseRequested();
    void stopRequested();
    void nextRequested();
    void previousRequested();
    void seekRequested(qint64 offsetMs);
    void setPositionRequested(qint64 ms);
    void openUriRequested(const QString &uri);
    void volumeRequested(qreal volume);
    void shuffleRequested(bool on);
    void loopRequested(const QString &status);
    // to the adaptor (D-Bus signal)
    void seekedSignal(qlonglong us);

private:
    void notify(const QString &interface, const QVariantMap &changed);
    void notifyPlayer();
    // the cover as a file for MPRIS (m_artCache), written when new
    void updateArt();

    QString m_status = QStringLiteral("Stopped");
    QString m_loop = QStringLiteral("None");
    bool m_shuffle = false;
    qreal m_volume = 1;
    bool m_canNext = false;
    bool m_canPrevious = false;
    bool m_canSeek = true;
    QVariantMap m_track;
    qint64 m_length = 0;
    qint64 m_position = 0;
    int m_trackNumber = 0;
    bool m_registered = false;
    QVariantMap m_lastSent;
    QString m_artCache; // file:// URL of the cover, "" while it is written or without one
    QString m_artFor; // the music file it belongs to
};

class MprisRootAdaptor : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ canQuit)
    Q_PROPERTY(bool CanRaise READ canRaise)
    Q_PROPERTY(bool HasTrackList READ hasTrackList)
    Q_PROPERTY(QString Identity READ identity)
    Q_PROPERTY(QString DesktopEntry READ desktopEntry)
    Q_PROPERTY(QStringList SupportedUriSchemes READ uriSchemes)
    Q_PROPERTY(QStringList SupportedMimeTypes READ mimeTypes)

public:
    explicit MprisRootAdaptor(Mpris *parent);
    bool canQuit() const { return true; }
    bool canRaise() const { return true; }
    bool hasTrackList() const { return false; }
    QString identity() const;
    QString desktopEntry() const;
    QStringList uriSchemes() const;
    QStringList mimeTypes() const;

public Q_SLOTS:
    void Raise();
    void Quit();

private:
    Mpris *m_mpris;
};

class MprisPlayerAdaptor : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ playbackStatus)
    Q_PROPERTY(QString LoopStatus READ loopStatus WRITE setLoopStatus)
    Q_PROPERTY(double Rate READ rate WRITE setRate)
    Q_PROPERTY(bool Shuffle READ shuffle WRITE setShuffle)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(qlonglong Position READ position)
    Q_PROPERTY(double MinimumRate READ rate)
    Q_PROPERTY(double MaximumRate READ rate)
    Q_PROPERTY(bool CanGoNext READ canGoNext)
    Q_PROPERTY(bool CanGoPrevious READ canGoPrevious)
    Q_PROPERTY(bool CanPlay READ canPlay)
    Q_PROPERTY(bool CanPause READ canPlay)
    Q_PROPERTY(bool CanSeek READ canSeek)
    Q_PROPERTY(bool CanControl READ canControl)

public:
    explicit MprisPlayerAdaptor(Mpris *parent);
    QString playbackStatus() const { return m_mpris->status(); }
    QString loopStatus() const { return m_mpris->loop(); }
    void setLoopStatus(const QString &s) { Q_EMIT m_mpris->loopRequested(s); }
    double rate() const { return 1.0; }
    void setRate(double) { }
    bool shuffle() const { return m_mpris->shuffleOn(); }
    void setShuffle(bool on) { Q_EMIT m_mpris->shuffleRequested(on); }
    QVariantMap metadata() const { return m_mpris->metadata(); }
    double volume() const { return m_mpris->vol(); }
    void setVolume(double v) { Q_EMIT m_mpris->volumeRequested(std::clamp(v, 0.0, 1.0)); }
    qlonglong position() const { return m_mpris->positionUs(); }
    bool canGoNext() const { return m_mpris->canNext(); }
    bool canGoPrevious() const { return m_mpris->canPrevious(); }
    bool canPlay() const { return m_mpris->canPlay(); }
    bool canSeek() const { return m_mpris->canSeekNow(); }
    bool canControl() const { return true; }

public Q_SLOTS:
    void Next() { Q_EMIT m_mpris->nextRequested(); }
    void Previous() { Q_EMIT m_mpris->previousRequested(); }
    void Pause() { Q_EMIT m_mpris->pauseRequested(); }
    void PlayPause() { Q_EMIT m_mpris->playPauseRequested(); }
    void Stop() { Q_EMIT m_mpris->stopRequested(); }
    void Play() { Q_EMIT m_mpris->playRequested(); }
    void Seek(qlonglong offsetUs) { Q_EMIT m_mpris->seekRequested(offsetUs / 1000); }
    void SetPosition(const QDBusObjectPath &trackId, qlonglong us);
    void OpenUri(const QString &uri) { Q_EMIT m_mpris->openUriRequested(uri); }

Q_SIGNALS:
    void Seeked(qlonglong Position);

private:
    Mpris *m_mpris;
};
