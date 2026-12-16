/*
    The one source of time for the whole app: the wall clock (alarms,
    world clock), a steady clock (timers, stopwatch) and the local time
    zone. In the tests it is a fake clock that only moves when told to
    (setNow, advance), in a time zone of the test's choice.

    It ticks once a second (tick) and says when the wall clock jumped
    (jumped): the computer woke up, the time or the time zone was set, or
    the fake clock was moved.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QObject>
#include <QTimeZone>
#include <QTimer>

class ClockSource : public QObject
{
    Q_OBJECT
    // the wall clock in ms since 1970, updated each tick (for bindings)
    Q_PROPERTY(qint64 nowMs READ nowMs NOTIFY tick)
    Q_PROPERTY(bool fake READ fake CONSTANT)
    Q_PROPERTY(QString zoneId READ zoneId NOTIFY jumped)

public:
    explicit ClockSource(bool fake = false, QObject *parent = nullptr);
    static ClockSource *instance();

    bool fake() const { return m_fake; }
    qint64 nowMs() const;
    // a clock that never jumps: for durations
    qint64 steadyMs() const;
    QDateTime now() const;
    QTimeZone zone() const;
    QString zoneId() const;
    QDateTime toLocal(qint64 ms) const;

    // tests only: the fake clock
    Q_INVOKABLE void setNow(const QString &iso);
    Q_INVOKABLE void setNowMs(qint64 ms);
    Q_INVOKABLE void advance(qint64 ms);
    Q_INVOKABLE void setZone(const QString &ianaId);

public Q_SLOTS:
    // the system woke up or the clock was set: check everything again
    void notifyJumped();

Q_SIGNALS:
    void tick();
    void jumped();

private:
    void heartbeat();

    bool m_fake;
    qint64 m_fakeWall = 0;
    qint64 m_fakeSteady = 0;
    QTimeZone m_fakeZone;
    QTimer m_tick;
    qint64 m_lastWall = 0;
    qint64 m_lastSteady = 0;
    static ClockSource *s_instance;
};

// texts for times and durations
namespace Format
{
// "7 h 12 min", "12 min", "less than a minute"
QString until(qint64 ms);
// "4:59", "1:02:03"; with hundredths "1:02.34"
QString countdown(qint64 ms);
QString stopwatch(qint64 ms);
// "+1 h", "−5 h 30 min", "same time"
QString offset(int seconds);
// the time of day, 12 or 24 hours
QString time(const QDateTime &t, bool use24);
QString time(int hour, int minute, bool use24);
}
