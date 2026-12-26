/*
    The recorder's settings (rebreeze-recorderrc, [General]): the
    microphone, the format and its quality, the folder, skipping silence,
    evening out the volume, the playback speed and the own title bar.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KSharedConfig>

#include <QObject>
#include <QVariant>

class QWindow;

class Config : public QObject
{
    Q_OBJECT
    // the microphone's id (QAudioDevice::id); empty: the system's default
    Q_PROPERTY(QString device READ device WRITE setDevice NOTIFY changed)
    // "opus", "flac", "wav" or "mp3"
    Q_PROPERTY(QString format READ format WRITE setFormat NOTIFY changed)
    // 0 small files … 3 best sound (lossy formats only)
    Q_PROPERTY(int quality READ quality WRITE setQuality NOTIFY changed)
    // where recordings go; by default ~/Recordings, or the music folder's
    // "Recordings" when the home folder has none
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY changed)
    Q_PROPERTY(QString defaultFolder READ defaultFolder CONSTANT)
    // pause by itself while it is quiet
    Q_PROPERTY(bool skipSilence READ skipSilence WRITE setSkipSilence NOTIFY changed)
    // quiet and loud parts brought to a similar level after recording
    Q_PROPERTY(bool autoGain READ autoGain WRITE setAutoGain NOTIFY changed)
    Q_PROPERTY(qreal playbackRate READ playbackRate WRITE setPlaybackRate NOTIFY changed)
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY changed)

public:
    explicit Config(QObject *parent = nullptr);
    static Config *instance();

    QString device() const;
    void setDevice(const QString &v);
    QString format() const;
    void setFormat(const QString &v);
    int quality() const;
    void setQuality(int v);
    QString folder() const;
    void setFolder(const QString &v);
    QString defaultFolder() const;
    bool skipSilence() const;
    void setSkipSilence(bool v);
    bool autoGain() const;
    void setAutoGain(bool v);
    qreal playbackRate() const;
    void setPlaybackRate(qreal v);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool v);

    // the bit rate of a lossy format at the chosen quality, in bit/s
    Q_INVOKABLE int bitRate(const QString &format, int quality) const;
    static QString extension(const QString &format);
    // drops the platform window, so it is made anew with the other frame
    Q_INVOKABLE void releaseWindow(QWindow *window);
    Q_INVOKABLE void reload();

Q_SIGNALS:
    void changed();

private:
    template<typename T>
    T read(const char *key, const T &def) const;
    template<typename T>
    void write(const char *key, const T &value);

    KSharedConfigPtr m_config;
    static Config *s_instance;
};

#ifdef REBREEZE_TEST_HOOKS
// development only (test build): pictures, keys and files for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    Q_INVOKABLE void press(QWindow *window, int key, int modifiers, const QString &text);
    Q_INVOKABLE QString readConfig(const QString &group, const QString &key) const;
    Q_INVOKABLE bool exists(const QString &path) const;
    Q_INVOKABLE QStringList list(const QString &folder) const;
    // the length of a sound file in ms, measured by ffprobe (-1: unknown)
    Q_INVOKABLE qint64 probe(const QString &path) const;
    // codec name of the first audio stream (ffprobe)
    Q_INVOKABLE QString codec(const QString &path) const;
    // a command run to its end; its output
    Q_INVOKABLE QString run(const QString &program, const QStringList &args) const;
    // the loudest sample in dB (ffmpeg volumedetect; -91: silent or unknown)
    Q_INVOKABLE qreal maxVolume(const QString &path) const;
    Q_INVOKABLE bool writeFile(const QString &path, const QString &text) const;
};
#endif
