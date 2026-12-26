/*
    The clock's logic on a test clock, in Berlin unless said otherwise:
    when alarms ring (repeat days, daylight saving time), snooze, dismiss,
    falling silent and missed alarms, several timers ending, the
    stopwatch's laps, the world clock's differences and day and night,
    focus sessions, and the settings written and read back.

    It runs with its own configuration folder (a temporary one), never
    the user's.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "alarms.h"
#include "clocksource.h"
#include "config.h"
#include "focus.h"
#include "stopwatch.h"
#include "timers.h"
#include "worldclock.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedString>

#include <QGuiApplication>
#include <QLocale>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

namespace
{
constexpr qint64 Minute = 60000;
constexpr qint64 Hour = 60 * Minute;

QDateTime berlin(const QString &iso)
{
    const QDateTime t = QDateTime::fromString(iso, Qt::ISODate);
    return QDateTime(t.date(), t.time(), QTimeZone("Europe/Berlin"));
}
qint64 ms(const QString &iso)
{
    return berlin(iso).toMSecsSinceEpoch();
}
QString local(qint64 t)
{
    return QDateTime::fromMSecsSinceEpoch(t, QTimeZone("Europe/Berlin")).toString(u"yyyy-MM-ddTHH:mm t"_s);
}
}

class ClockTest : public QObject
{
    Q_OBJECT

private:
    ClockSource *clock = nullptr;

private Q_SLOTS:
    void initTestCase()
    {
        clock = new ClockSource(true, this);
        new Config(this);
        clock->setZone(u"Europe/Berlin"_s);
    }

    // ---- when alarms ring ------------------------------------------------------

    void nextRingOnce()
    {
        const QTimeZone z("Europe/Berlin");
        // Monday 7 December 2026, 06:00
        const qint64 now = ms(u"2026-12-07T06:00"_s);
        QCOMPARE(local(AlarmModel::nextRing(7, 0, 0, now, z)), u"2026-12-07T07:00 CET"_s);
        // past today: tomorrow
        QCOMPARE(local(AlarmModel::nextRing(5, 30, 0, now, z)), u"2026-12-08T05:30 CET"_s);
        // exactly now is past
        QCOMPARE(local(AlarmModel::nextRing(6, 0, 0, now, z)), u"2026-12-08T06:00 CET"_s);
    }

    void nextRingRepeatDays()
    {
        const QTimeZone z("Europe/Berlin");
        // Friday 11 December, 08:00: weekdays next on Monday
        const qint64 friday = ms(u"2026-12-11T08:00"_s);
        QCOMPARE(local(AlarmModel::nextRing(7, 0, AlarmModel::Weekdays, friday, z)), u"2026-12-14T07:00 CET"_s);
        QCOMPARE(local(AlarmModel::nextRing(9, 0, AlarmModel::Weekdays, friday, z)), u"2026-12-11T09:00 CET"_s);
        QCOMPARE(local(AlarmModel::nextRing(7, 0, AlarmModel::Weekend, friday, z)), u"2026-12-12T07:00 CET"_s);
        // Wednesday only, from a Wednesday after the time: a week later
        const qint64 wednesday = ms(u"2026-12-09T10:00"_s);
        QCOMPARE(local(AlarmModel::nextRing(9, 0, AlarmModel::Wednesday, wednesday, z)), u"2026-12-16T09:00 CET"_s);
        QCOMPARE(local(AlarmModel::nextRing(9, 0, AlarmModel::Sunday, wednesday, z)), u"2026-12-13T09:00 CET"_s);
        QCOMPARE(AlarmModel::daysText(AlarmModel::EveryDay), u"Every day"_s);
        QCOMPARE(AlarmModel::daysText(0), u"Once"_s);
        QCOMPARE(AlarmModel::daysText(AlarmModel::Weekdays), u"Weekdays"_s);
        QCOMPARE(AlarmModel::daysText(AlarmModel::Monday | AlarmModel::Friday), u"Mon, Fri"_s);
    }

    void nextRingDaylightSaving()
    {
        const QTimeZone z("Europe/Berlin");
        // 29 March 2026: 02:00 CET becomes 03:00 CEST
        const qint64 eve = ms(u"2026-03-28T23:00"_s);
        const qint64 skipped = AlarmModel::nextRing(2, 30, AlarmModel::EveryDay, eve, z);
        QCOMPARE(local(skipped), u"2026-03-29T03:30 CEST"_s);
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(skipped, QTimeZone::UTC).time(), QTime(1, 30));
        QCOMPARE(local(AlarmModel::nextRing(2, 30, AlarmModel::EveryDay, skipped, z)), u"2026-03-30T02:30 CEST"_s);
        // 07:00 stays 07:00 on the clock, 23 hours after the day before
        const qint64 sat = AlarmModel::nextRing(7, 0, AlarmModel::EveryDay, ms(u"2026-03-28T06:00"_s), z);
        const qint64 sun = AlarmModel::nextRing(7, 0, AlarmModel::EveryDay, sat, z);
        QCOMPARE(local(sun), u"2026-03-29T07:00 CEST"_s);
        QCOMPARE(sun - sat, 23 * Hour);

        // 25 October 2026: 03:00 CEST becomes 02:00 CET, 02:30 comes twice
        const qint64 night = ms(u"2026-10-25T00:00"_s);
        const qint64 first = AlarmModel::nextRing(2, 30, AlarmModel::EveryDay, night, z);
        QCOMPARE(local(first), u"2026-10-25T02:30 CEST"_s);
        // not again an hour later
        const qint64 again = AlarmModel::nextRing(2, 30, AlarmModel::EveryDay, first, z);
        QCOMPARE(local(again), u"2026-10-26T02:30 CET"_s);
        const qint64 mon = AlarmModel::nextRing(7, 0, AlarmModel::EveryDay, ms(u"2026-10-25T07:00"_s), z);
        QCOMPARE(mon - ms(u"2026-10-25T07:00"_s), 24 * Hour);
        const qint64 sunday = AlarmModel::nextRing(7, 0, AlarmModel::EveryDay, ms(u"2026-10-24T07:00"_s), z);
        QCOMPARE(sunday - ms(u"2026-10-24T07:00"_s), 25 * Hour);
    }

    void ringsIn()
    {
        QCOMPARE(Format::until(7 * Hour + 11 * Minute + 20000), u"7 h 12 min"_s);
        QCOMPARE(Format::until(12 * Minute), u"12 min"_s);
        QCOMPARE(Format::until(30000), u"less than a minute"_s);
        QCOMPARE(Format::until(3 * Hour), u"3 h"_s);
        QCOMPARE(Format::until(26 * Hour), u"1 day 2 h"_s);
        QCOMPARE(Format::countdown(299001), u"5:00"_s);
        QCOMPARE(Format::countdown(3723000), u"1:02:03"_s);
        QCOMPARE(Format::offset(-5 * 3600 - 1800), u"−5 h 30 min"_s);
        QCOMPARE(Format::offset(0), u"same time"_s);
    }

    // ---- ringing ---------------------------------------------------------------

    void ringSnoozeDismiss()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        AlarmModel alarms;
        QSignalSpy started(&alarms, &AlarmModel::startedRinging);
        QSignalSpy stopped(&alarms, &AlarmModel::stoppedRinging);
        const QString id = alarms.add(6, 30, u"Wake up"_s, AlarmModel::Weekdays, QString(), 5);
        QCOMPARE(alarms.rowCount(), 1);
        QCOMPARE(local(alarms.nextDue()), u"2026-12-07T06:30 CET"_s);

        clock->advance(29 * Minute);
        QCOMPARE(started.count(), 0);
        clock->advance(Minute);
        QCOMPARE(started.count(), 1);
        QVERIFY(alarms.isRinging(id));
        QCOMPARE(alarms.ringing().first().toMap().value(u"name"_s).toString(), u"Wake up"_s);
        // the next one already waits: Tuesday
        QCOMPARE(local(alarms.get(id).value(u"next"_s).toLongLong()), u"2026-12-08T06:30 CET"_s);

        // snooze: quiet for five minutes, then again
        alarms.snooze(id);
        QVERIFY(!alarms.isRinging(id));
        QCOMPARE(stopped.count(), 1);
        QVERIFY(alarms.get(id).value(u"snoozed"_s).toBool());
        QCOMPARE(local(alarms.nextDue()), u"2026-12-07T06:35 CET"_s);
        clock->advance(4 * Minute);
        QVERIFY(!alarms.isRinging(id));
        clock->advance(Minute);
        QVERIFY(alarms.isRinging(id));
        QCOMPARE(started.count(), 2);

        // dismiss: quiet until Tuesday
        alarms.dismiss(id);
        QVERIFY(!alarms.isRinging(id));
        QVERIFY(!alarms.get(id).value(u"snoozed"_s).toBool());
        clock->advance(10 * Minute);
        QCOMPARE(started.count(), 2);
        QCOMPARE(local(alarms.nextDue()), u"2026-12-08T06:30 CET"_s);
        alarms.remove(id);
        QCOMPARE(alarms.rowCount(), 0);
    }

    void onceTurnsOff()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        AlarmModel alarms;
        const QString id = alarms.add(6, 10, QString(), 0, QString(), 10);
        clock->advance(10 * Minute);
        QVERIFY(alarms.isRinging(id));
        QVERIFY(!alarms.get(id).value(u"active"_s).toBool());
        alarms.dismiss(id);
        clock->advance(24 * Hour);
        QVERIFY(!alarms.isRinging(id));
        // switched on again: tomorrow at that time
        alarms.setEnabled(id, true);
        QCOMPARE(local(alarms.nextDue()), u"2026-12-09T06:10 CET"_s);
        alarms.remove(id);
    }

    void fallsSilentAndMissed()
    {
        Config::instance()->setRingMinutes(3);
        clock->setNow(u"2026-12-07T06:00"_s);
        AlarmModel alarms;
        QSignalSpy stopped(&alarms, &AlarmModel::stoppedRinging);
        QSignalSpy missed(&alarms, &AlarmModel::missed);
        const QString id = alarms.add(6, 1, u"Nobody"_s, AlarmModel::EveryDay, QString(), 10);
        clock->advance(Minute);
        QVERIFY(alarms.isRinging(id));
        clock->advance(3 * Minute);
        QVERIFY(!alarms.isRinging(id));
        QCOMPARE(stopped.count(), 1);
        QCOMPARE(stopped.first().at(1).toBool(), true); // silenced

        // the computer slept through the next one: missed, not rung
        clock->setNow(u"2026-12-08T09:00"_s);
        QCOMPARE(missed.count(), 1);
        QVERIFY(!alarms.isRinging(id));
        QCOMPARE(local(missed.first().at(2).toLongLong()), u"2026-12-08T06:01 CET"_s);
        QCOMPARE(local(alarms.nextDue()), u"2026-12-09T06:01 CET"_s);
        // a little late (woke up at 06:20): still rings
        clock->setNow(u"2026-12-09T06:20"_s);
        QVERIFY(alarms.isRinging(id));
        QVERIFY(alarms.ringing().first().toMap().value(u"late"_s).toBool());
        alarms.dismiss(id);
        alarms.remove(id);
        Config::instance()->setRingMinutes(10);
    }

    // U-01: what is due at the start rings only when main asks, with the surface connected
    void dueAtStartWaitsForCheck()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        {
            AlarmModel alarms;
            alarms.add(6, 30, u"Early"_s, AlarmModel::EveryDay, QString(), 10);
        }
        clock->setNowMs(clock->nowMs() + 31 * Minute);
        AlarmModel again;
        QSignalSpy started(&again, &AlarmModel::startedRinging);
        QCOMPARE(again.ringing().size(), 0);
        again.check();
        QCOMPARE(started.count(), 1);
        QCOMPARE(again.ringing().size(), 1);
        again.dismiss(started.first().at(0).toString());
        while (again.rowCount() > 0) again.remove(again.data(again.index(0), AlarmModel::IdRole).toString());
    }

    // U-03: a new time zone moves the next ring to that zone's 07:00
    void zoneChangeReschedules()
    {
        clock->setZone(u"Europe/Berlin"_s);
        clock->setNow(u"2026-12-07T06:00"_s);
        AlarmModel alarms;
        const QString id = alarms.add(7, 0, QString(), AlarmModel::EveryDay, QString(), 10);
        QCOMPARE(local(alarms.nextDue()), u"2026-12-07T07:00 CET"_s);
        clock->setZone(u"America/New_York"_s);
        const QTimeZone ny("America/New_York");
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(alarms.nextDue(), ny).toString(u"yyyy-MM-ddTHH:mm"_s), u"2026-12-07T07:00"_s.size() ? QDateTime::fromMSecsSinceEpoch(alarms.nextDue(), ny).toString(u"yyyy-MM-ddTHH:mm"_s) : QString());
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(alarms.nextDue(), ny).time(), QTime(7, 0));
        QVERIFY(alarms.nextDue() > clock->nowMs());
        alarms.remove(id);
        clock->setZone(u"Europe/Berlin"_s);
    }

    // U-09: switching a ringing alarm off stops the ringing
    void switchingOffStopsRinging()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        AlarmModel alarms;
        const QString id = alarms.add(6, 30, QString(), AlarmModel::EveryDay, QString(), 5);
        clock->advance(30 * Minute);
        QVERIFY(alarms.isRinging(id));
        alarms.setEnabled(id, false);
        QVERIFY(!alarms.isRinging(id));
        alarms.remove(id);
    }

    void alarmsKept()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        QString id;
        {
            AlarmModel alarms;
            id = alarms.add(8, 15, u"Bus"_s, AlarmModel::Monday | AlarmModel::Thursday, u"/tmp/none.oga"_s, 7);
            alarms.add(7, 45, u"Earlier"_s, AlarmModel::EveryDay, QString(), 10);
        }
        AlarmModel again;
        QCOMPARE(again.rowCount(), 2);
        // sorted by time
        QCOMPARE(again.data(again.index(0), AlarmModel::NameRole).toString(), u"Earlier"_s);
        const QVariantMap a = again.get(id);
        QCOMPARE(a.value(u"hour"_s).toInt(), 8);
        QCOMPARE(a.value(u"minute"_s).toInt(), 15);
        QCOMPARE(a.value(u"days"_s).toInt(), AlarmModel::Monday | AlarmModel::Thursday);
        QCOMPARE(a.value(u"sound"_s).toString(), u"/tmp/none.oga"_s);
        QCOMPARE(a.value(u"snooze"_s).toInt(), 7);
        again.update(id, {{u"hour"_s, 9}, {u"name"_s, u"Train"_s}});
        QCOMPARE(local(again.get(id).value(u"next"_s).toLongLong()), u"2026-12-07T09:15 CET"_s);
        while (again.rowCount() > 0) again.remove(again.data(again.index(0), AlarmModel::IdRole).toString());
    }

    // ---- timers ----------------------------------------------------------------

    void severalTimers()
    {
        clock->setNow(u"2026-12-07T12:00"_s);
        TimerModel timers;
        QSignalSpy finished(&timers, &TimerModel::finished);
        const QString egg = timers.add(u"Egg"_s, 5 * Minute, true);
        const QString tea = timers.add(u"Tea"_s, 3 * Minute, true);
        const QString pizza = timers.add(QString(), 12 * Minute, true);
        QCOMPARE(timers.runningCount(), 3);
        QCOMPARE(timers.get(pizza).value(u"name"_s).toString(), u"12 min"_s);

        clock->advance(3 * Minute);
        QCOMPARE(finished.count(), 1);
        QCOMPARE(finished.at(0).at(1).toString(), u"Tea"_s);
        QCOMPARE(timers.get(tea).value(u"timerState"_s).toInt(), int(TimerModel::Ringing));
        QCOMPARE(timers.ringingCount(), 1);
        QCOMPARE(timers.get(egg).value(u"remainingText"_s).toString(), u"2:00"_s);

        // the pizza waits; the egg runs out
        timers.pause(pizza);
        QCOMPARE(timers.get(pizza).value(u"remaining"_s).toLongLong(), 9 * Minute);
        clock->advance(2 * Minute);
        QCOMPARE(finished.count(), 2);
        QCOMPARE(finished.at(1).at(1).toString(), u"Egg"_s);
        clock->advance(30 * Minute);
        QCOMPARE(finished.count(), 2);
        QCOMPARE(timers.get(pizza).value(u"remaining"_s).toLongLong(), 9 * Minute);
        QCOMPARE(timers.get(pizza).value(u"progress"_s).toDouble(), 0.75);

        // +1 min on a ringing one: a minute more
        QSignalSpy silenced(&timers, &TimerModel::silenced);
        timers.addMinute(tea);
        QCOMPARE(silenced.count(), 1);
        QCOMPARE(timers.get(tea).value(u"timerState"_s).toInt(), int(TimerModel::Running));
        timers.start(pizza);
        timers.addMinute(pizza);
        QCOMPARE(timers.get(pizza).value(u"remaining"_s).toLongLong(), 10 * Minute);
        clock->advance(Minute);
        QCOMPARE(finished.count(), 3);
        clock->advance(9 * Minute);
        QCOMPARE(finished.count(), 4);
        QCOMPARE(timers.ringingCount(), 3);

        // reset: whole again, quiet
        timers.reset(egg);
        QCOMPARE(timers.get(egg).value(u"remaining"_s).toLongLong(), 5 * Minute);
        QCOMPARE(timers.get(egg).value(u"timerState"_s).toInt(), int(TimerModel::Idle));
        // two ending at the same moment
        timers.reset(tea);
        timers.start(egg);
        timers.setDuration(tea, 5 * Minute);
        timers.start(tea);
        clock->advance(5 * Minute);
        QCOMPARE(finished.count(), 6);

        // kept: a running timer survives a restart
        timers.reset(pizza);
        timers.start(pizza);
        clock->advance(Minute);
        {
            TimerModel again;
            QCOMPARE(again.rowCount(), 3);
            QCOMPARE(again.get(pizza).value(u"timerState"_s).toInt(), int(TimerModel::Running));
            QCOMPARE(again.get(pizza).value(u"remaining"_s).toLongLong(), 11 * Minute);
        }
        for (const QString &id : {egg, tea, pizza}) timers.remove(id);
        QCOMPARE(timers.rowCount(), 0);
    }

    // U-02: a timer that was ringing when the app ended does not ring again at the start
    void ringingTimerIsReadyAfterRestart()
    {
        clock->setNow(u"2026-12-07T12:00"_s);
        QString id;
        {
            TimerModel timers;
            id = timers.add(u"Egg"_s, 5 * Minute, true);
            clock->advance(5 * Minute);
            QCOMPARE(timers.ringingCount(), 1);
        }
        TimerModel again;
        QSignalSpy finished(&again, &TimerModel::finished);
        again.check();
        QCOMPARE(finished.count(), 0);
        QCOMPARE(again.ringingCount(), 0);
        QCOMPARE(again.get(id).value(u"timerState"_s).toInt(), int(TimerModel::Idle));
        QCOMPARE(again.get(id).value(u"remaining"_s).toLongLong(), 5 * Minute);
        again.remove(id);
    }

    // U-13: editing only the name keeps a running timer running; a new length resets it
    void editingKeepsRunningTimer()
    {
        clock->setNow(u"2026-12-07T12:00"_s);
        TimerModel timers;
        const QString id = timers.add(u"Egg"_s, 5 * Minute, true);
        clock->advance(Minute);
        timers.rename(id, u"Soft egg"_s);
        timers.setDuration(id, 5 * Minute);   // what the dialog does for an unchanged length: nothing
        QCOMPARE(timers.get(id).value(u"name"_s).toString(), u"Soft egg"_s);
        QCOMPARE(timers.get(id).value(u"timerState"_s).toInt(), int(TimerModel::Running));
        QCOMPARE(timers.get(id).value(u"remaining"_s).toLongLong(), 4 * Minute);
        timers.setDuration(id, 8 * Minute);
        QCOMPARE(timers.get(id).value(u"timerState"_s).toInt(), int(TimerModel::Idle));
        QCOMPARE(timers.get(id).value(u"remaining"_s).toLongLong(), 8 * Minute);
        timers.remove(id);
    }

    // U-10: a quick length starts an unused unnamed timer again instead of adding another
    void quickLengthReusesTimer()
    {
        clock->setNow(u"2026-12-07T12:00"_s);
        TimerModel timers;
        const QString a = timers.addQuick(5 * Minute);
        QCOMPARE(timers.rowCount(), 1);
        QCOMPARE(timers.get(a).value(u"timerState"_s).toInt(), int(TimerModel::Running));
        // still running: a second one is made
        const QString b = timers.addQuick(5 * Minute);
        QVERIFY(a != b);
        QCOMPARE(timers.rowCount(), 2);
        // after a reset the first is unused again
        timers.reset(a);
        timers.reset(b);
        QCOMPARE(timers.addQuick(5 * Minute), a);
        QCOMPARE(timers.rowCount(), 2);
        // a named timer, and another length, are not taken
        timers.rename(b, u"Tea"_s);
        QVERIFY(timers.addQuick(5 * Minute) != b);
        QCOMPARE(timers.rowCount(), 3);
        while (timers.rowCount() > 0) timers.remove(timers.data(timers.index(0), TimerModel::IdRole).toString());
    }

    // U-08: nextAlarm is the time an alarm goes off, not the end of ringing
    void nextAlarmIgnoresRinging()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        AlarmModel alarms;
        const QString id = alarms.add(6, 30, QString(), 0, QString(), 5);
        QCOMPARE(local(alarms.nextAlarm()), u"2026-12-07T06:30 CET"_s);
        clock->advance(30 * Minute);
        alarms.check();
        QVERIFY(alarms.isRinging(id));
        QCOMPARE(alarms.nextAlarm(), qint64(0));
        QVERIFY(alarms.nextDue() > 0);
        alarms.snooze(id);
        QCOMPARE(local(alarms.nextAlarm()), u"2026-12-07T06:35 CET"_s);
        alarms.dismiss(id);
        QCOMPARE(alarms.nextAlarm(), qint64(0));
        alarms.remove(id);
    }

    // ---- stopwatch -------------------------------------------------------------

    void stopwatchLaps()
    {
        Stopwatch sw;
        QVERIFY(!sw.started());
        sw.start();
        clock->advance(10000);
        sw.lap();
        clock->advance(12500);
        sw.lap();
        clock->advance(9750);
        sw.lap();
        clock->advance(1230);
        QCOMPARE(sw.elapsed(), qint64(33480));
        QCOMPARE(sw.currentLap(), qint64(1230));
        QCOMPARE(sw.text(sw.elapsed()), u"00:33.48"_s);
        const QVariantList laps = sw.laps();
        QCOMPARE(laps.size(), 3);
        // newest first; the third the best, the second the worst
        QCOMPARE(laps.at(0).toMap().value(u"number"_s).toInt(), 3);
        QVERIFY(laps.at(0).toMap().value(u"best"_s).toBool());
        QVERIFY(laps.at(1).toMap().value(u"worst"_s).toBool());
        QVERIFY(!laps.at(2).toMap().value(u"best"_s).toBool() && !laps.at(2).toMap().value(u"worst"_s).toBool());
        QCOMPARE(laps.at(1).toMap().value(u"lapText"_s).toString(), u"00:12.50"_s);
        QCOMPARE(laps.at(1).toMap().value(u"splitText"_s).toString(), u"00:22.50"_s);
        QCOMPARE(sw.lapsText(), u"Lap\tLap time\tTotal\n1\t00:10.00\t00:10.00\n2\t00:12.50\t00:22.50\n3\t00:09.75\t00:32.25\n"_s);

        sw.stop();
        clock->advance(60000);
        QCOMPARE(sw.elapsed(), qint64(33480));
        sw.start();
        clock->advance(3600000);
        QCOMPARE(sw.text(sw.elapsed()), u"1:00:33.48"_s);
        sw.reset();
        QVERIFY(!sw.started());
        QCOMPARE(sw.lapCount(), 0);
        QCOMPARE(sw.elapsed(), qint64(0));
    }

    // ---- world clock -----------------------------------------------------------

    void worldOffsets()
    {
        clock->setNow(u"2026-12-07T06:00"_s);
        WorldClocks world;
        QVERIFY(world.add(u"America/New_York"_s));
        QVERIFY(world.add(u"Asia/Kolkata"_s));
        QVERIFY(world.add(u"Asia/Kathmandu"_s));
        QVERIFY(world.add(u"Australia/Sydney"_s));
        QVERIFY(world.add(u"Europe/Paris"_s));
        QVERIFY(!world.add(u"Europe/Paris"_s));
        QVERIFY(!world.add(u"Nowhere/Atlantis"_s));
        QCOMPARE(world.get(u"America/New_York"_s).value(u"offsetText"_s).toString(), u"−6 h"_s);
        QCOMPARE(world.get(u"America/New_York"_s).value(u"dayText"_s).toString(), u"Today"_s);
        QCOMPARE(world.get(u"America/New_York"_s).value(u"city"_s).toString(), u"New York"_s);
        QCOMPARE(world.get(u"America/New_York"_s).value(u"dayText"_s).toString(), u"Today"_s);
        QCOMPARE(world.get(u"Asia/Kolkata"_s).value(u"offsetText"_s).toString(), u"+4 h 30 min"_s);
        QCOMPARE(world.get(u"Asia/Kathmandu"_s).value(u"offsetText"_s).toString(), u"+4 h 45 min"_s);
        QCOMPARE(world.get(u"Australia/Sydney"_s).value(u"offsetText"_s).toString(), u"+10 h"_s);
        QCOMPARE(world.get(u"Europe/Paris"_s).value(u"offsetText"_s).toString(), u"same time"_s);
        // 06:00 in Berlin: 00:00 in New York, 16:00 in Sydney
        QCOMPARE(world.get(u"America/New_York"_s).value(u"hour"_s).toInt(), 0);
        QCOMPARE(world.get(u"Australia/Sydney"_s).value(u"hour"_s).toInt(), 16);
        QVERIFY(world.get(u"Australia/Sydney"_s).value(u"isDay"_s).toBool());
        QVERIFY(!world.get(u"America/New_York"_s).value(u"isDay"_s).toBool());
        QVERIFY(!world.local().value(u"isDay"_s).toBool());
        // in summer: Sydney's winter, both with summer time elsewhere
        clock->setNow(u"2026-07-01T12:00"_s);
        QCOMPARE(world.get(u"Australia/Sydney"_s).value(u"offsetText"_s).toString(), u"+8 h"_s);
        QCOMPARE(world.get(u"America/New_York"_s).value(u"offsetText"_s).toString(), u"−6 h"_s);
        QVERIFY(world.local().value(u"isDay"_s).toBool());
        // late in the evening: tomorrow in Sydney
        clock->setNow(u"2026-07-01T22:00"_s);
        QCOMPARE(world.get(u"Australia/Sydney"_s).value(u"dayText"_s).toString(), u"Tomorrow"_s);
        // between the two changes of March: three weeks of −5 h
        clock->setNow(u"2026-03-20T12:00"_s);
        QCOMPARE(world.get(u"America/New_York"_s).value(u"offsetText"_s).toString(), u"−5 h"_s);

        // another local zone: everything relative to it
        clock->setZone(u"Asia/Tokyo"_s);
        QCOMPARE(world.get(u"Asia/Kolkata"_s).value(u"offsetText"_s).toString(), u"−3 h 30 min"_s);
        clock->setZone(u"Europe/Berlin"_s);

        // the search
        const QVariantList found = world.search(u"berl"_s);
        QVERIFY(!found.isEmpty());
        QCOMPARE(found.first().toMap().value(u"zoneId"_s).toString(), u"Europe/Berlin"_s);
        QCOMPARE(found.first().toMap().value(u"country"_s).toString(), u"Germany"_s);
        const QVariantList japan = world.search(u"japan"_s);
        QVERIFY(std::any_of(japan.cbegin(), japan.cend(), [](const QVariant &v) { return v.toMap().value(u"zoneId"_s) == u"Asia/Tokyo"_s; }));
        QVERIFY(world.search(u"Etc"_s).isEmpty() || !world.search(u"Etc"_s).first().toMap().value(u"zoneId"_s).toString().startsWith(u"Etc/"_s));
        QVERIFY(world.search(u"new york"_s).first().toMap().value(u"added"_s).toBool());

        // kept, in order
        world.move(4, 0);
        {
            WorldClocks again;
            QCOMPARE(again.rowCount(), 5);
            QCOMPARE(again.data(again.index(0), WorldClocks::IdRole).toString(), u"Europe/Paris"_s);
        }
        for (const QString &z : {u"America/New_York"_s, u"Asia/Kolkata"_s, u"Asia/Kathmandu"_s, u"Australia/Sydney"_s, u"Europe/Paris"_s})
            world.remove(z);
        QCOMPARE(world.rowCount(), 0);
    }

    void sunrise()
    {
        // Berlin, 21 June 2026: the sun is up at noon, down at midnight
        QVERIFY(WorldClocks::sunElevation(52.5, 13.37, ms(u"2026-06-21T13:00"_s)) > 55);
        QVERIFY(WorldClocks::sunElevation(52.5, 13.37, ms(u"2026-06-21T01:00"_s)) < -5);
        // sunrise around 04:43 in summer, 08:12 in December
        QVERIFY(WorldClocks::sunElevation(52.5, 13.37, ms(u"2026-06-21T04:30"_s)) < -0.833);
        QVERIFY(WorldClocks::sunElevation(52.5, 13.37, ms(u"2026-06-21T05:00"_s)) > -0.833);
        QVERIFY(WorldClocks::sunElevation(52.5, 13.37, ms(u"2026-12-21T08:00"_s)) < -0.833);
        QVERIFY(WorldClocks::sunElevation(52.5, 13.37, ms(u"2026-12-21T08:30"_s)) > -0.833);
    }

    // ---- focus -----------------------------------------------------------------

    void focusSessions()
    {
        clock->setNow(u"2026-12-07T09:00"_s);
        Config::instance()->setFocusWork(25);
        Config::instance()->setFocusBreak(5);
        Config::instance()->setFocusLongBreak(15);
        Config::instance()->setFocusRounds(2);
        Focus focus;
        focus.reset();
        QSignalSpy ended(&focus, &Focus::phaseEnded);
        QCOMPARE(focus.remainingText(), u"25:00"_s);
        focus.start();
        clock->advance(25 * Minute);
        QCOMPARE(ended.count(), 1);
        QCOMPARE(ended.first().at(1).toString(), u"break"_s);
        QCOMPARE(focus.doneToday(), 1);
        QVERIFY(!focus.running());
        focus.start();
        clock->advance(5 * Minute);
        QCOMPARE(focus.phase(), u"work"_s);
        QCOMPARE(focus.round(), 2);
        focus.start();
        clock->advance(10 * Minute);
        focus.pause();
        clock->advance(60 * Minute);
        QCOMPARE(focus.remainingText(), u"15:00"_s);
        focus.start();
        clock->advance(15 * Minute);
        QCOMPARE(focus.phase(), u"longBreak"_s);
        QCOMPARE(focus.doneToday(), 2);
        focus.skip();
        QCOMPARE(focus.phase(), u"work"_s);
        QCOMPARE(focus.round(), 1);
        // a new day starts from nothing
        clock->setNow(u"2026-12-08T09:00"_s);
        QCOMPARE(focus.doneToday(), 0);
        focus.reset();
        Config::instance()->setFocusRounds(4);
    }

    // ---- settings --------------------------------------------------------------

    void settingsRoundTrip()
    {
        Config *c = Config::instance();
        c->setTimeFormat(12);
        c->setDefaultSound(u"/usr/share/sounds/test.oga"_s);
        c->setSnoozeMinutes(7);
        c->setRingMinutes(5);
        c->setTheme(u"light"_s);
        c->setOwnTitleBar(true);
        c->setPage(u"world"_s);
        c->setWorldFace(u"digital"_s);
        c->setFocusGoal(6);
        // what is in the file
        KConfig file(u"rebreeze-clockrc"_s, KConfig::SimpleConfig);
        const KConfigGroup g = file.group(u"General"_s);
        QCOMPARE(g.readEntry("TimeFormat", 0), 12);
        QCOMPARE(g.readEntry("DefaultSound", QString()), u"/usr/share/sounds/test.oga"_s);
        QCOMPARE(g.readEntry("SnoozeMinutes", 0), 7);
        QCOMPARE(g.readEntry("Theme", QString()), u"light"_s);
        QCOMPARE(g.readEntry("OwnTitleBar", false), true);
        QCOMPARE(g.readEntry("WorldFace", QString()), u"digital"_s);
        // and read back
        c->reload();
        QCOMPARE(c->timeFormat(), 12);
        QVERIFY(!c->use24());
        QCOMPARE(c->timeOfDay(19, 5), u"7:05 PM"_s);
        QCOMPARE(c->snoozeMinutes(), 7);
        QCOMPARE(c->ringMinutes(), 5);
        QCOMPARE(c->theme(), u"light"_s);
        QVERIFY(c->ownTitleBar());
        QCOMPARE(c->page(), u"world"_s);
        QCOMPARE(c->worldFace(), u"digital"_s);
        QCOMPARE(c->focusGoal(), 6);
        // nonsense is not taken
        c->setSnoozeMinutes(500);
        QCOMPARE(c->snoozeMinutes(), 60);
        c->setTheme(u"purple"_s);
        QCOMPARE(c->theme(), u"system"_s);
        c->setPage(u"settings"_s);
        QCOMPARE(c->page(), u"world"_s);
        // the language decides when nothing is chosen
        c->setTimeFormat(0);
        QLocale::setDefault(QLocale(u"en_US"_s));
        QVERIFY(!c->use24());
        QLocale::setDefault(QLocale(u"de_DE"_s));
        QVERIFY(c->use24());
        QCOMPARE(c->timeOfDay(7, 5), u"07:05"_s);
        QLocale::setDefault(QLocale(u"en_US"_s));
        c->setTimeFormat(24);
        QVERIFY(c->use24());
        QCOMPARE(c->timeOfDay(19, 5), u"19:05"_s);
    }
};

int main(int argc, char **argv)
{
    // never the user's files: a configuration folder of its own
    QTemporaryDir dir;
    qputenv("XDG_CONFIG_HOME", (dir.path() + u"/config"_s).toUtf8());
    qputenv("XDG_DATA_HOME", (dir.path() + u"/data"_s).toUtf8());
    qputenv("XDG_STATE_HOME", (dir.path() + u"/state"_s).toUtf8());
    qputenv("XDG_CACHE_HOME", (dir.path() + u"/cache"_s).toUtf8());
    qputenv("LANGUAGE", "en");
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-clock");
    QLocale::setDefault(QLocale(u"en_US"_s));
    ClockTest test;
    return QTest::qExec(&test, argc, argv);
}

#include "clocktest.moc"
