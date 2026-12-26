/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "clocksource.h"

#include <time.h>

#include <KLocalizedString>

#include <QDBusConnection>
#include <QElapsedTimer>
#include <QLocale>

#include <cstdlib>

using namespace Qt::StringLiterals;

ClockSource *ClockSource::s_instance = nullptr;

namespace
{
qint64 steadyNow()
{
    // CLOCK_BOOTTIME goes on while the computer sleeps (CLOCK_MONOTONIC stands still)
    static const qint64 start = [] {
        timespec ts;
        clock_gettime(CLOCK_BOOTTIME, &ts);
        return qint64(ts.tv_sec) * 1000 + ts.tv_nsec / 1000000;
    }();
    timespec ts;
    clock_gettime(CLOCK_BOOTTIME, &ts);
    return qint64(ts.tv_sec) * 1000 + ts.tv_nsec / 1000000 - start;
}
}

ClockSource::ClockSource(bool fake, QObject *parent)
    : QObject(parent)
    , m_fake(fake)
{
    s_instance = this;
    if (m_fake) {
        // a fixed start: Monday, 7 December 2026, 06:00 in Berlin
        m_fakeZone = QTimeZone("Europe/Berlin");
        m_fakeWall = QDateTime(QDate(2026, 12, 7), QTime(6, 0), m_fakeZone).toMSecsSinceEpoch();
        m_fakeSteady = 1000000;
    }
    m_lastWall = nowMs();
    m_lastSteady = steadyMs();
    m_tick.setInterval(1000);
    connect(&m_tick, &QTimer::timeout, this, &ClockSource::heartbeat);
    m_tick.start();

    // waking up from sleep: logind says so
    if (!m_fake) {
        QDBusConnection::systemBus().connect(u"org.freedesktop.login1"_s, u"/org/freedesktop/login1"_s, u"org.freedesktop.login1.Manager"_s,
                                             u"PrepareForSleep"_s, this, SLOT(notifyJumped()));
    }
}

ClockSource *ClockSource::instance()
{
    if (!s_instance) new ClockSource(false);
    return s_instance;
}

qint64 ClockSource::nowMs() const
{
    return m_fake ? m_fakeWall : QDateTime::currentMSecsSinceEpoch();
}

qint64 ClockSource::steadyMs() const
{
    return m_fake ? m_fakeSteady : steadyNow();
}

QTimeZone ClockSource::zone() const
{
    return m_fake ? m_fakeZone : QTimeZone::systemTimeZone();
}

QString ClockSource::zoneId() const
{
    return QString::fromUtf8(zone().id());
}

QDateTime ClockSource::now() const
{
    return toLocal(nowMs());
}

QDateTime ClockSource::toLocal(qint64 ms) const
{
    return QDateTime::fromMSecsSinceEpoch(ms, zone());
}

void ClockSource::setNow(const QString &iso)
{
    // a local time in the clock's zone: "2026-03-29T01:59"
    QDateTime t = QDateTime::fromString(iso, Qt::ISODate);
    if (!t.isValid()) return;
    t = QDateTime(t.date(), t.time(), zone());
    setNowMs(t.toMSecsSinceEpoch());
}

void ClockSource::setNowMs(qint64 ms)
{
    if (!m_fake) return;
    m_fakeWall = ms;
    m_lastWall = ms;
    Q_EMIT jumped();
    Q_EMIT tick();
}

void ClockSource::advance(qint64 ms)
{
    if (!m_fake) return;
    m_fakeWall += ms;
    m_fakeSteady += ms;
    m_lastWall = m_fakeWall;
    m_lastSteady = m_fakeSteady;
    Q_EMIT jumped();
    Q_EMIT tick();
}

void ClockSource::setZone(const QString &ianaId)
{
    if (!m_fake) return;
    const QTimeZone z(ianaId.toUtf8());
    if (!z.isValid()) return;
    m_fakeZone = z;
    Q_EMIT jumped();
    Q_EMIT tick();
}

void ClockSource::notifyJumped()
{
    m_lastWall = nowMs();
    m_lastSteady = steadyMs();
    Q_EMIT jumped();
    Q_EMIT tick();
}

void ClockSource::heartbeat()
{
    // the wall clock moved by more than the steady one: sleep, or the
    // time was set (the steady clock stands still during sleep)
    const qint64 wall = nowMs(), steady = steadyMs();
    const qint64 drift = (wall - m_lastWall) - (steady - m_lastSteady);
    m_lastWall = wall;
    m_lastSteady = steady;
    if (!m_fake && std::llabs(drift) > 3000) Q_EMIT jumped();
    Q_EMIT tick();
}

// ---- texts ----------------------------------------------------------------------

QString Format::until(qint64 ms)
{
    if (ms < 60000) return i18n("less than a minute");
    // whole minutes, rounded up: 7 h 11 min 20 s rings "in 7 h 12 min"
    const qint64 minutes = (ms + 59999) / 60000;
    const qint64 days = minutes / (24 * 60), hours = (minutes / 60) % 24, mins = minutes % 60;
    QStringList parts;
    if (days > 0) parts << i18ncp("duration", "%1 day", "%1 days", days);
    if (hours > 0) parts << i18nc("duration in hours", "%1 h", hours);
    if (mins > 0 && days == 0) parts << i18nc("duration in minutes", "%1 min", mins);
    return parts.join(u' ');
}

QString Format::countdown(qint64 ms)
{
    // a countdown shows a second as long as part of it is left
    const qint64 s = ms <= 0 ? 0 : (ms + 999) / 1000;
    const qint64 h = s / 3600, m = (s / 60) % 60, sec = s % 60;
    if (h > 0) return u"%1:%2:%3"_s.arg(h).arg(m, 2, 10, u'0').arg(sec, 2, 10, u'0');
    return u"%1:%2"_s.arg(m).arg(sec, 2, 10, u'0');
}

QString Format::stopwatch(qint64 ms)
{
    if (ms < 0) ms = 0;
    const qint64 cs = (ms / 10) % 100, s = (ms / 1000) % 60, m = (ms / 60000) % 60, h = ms / 3600000;
    const QString frac = QLocale().decimalPoint() + u"%1"_s.arg(cs, 2, 10, u'0');
    if (h > 0) return u"%1:%2:%3"_s.arg(h).arg(m, 2, 10, u'0').arg(s, 2, 10, u'0') + frac;
    return u"%1:%2"_s.arg(m, 2, 10, u'0').arg(s, 2, 10, u'0') + frac;
}

QString Format::offset(int seconds)
{
    if (seconds == 0) return i18nc("time difference", "same time");
    const int a = std::abs(seconds) / 60;
    const int h = a / 60, m = a % 60;
    QString text;
    if (h > 0 && m > 0) text = i18nc("time difference: hours and minutes", "%1 h %2 min", h, m);
    else if (h > 0) text = i18nc("time difference in hours", "%1 h", h);
    else text = i18nc("time difference in minutes", "%1 min", m);
    return (seconds > 0 ? u"+"_s : u"−"_s) + text;
}

QString Format::time(const QDateTime &t, bool use24)
{
    return QLocale().toString(t.time(), use24 ? u"HH:mm"_s : u"h:mm AP"_s);
}

QString Format::time(int hour, int minute, bool use24)
{
    return QLocale().toString(QTime(hour, minute), use24 ? u"HH:mm"_s : u"h:mm AP"_s);
}
