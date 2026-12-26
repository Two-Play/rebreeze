/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "meter.h"

#include <QProcess>
#include <QStandardPaths>

#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

namespace
{
constexpr int kSamplesPerBin = Meter::kRate * Meter::kBinMs / 1000;
// quieter than this for this long is silence; louder than the other is sound again
constexpr qreal kQuietDb = -42;
constexpr qreal kSoundDb = -36;
constexpr int kQuietAfterMs = 1500;
}

Meter::Meter(QObject *parent)
    : QObject(parent)
    , m_program(QStandardPaths::findExecutable(u"pw-record"_s))
{
}

Meter::~Meter()
{
    stop();
}

void Meter::start(const QString &device)
{
    stop();
    if (m_program.isEmpty()) return;
    m_process = new QProcess(this);
    QStringList args{u"--rate"_s, QString::number(kRate), u"--channels"_s, u"1"_s, u"--format"_s, u"s16"_s, u"--latency"_s, u"50ms"_s,
                     u"-P"_s, u"{ node.description = \"Level meter\" media.role = \"Production\" }"_s};
    if (!device.isEmpty()) args << u"--target"_s << device;
    args << u"--raw"_s << u"-"_s;
    connect(m_process, &QProcess::readyReadStandardOutput, this, &Meter::readSamples);
    connect(m_process, &QProcess::finished, this, [this] {
        if (!m_process) return;
        m_process->deleteLater();
        m_process = nullptr;
        Q_EMIT runningChanged();
    });
    m_process->setProcessChannelMode(QProcess::SeparateChannels);
    m_process->setStandardErrorFile(QProcess::nullDevice());
    m_process->start(m_program, args, QIODevice::ReadOnly);
    m_pending.clear();
    m_recent.clear();
    m_quietMs = 0;
    Q_EMIT runningChanged();
}

void Meter::stop()
{
    if (m_process) {
        QProcess *p = m_process;
        m_process = nullptr;
        p->disconnect(this);
        p->terminate();
        if (!p->waitForFinished(500)) p->kill();
        p->deleteLater();
        Q_EMIT runningChanged();
    }
    m_level = 0;
    m_db = -90;
    if (m_silent) {
        m_silent = false;
        Q_EMIT silentChanged();
    }
    Q_EMIT levelChanged();
}

QByteArray Meter::takePeaks()
{
    QByteArray out;
    out.swap(m_take);
    return out;
}

uchar Meter::peakOf(const qint16 *samples, int count, qreal *db)
{
    int peak = 0;
    for (int i = 0; i < count; ++i) peak = std::max(peak, std::abs(int(samples[i])));
    const qreal amp = peak / 32768.0;
    if (db) *db = amp > 0 ? 20.0 * std::log10(amp) : -90.0;
    // the waveform draws the square root: quiet speech stays visible
    return uchar(std::clamp(int(std::lround(std::sqrt(amp) * 255.0)), 0, 255));
}

void Meter::readSamples()
{
    if (!m_process) return;
    m_pending += m_process->readAllStandardOutput();
    const int binBytes = kSamplesPerBin * 2;
    int offset = 0;
    bool any = false;
    while (m_pending.size() - offset >= binBytes) {
        qreal db = -90;
        const uchar peak = peakOf(reinterpret_cast<const qint16 *>(m_pending.constData() + offset), kSamplesPerBin, &db);
        addBin(peak, db);
        offset += binBytes;
        any = true;
    }
    m_pending.remove(0, offset);
    if (any) Q_EMIT levelChanged();
}

void Meter::addBin(uchar peak, qreal db)
{
    m_db = db;
    m_level = std::clamp((db + 60.0) / 60.0, 0.0, 1.0);
    if (m_capturing) {
        m_take.append(char(peak));
        m_recent.append(char(peak));
        if (m_recent.size() > kRecent) m_recent.remove(0, m_recent.size() - kRecent);
    }
    // silence: quiet for a moment; sound: at once
    if (db < kQuietDb) {
        m_quietMs += kBinMs;
        if (!m_silent && m_quietMs >= kQuietAfterMs) {
            m_silent = true;
            Q_EMIT silentChanged();
        }
    } else if (db > kSoundDb) {
        m_quietMs = 0;
        if (m_silent) {
            m_silent = false;
            Q_EMIT silentChanged();
        }
    }
}
