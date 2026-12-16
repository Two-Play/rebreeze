/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "focus.h"
#include "clocksource.h"
#include "config.h"

#include <KConfigGroup>

#include <algorithm>

using namespace Qt::StringLiterals;

Focus::Focus(QObject *parent)
    : QObject(parent)
{
    const KConfigGroup g = Config::instance()->file()->group(u"Focus"_s);
    const QString p = g.readEntry("Phase", u"work"_s);
    m_phase = p == u"break" || p == u"longBreak" ? p : u"work"_s;
    m_round = std::max(1, g.readEntry("Round", 1));
    m_endsAt = g.readEntry("EndsAt", qint64(0));
    m_left = g.readEntry("Left", qint64(-1));
    m_active = g.readEntry("Active", false);
    m_ticker.setInterval(250);
    connect(&m_ticker, &QTimer::timeout, this, &Focus::check);
    connect(ClockSource::instance(), &ClockSource::jumped, this, &Focus::check);
    // other lengths in the settings: a phase that has not started takes them
    connect(Config::instance(), &Config::changed, this, &Focus::changed);
    if (m_endsAt > 0) m_ticker.start();
    check();
}

qint64 Focus::lengthOf(const QString &phase) const
{
    const Config *c = Config::instance();
    const int minutes = phase == u"break" ? c->focusBreak() : phase == u"longBreak" ? c->focusLongBreak() : c->focusWork();
    return qint64(minutes) * 60000;
}

qint64 Focus::total() const
{
    return std::max(lengthOf(m_phase), m_left);
}

qint64 Focus::remaining() const
{
    if (m_endsAt > 0) return std::max<qint64>(0, m_endsAt - ClockSource::instance()->nowMs());
    return m_left >= 0 ? m_left : lengthOf(m_phase);
}

QString Focus::remainingText() const
{
    return Format::countdown(remaining());
}

int Focus::doneToday() const
{
    const KConfigGroup g = Config::instance()->file()->group(u"Focus"_s);
    return g.readEntry("Day", QDate()) == ClockSource::instance()->now().date() ? g.readEntry("Done", 0) : 0;
}

void Focus::start()
{
    if (running()) return;
    m_endsAt = ClockSource::instance()->nowMs() + remaining();
    m_left = -1;
    m_active = true;
    m_ticker.start();
    save();
    Q_EMIT changed();
    Q_EMIT ticked();
}

void Focus::pause()
{
    if (!running()) return;
    m_left = remaining();
    m_endsAt = 0;
    m_ticker.stop();
    save();
    Q_EMIT changed();
    Q_EMIT ticked();
}

void Focus::toggle()
{
    if (running()) pause();
    else start();
}

void Focus::skip()
{
    advance(false);
}

void Focus::reset()
{
    m_phase = u"work"_s;
    m_round = 1;
    m_endsAt = 0;
    m_left = -1;
    m_active = false;
    m_ticker.stop();
    save();
    Q_EMIT changed();
    Q_EMIT ticked();
}

void Focus::check()
{
    if (m_endsAt > 0 && m_endsAt <= ClockSource::instance()->nowMs()) {
        const QString ended = m_phase;
        advance(true);
        Q_EMIT phaseEnded(ended, m_phase);
        return;
    }
    Q_EMIT ticked();
}

void Focus::advance(bool counted)
{
    const int rounds = Config::instance()->focusRounds();
    if (m_phase == u"work") {
        if (counted) {
            KConfigGroup g = Config::instance()->file()->group(u"Focus"_s);
            g.writeEntry("Done", doneToday() + 1);
            g.writeEntry("Day", ClockSource::instance()->now().date());
        }
        m_phase = m_round >= rounds ? u"longBreak"_s : u"break"_s;
    } else {
        m_round = m_phase == u"longBreak" ? 1 : m_round + 1;
        m_phase = u"work"_s;
    }
    // the next phase waits for a start
    m_endsAt = 0;
    m_left = -1;
    m_ticker.stop();
    save();
    Q_EMIT changed();
    Q_EMIT ticked();
}

void Focus::save()
{
    KConfigGroup g = Config::instance()->file()->group(u"Focus"_s);
    g.writeEntry("Phase", m_phase);
    g.writeEntry("Round", m_round);
    g.writeEntry("EndsAt", m_endsAt);
    g.writeEntry("Left", m_left);
    g.writeEntry("Active", m_active);
    Config::instance()->file()->sync();
}
