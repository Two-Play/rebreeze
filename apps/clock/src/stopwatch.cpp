/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "stopwatch.h"
#include "clocksource.h"

#include <KLocalizedString>

#include <algorithm>

using namespace Qt::StringLiterals;

Stopwatch::Stopwatch(QObject *parent)
    : QObject(parent)
{
}

qint64 Stopwatch::elapsed() const
{
    return m_stored + (m_running ? ClockSource::instance()->steadyMs() - m_since : 0);
}

qint64 Stopwatch::currentLap() const
{
    return elapsed() - (m_splits.isEmpty() ? 0 : m_splits.constLast());
}

QString Stopwatch::text(qint64 ms) const
{
    return Format::stopwatch(ms);
}

void Stopwatch::start()
{
    if (m_running) return;
    m_since = ClockSource::instance()->steadyMs();
    m_running = true;
    Q_EMIT changed();
}

void Stopwatch::stop()
{
    if (!m_running) return;
    m_stored = elapsed();
    m_running = false;
    Q_EMIT changed();
}

void Stopwatch::toggle()
{
    if (m_running) stop();
    else start();
}

void Stopwatch::lap()
{
    if (!started()) return;
    m_splits << elapsed();
    Q_EMIT changed();
}

void Stopwatch::reset()
{
    m_running = false;
    m_stored = 0;
    m_splits.clear();
    Q_EMIT changed();
}

QVariantList Stopwatch::laps() const
{
    QList<qint64> lapTimes;
    for (int i = 0; i < m_splits.size(); ++i) lapTimes << m_splits.at(i) - (i > 0 ? m_splits.at(i - 1) : 0);
    qint64 best = -1, worst = -1;
    // marked once there are two laps that differ
    if (lapTimes.size() >= 2) {
        best = *std::min_element(lapTimes.cbegin(), lapTimes.cend());
        worst = *std::max_element(lapTimes.cbegin(), lapTimes.cend());
        if (best == worst) best = worst = -1;
    }
    QVariantList out;
    for (int i = int(lapTimes.size()) - 1; i >= 0; --i) {
        out << QVariantMap{
            {u"number"_s, i + 1},
            {u"lap"_s, lapTimes.at(i)},
            {u"split"_s, m_splits.at(i)},
            {u"lapText"_s, Format::stopwatch(lapTimes.at(i))},
            {u"splitText"_s, Format::stopwatch(m_splits.at(i))},
            {u"best"_s, lapTimes.at(i) == best},
            {u"worst"_s, lapTimes.at(i) == worst},
        };
    }
    return out;
}

QString Stopwatch::lapsText() const
{
    QStringList lines{i18n("Lap") + u'\t' + i18n("Lap time") + u'\t' + i18n("Total")};
    for (int i = 0; i < m_splits.size(); ++i) {
        const qint64 lap = m_splits.at(i) - (i > 0 ? m_splits.at(i - 1) : 0);
        lines << u"%1\t%2\t%3"_s.arg(i + 1).arg(Format::stopwatch(lap), Format::stopwatch(m_splits.at(i)));
    }
    return lines.join(u'\n') + u'\n';
}
