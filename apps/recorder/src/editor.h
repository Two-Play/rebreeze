/*
    Simple edits and the transcript, both by programs on the computer:

    - trimming the start and end, cutting out a section, evening out the
      volume: ffmpeg. The recording is decoded, the part kept and encoded
      again in its own format (lossless formats stay lossless, Opus and
      MP3 at a high bit rate). Markers and the waveform move along. A copy
      ("Name (edited)") or, when confirmed, the recording itself.
    - a transcript: whisper.cpp (whisper-cli) with a model on this
      computer, offline. Nothing leaves the computer; without the program
      and a model the feature is hidden.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QStringList>

#include <functional>

class Library;
class QProcess;
class QTemporaryDir;

class Editor : public QObject
{
    Q_OBJECT
    // ffmpeg was found: trimming, cutting, evening out the volume
    Q_PROPERTY(bool canEdit READ canEdit CONSTANT)
    // whisper.cpp and a model were found
    Q_PROPERTY(bool canTranscribe READ canTranscribe CONSTANT)
    // the model's file name (ggml-base.bin)
    Q_PROPERTY(QString model READ model CONSTANT)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    // what runs: "edit", "transcribe", "evenOut"
    Q_PROPERTY(QString task READ task NOTIFY busyChanged)
    Q_PROPERTY(QString busyPath READ busyPath NOTIFY busyChanged)

public:
    explicit Editor(Library *library, QObject *parent = nullptr);
    ~Editor() override;

    bool canEdit() const { return !m_ffmpeg.isEmpty(); }
    bool canTranscribe() const { return !m_whisper.isEmpty() && !m_model.isEmpty() && canEdit(); }
    QString model() const;
    bool busy() const { return m_process != nullptr; }
    QString task() const { return m_task; }
    QString busyPath() const { return m_busyPath; }

    // keeps [start, end] (ms)
    Q_INVOKABLE bool trim(const QString &path, qint64 start, qint64 end, bool overwrite);
    // removes [start, end] (ms)
    Q_INVOKABLE bool cut(const QString &path, qint64 start, qint64 end, bool overwrite);
    Q_INVOKABLE bool transcribe(const QString &path);
    Q_INVOKABLE void cancel();
    // quiet and loud parts to a similar level, in place (after recording)
    bool evenOut(const QString &path, std::function<void(bool)> done);

    // the name of the copy an edit makes
    Q_INVOKABLE QString copyPath(const QString &path) const;

    // markers and waveform after an edit (ms; one peak per 50 ms)
    static QList<qint64> trimMarkers(const QList<qint64> &markers, qint64 start, qint64 end);
    static QList<qint64> cutMarkers(const QList<qint64> &markers, qint64 start, qint64 end);
    static QByteArray trimPeaks(const QByteArray &peaks, qint64 start, qint64 end);
    static QByteArray cutPeaks(const QByteArray &peaks, qint64 start, qint64 end);
    // ffmpeg's encoder for a file's extension
    static QStringList encoderArgs(const QString &suffix);

Q_SIGNALS:
    void busyChanged();
    // source, the result (empty on failure), an error
    void edited(const QString &source, const QString &result, const QString &error);
    void transcribed(const QString &path, const QString &error);

private:
    bool runEdit(const QString &path, qint64 start, qint64 end, bool overwrite, bool cut);
    void finish();
    // the length of a sound file in ms (-1: unknown), measured by ffprobe
    void probe(const QString &path, std::function<void(qint64)> done);

    Library *m_library;
    QString m_ffmpeg;
    QString m_whisper;
    QString m_model;
    QProcess *m_process = nullptr;
    QString m_task;
    QString m_busyPath;
    QTemporaryDir *m_temp = nullptr;
};
