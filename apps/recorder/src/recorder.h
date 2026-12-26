/*
    One recording at a time: where it goes, its markers, skipping
    silence, what happens when it ends (evening out the volume, its
    waveform and markers kept beside it), and the tray.

    The sound itself is recorded by QtMultimedia from QML (CaptureSession,
    AudioInput, MediaRecorder: Main.qml); this object asks it to start,
    pause, resume and stop (requested…) and hears back (started, paused,
    finished). The tray, a second start (--toggle) and silence ask the
    same way.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QUrl>
#include <QVariant>

class Config;
class Editor;
class KStatusNotifierItem;
class Library;
class Meter;
class QAction;
class QWindow;

class Recorder : public QObject
{
    Q_OBJECT
    // "idle", "recording", "paused", "saving"
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    Q_PROPERTY(bool active READ active NOTIFY stateChanged)
    // paused by itself because it is quiet (skip silence)
    Q_PROPERTY(bool quietPause READ quietPause NOTIFY stateChanged)
    // the length so far (ms), as QtMultimedia counts it
    Q_PROPERTY(qint64 elapsed READ elapsed WRITE setElapsed NOTIFY elapsedChanged)
    Q_PROPERTY(QVariantList markers READ markers NOTIFY markersChanged)
    // where the recording that runs is written
    Q_PROPERTY(QString path READ path NOTIFY stateChanged)
    // the last recording saved
    Q_PROPERTY(QString lastSaved READ lastSaved NOTIFY saved)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    // the tray icon shows (a recording runs)
    Q_PROPERTY(bool trayShown READ trayShown NOTIFY stateChanged)
    // the window was closed while recording: the app stays in the tray
    Q_PROPERTY(bool hidden READ hidden WRITE setHidden NOTIFY hiddenChanged)

public:
    Recorder(Config *config, Meter *meter, Library *library, Editor *editor, QObject *parent = nullptr);
    ~Recorder() override;

    QString state() const { return m_state; }
    bool active() const { return m_state != u"idle"; }
    bool quietPause() const { return m_quietPause; }
    qint64 elapsed() const { return m_elapsed; }
    void setElapsed(qint64 v);
    QVariantList markers() const;
    QString path() const { return m_path; }
    QString lastSaved() const { return m_lastSaved; }
    QString error() const { return m_error; }
    bool trayShown() const { return m_tray != nullptr; }
    bool hidden() const { return m_hidden; }
    void setHidden(bool v);

    // a new file in the folder ("Recording 2026-12-22 14-03-05.ogg"); empty if
    // the folder cannot be made
    Q_INVOKABLE QString newPath();

    // asked by the window, the tray, a second start or silence
    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void toggle();
    Q_INVOKABLE void mark();

    // QtMultimedia's answers (Main.qml)
    Q_INVOKABLE void recordingStarted(const QString &path);
    Q_INVOKABLE void recordingPaused(bool paused);
    Q_INVOKABLE void recordingFinished(const QString &path, qint64 duration);
    Q_INVOKABLE void recordingFailed(const QString &error);
    Q_INVOKABLE void clearError();

Q_SIGNALS:
    void stateChanged();
    void elapsedChanged();
    void markersChanged();
    void errorChanged();
    void hiddenChanged();
    void saved(const QString &path);
    // to Main.qml: drive the MediaRecorder
    void startRequested(const QString &path);
    void stopRequested();
    void pauseRequested();
    void resumeRequested();
    void showRequested();

private:
    void setState(const QString &s);
    void silenceChanged();
    void updateTray();
    void done(const QString &path);
    void notify(const QString &summary, const QString &body);

    Config *m_config;
    Meter *m_meter;
    Library *m_library;
    Editor *m_editor;
    QString m_state = QStringLiteral("idle");
    bool m_quietPause = false;
    bool m_userPaused = false;
    qint64 m_elapsed = 0;
    QList<qint64> m_markers;
    QString m_path;
    QString m_lastSaved;
    QString m_error;
    bool m_hidden = false;
    KStatusNotifierItem *m_tray = nullptr;
    QAction *m_pauseAction = nullptr;
};

// on the session bus as org.kde.rebreeze.recorder /Recorder: a second start
// brings the window up, or starts and stops a recording (--toggle)
class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Recorder")
public:
    explicit Instance(Recorder *recorder, QObject *parent = nullptr)
        : QObject(parent)
        , m_recorder(recorder)
    {
    }
public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &token);
    Q_SCRIPTABLE void toggle();
Q_SIGNALS:
    void activateRequested();

private:
    Recorder *m_recorder;
};

// the window's colours and bringing it up
class System : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void activate(QWindow *window);
    // a microphone's id (QAudioDevice::id) as text
    Q_INVOKABLE QString idText(const QByteArray &id) const { return QString::fromUtf8(id); }
    Q_INVOKABLE QUrl fileUrl(const QString &path) const;
    Q_INVOKABLE QString localPath(const QUrl &url) const { return url.isLocalFile() ? url.toLocalFile() : url.toString(); }
    Q_INVOKABLE void copyText(const QString &text);
    // a folder chosen in a dialog, as a path
    Q_INVOKABLE QString folderOf(const QUrl &url) const { return url.toLocalFile(); }
};
