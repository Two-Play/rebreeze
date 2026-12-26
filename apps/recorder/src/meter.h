/*
    The level of the microphone while recording, for the live waveform,
    the level meter, skipping silence and the waveform kept with each
    recording.

    QtMultimedia's recorder (MediaRecorder, used from QML) writes the file
    but hands out no samples, so the meter listens to the same microphone
    through PipeWire (pw-record, 16 kHz mono, raw) and turns every 50 ms
    into one peak (0 … 255) and a level in dB. It runs only while a
    recording runs or pauses, never otherwise.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QObject>

class QProcess;

class Meter : public QObject
{
    Q_OBJECT
    // pw-record was found
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    // 0 … 1 (−60 dB … 0 dB of the loudest sample in the last 50 ms)
    Q_PROPERTY(qreal level READ level NOTIFY levelChanged)
    Q_PROPERTY(qreal db READ db NOTIFY levelChanged)
    // the last peaks taken (the live waveform), newest last
    Q_PROPERTY(QByteArray recent READ recent NOTIFY levelChanged)
    // quiet for longer than a moment
    Q_PROPERTY(bool silent READ silent NOTIFY silentChanged)

public:
    static constexpr int kBinMs = 50;
    static constexpr int kRate = 16000;
    static constexpr int kRecent = 240;

    explicit Meter(QObject *parent = nullptr);
    ~Meter() override;

    bool available() const { return !m_program.isEmpty(); }
    bool running() const { return m_process != nullptr; }
    qreal level() const { return m_level; }
    qreal db() const { return m_db; }
    QByteArray recent() const { return m_recent; }
    bool silent() const { return m_silent; }

    // listens to this microphone (QAudioDevice id; empty: the default)
    void start(const QString &device);
    void stop();
    // peaks are kept while capturing (recording, not paused)
    void setCapturing(bool on) { m_capturing = on; }
    // the peaks kept since the last call
    QByteArray takePeaks();

    // one peak of a block of 16-bit samples, and the level in dB
    static uchar peakOf(const qint16 *samples, int count, qreal *db = nullptr);

Q_SIGNALS:
    void runningChanged();
    void levelChanged();
    void silentChanged();

private:
    void readSamples();
    void addBin(uchar peak, qreal db);

    QString m_program;
    QProcess *m_process = nullptr;
    QByteArray m_pending;
    QByteArray m_recent;
    QByteArray m_take;
    bool m_capturing = false;
    qreal m_level = 0;
    qreal m_db = -90;
    bool m_silent = false;
    int m_quietMs = 0;
};
