/*
    The calendar's logic without a window: repetition (daily, weekly on
    chosen days, monthly, yearly, with an end date or a count), the change
    of the clocks, events planned in another time zone, changing and
    deleting one instance, this and the following or all of a series,
    undo, awkward and broken files, a huge file, a file changed by
    another program, import, export and subscriptions (a local file, no
    network), reminders on a test clock, and the texts and parsing of
    dates and times.

    Europe/Berlin and British English throughout (set in main below).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "dates.h"
#include "reminders.h"
#include "store.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QLocale>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <KLocalizedString>
#include <QTest>
#include <QTimeZone>

using namespace Qt::StringLiterals;

namespace
{
QDateTime at(int y, int m, int d, int h = 0, int min = 0)
{
    return QDateTime(QDate(y, m, d), QTime(h, min));
}

bool writeFile(const QString &path, const QByteArray &bytes)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    f.write(bytes);
    return true;
}

QByteArray readFile(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

QByteArray calendarOf(const QByteArray &body)
{
    return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Test//Test//EN\r\n" + body + "END:VCALENDAR\r\n";
}

// "09:00 10:00 Title" of each occurrence, by start
QStringList lines(const QList<Occurrence> &list)
{
    QStringList out;
    for (const Occurrence &o : list)
        out << (o.allDay ? o.start.toString(u"yyyy-MM-dd"_s) + u" all day "_s : o.start.toString(u"yyyy-MM-dd HH:mm"_s) + u'-' + o.end.toString(u"HH:mm"_s) + u' ') + o.title;
    return out;
}

QStringList starts(const QList<Occurrence> &list, const QString &format = u"MM-dd HH:mm"_s)
{
    QStringList out;
    for (const Occurrence &o : list) out << o.start.toString(format);
    return out;
}
}

class CalendarTest : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    int m_n = 0;

    // a fresh folder with one calendar "work"
    QString freshFolder()
    {
        const QString f = m_dir.path() + u"/c"_s + QString::number(++m_n);
        QDir().mkpath(f);
        return f;
    }
    QVariantMap blank(Store &s, const QString &day, int from, int to, const QString &title)
    {
        QVariantMap e = s.blank(day, from, to);
        e[u"title"_s] = title;
        e[u"calendarId"_s] = u"work"_s;
        e[u"reminder"_s] = -1;
        return e;
    }
    QVariantMap repeat(const QString &freq, int interval = 1, const QVariantList &days = {}, const QString &ends = u"never"_s, const QString &until = {},
                       int count = 10)
    {
        return {{u"freq"_s, freq}, {u"interval"_s, interval}, {u"days"_s, days}, {u"ends"_s, ends}, {u"until"_s, until}, {u"count"_s, count}};
    }
    // the occurrence that starts then, as the views hand it to the store
    QVariantMap occurrenceAt(Store &s, const QDateTime &when)
    {
        const auto all = s.occurrences(when, when.addSecs(60), false);
        for (const Occurrence &o : all)
            if (o.start == when) return s.toMap(o);
        return {};
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_dir.isValid());
        QCOMPARE(QTimeZone::systemTimeZoneId(), QByteArray("Europe/Berlin"));
    }

    // ---- dates and times as text ----------------------------------------------------

    void datesAndTexts()
    {
        Dates *d = Dates::instance();
        QCOMPARE(d->firstDayOfWeek(), 1);
        QVERIFY(d->use24());
        QCOMPARE(d->weekStart(u"2026-12-24"_s), u"2026-12-21"_s);
        QCOMPARE(d->gridStart(u"2026-12-24"_s), u"2026-11-30"_s);
        QCOMPARE(d->weekNumber(u"2026-12-24"_s), 52);
        QCOMPARE(d->weekNumber(u"2027-01-01"_s), 53);
        QCOMPARE(d->weekNumber(u"2027-01-04"_s), 1);
        QCOMPARE(d->addMonths(u"2026-01-31"_s, 1), u"2026-02-28"_s);
        QCOMPARE(d->daysBetween(u"2026-03-28"_s, u"2026-03-30"_s), 2);
        QCOMPARE(d->monthTitle(u"2026-12-24"_s), u"December 2026"_s);
        QCOMPARE(d->timeText(9 * 60 + 5), u"09:05"_s);
        QCOMPARE(d->weekTitle(u"2026-12-21"_s, u"2026-12-27"_s), u"21 – 27 December 2026"_s);
        QCOMPARE(d->weekTitle(u"2026-12-28"_s, u"2027-01-03"_s), u"28 Dec 2026 – 3 Jan 2027"_s);
    }

    void typedTimes_data()
    {
        QTest::addColumn<QString>("text");
        QTest::addColumn<int>("minute");
        QTest::newRow("hour") << u"9"_s << 540;
        QTest::newRow("colon") << u"9:30"_s << 570;
        QTest::newRow("leading zero") << u"09:05"_s << 545;
        QTest::newRow("digits") << u"930"_s << 570;
        QTest::newRow("four digits") << u"1745"_s << 1065;
        QTest::newRow("dot") << u"17.45"_s << 1065;
        QTest::newRow("pm") << u"9 pm"_s << 1260;
        QTest::newRow("12 am") << u"12am"_s << 0;
        QTest::newRow("12 pm") << u"12:15 PM"_s << 735;
        QTest::newRow("too late") << u"25:00"_s << -1;
        QTest::newRow("minutes") << u"9:75"_s << -1;
        QTest::newRow("13 pm") << u"13pm"_s << -1;
        QTest::newRow("words") << u"soon"_s << -1;
        QTest::newRow("empty") << QString() << -1;
    }
    void typedTimes()
    {
        QFETCH(QString, text);
        QFETCH(int, minute);
        QCOMPARE(Dates::instance()->parseTime(text), minute);
    }

    void typedDates()
    {
        Dates *d = Dates::instance();
        QCOMPARE(d->parseDate(u"2026-12-24"_s), u"2026-12-24"_s);
        QCOMPARE(d->parseDate(u"24/12/2026"_s), u"2026-12-24"_s);
        QCOMPARE(d->parseDate(u"24.12.2026"_s), u"2026-12-24"_s);
        QCOMPARE(d->parseDate(d->shortDate(u"2027-02-03"_s)), u"2027-02-03"_s);
        QCOMPARE(d->parseDate(u"31.02.2026"_s), QString());
        QCOMPARE(d->parseDate(u"tomorrow"_s), QString());
        QCOMPARE(d->parseDate(u"0001-01-01"_s), QString());
    }

    // ---- saving and reading back ------------------------------------------------------

    void savedAndReadBack()
    {
        const QString folder = freshFolder();
        QString uid;
        {
            Store s(Store::Blocking, folder);
            QCOMPARE(s.addCalendar(u"Work"_s, s.palette().at(2)), u"work"_s);
            QVariantMap e = blank(s, u"2026-12-24"_s, 10 * 60, 11 * 60 + 30, u"Team <b>meeting</b>"_s);
            e[u"location"_s] = u"Room 2; 1st floor, left"_s;
            e[u"notes"_s] = u"Line one\nLine two, with a comma; and a semicolon\\"_s;
            e[u"reminder"_s] = 15;
            uid = s.save(e);
            QVERIFY2(!uid.isEmpty(), qPrintable(s.lastError()));
            QVERIFY(s.canUndo());
        }
        const QByteArray file = readFile(folder + u"/work.ics"_s);
        QVERIFY(file.contains("BEGIN:VEVENT"));
        QVERIFY2(file.contains("TZID=Europe/Berlin"), file.constData());
        QVERIFY(file.contains("BEGIN:VALARM"));
        // nothing but the calendars and their list is left in the folder
        QCOMPARE(QDir(folder).entryList(QDir::Files, QDir::Name), (QStringList{u"calendars.json"_s, u"work.ics"_s}));

        Store again(Store::Blocking, folder);
        QCOMPARE(again.calendars().size(), 1 + (again.holidaysAvailable() && !again.holidayRegion().isEmpty() ? 1 : 0));
        QCOMPARE(again.calendars().first().toMap().value(u"name"_s).toString(), u"Work"_s);
        QCOMPARE(again.calendars().first().toMap().value(u"color"_s).toString(), again.palette().at(2));
        const QVariantMap e = again.event(u"work"_s, uid);
        QCOMPARE(e.value(u"title"_s).toString(), u"Team <b>meeting</b>"_s);
        QCOMPARE(e.value(u"location"_s).toString(), u"Room 2; 1st floor, left"_s);
        QCOMPARE(e.value(u"notes"_s).toString(), u"Line one\nLine two, with a comma; and a semicolon\\"_s);
        QCOMPARE(e.value(u"startDay"_s).toString(), u"2026-12-24"_s);
        QCOMPARE(e.value(u"startMinute"_s).toInt(), 600);
        QCOMPARE(e.value(u"endMinute"_s).toInt(), 690);
        QCOMPARE(e.value(u"reminder"_s).toInt(), 15);
        QCOMPARE(e.value(u"zone"_s).toString(), QString());
        QCOMPARE(e.value(u"repeat"_s).toMap().value(u"freq"_s).toString(), u"none"_s);
    }

    void refusesWhatMakesNoSense()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2026-12-24"_s, 10 * 60, 11 * 60, u"Backwards"_s);
        e[u"endMinute"_s] = 9 * 60;
        QVERIFY(s.save(e).isEmpty());
        QVERIFY(!s.lastError().isEmpty());
        e = blank(s, u"2026-12-24"_s, 10 * 60, 11 * 60, u"Nowhere"_s);
        e[u"calendarId"_s] = u"../../etc"_s;
        QVERIFY(s.save(e).isEmpty());
        e = blank(s, u"2026-12-24"_s, 10 * 60, 11 * 60, u"No day"_s);
        e[u"startDay"_s] = u"2026-02-31"_s;
        QVERIFY(s.save(e).isEmpty());
        QCOMPARE(s.occurrences(at(2026, 1, 1), at(2027, 12, 31), false).size(), 0);
    }

    // ---- repetition -------------------------------------------------------------------

    void repeatsDailyWithCount()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2026-12-28"_s, 8 * 60, 8 * 60 + 30, u"Stand-up"_s);
        e[u"repeat"_s] = repeat(u"daily"_s, 2, {}, u"count"_s, {}, 4);
        QVERIFY(!s.save(e).isEmpty());
        QCOMPARE(starts(s.occurrences(at(2026, 12, 1), at(2027, 3, 1), false)), (QStringList{u"12-28 08:00"_s, u"12-30 08:00"_s, u"01-01 08:00"_s, u"01-03 08:00"_s}));
        QCOMPARE(s.repeatText(e.value(u"repeat"_s).toMap()), u"Every 2 days, 4 times"_s);
    }

    void repeatsWeeklyOnChosenDaysUntil()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        // Monday 4 January 2027
        QVariantMap e = blank(s, u"2027-01-04"_s, 18 * 60, 19 * 60, u"Training"_s);
        e[u"repeat"_s] = repeat(u"weekly"_s, 1, {1, 3, 5}, u"until"_s, u"2027-01-15"_s);
        const QString uid = s.save(e);
        QVERIFY(!uid.isEmpty());
        QCOMPARE(starts(s.occurrences(at(2027, 1, 1), at(2027, 3, 1), false), u"ddd dd"_s),
                 (QStringList{u"Mon 04"_s, u"Wed 06"_s, u"Fri 08"_s, u"Mon 11"_s, u"Wed 13"_s, u"Fri 15"_s}));
        const QVariantMap back = s.event(u"work"_s, uid).value(u"repeat"_s).toMap();
        QCOMPARE(back.value(u"freq"_s).toString(), u"weekly"_s);
        QCOMPARE(back.value(u"days"_s).toList(), (QVariantList{1, 3, 5}));
        QCOMPARE(back.value(u"ends"_s).toString(), u"until"_s);
        QCOMPARE(back.value(u"until"_s).toString(), u"2027-01-15"_s);
        QCOMPARE(s.repeatText(back), u"Every week on Mon, Wed, Fri, until 15/01/2027"_s);
    }

    void repeatsMonthlyAndYearly()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2027-01-31"_s, -1, -1, u"Rent"_s);
        e[u"repeat"_s] = repeat(u"monthly"_s);
        QVERIFY(!s.save(e).isEmpty());
        // the 31st: only in months that have one
        QCOMPARE(starts(s.occurrences(at(2027, 1, 1), at(2027, 8, 1), false), u"MM-dd"_s), (QStringList{u"01-31"_s, u"03-31"_s, u"05-31"_s, u"07-31"_s}));

        QVariantMap b = blank(s, u"2024-02-29"_s, -1, -1, u"Leap birthday"_s);
        b[u"repeat"_s] = repeat(u"yearly"_s);
        QVERIFY(!s.save(b).isEmpty());
        QStringList years;
        for (const Occurrence &o : s.occurrences(at(2024, 1, 1), at(2033, 1, 1), false))
            if (o.title == u"Leap birthday") years << o.start.toString(u"yyyy-MM-dd"_s);
        QCOMPARE(years, (QStringList{u"2024-02-29"_s, u"2028-02-29"_s, u"2032-02-29"_s}));
    }

    // ---- the change of the clocks -------------------------------------------------------

    void sameTimeAcrossTheChangeOfTheClocks()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        // Mondays 09:00 from 16 March 2026; summer time starts on 29 March
        QVariantMap e = blank(s, u"2026-03-16"_s, 9 * 60, 10 * 60, u"Weekly"_s);
        e[u"repeat"_s] = repeat(u"weekly"_s, 1, {1});
        QVERIFY(!s.save(e).isEmpty());
        const auto spring = s.occurrences(at(2026, 3, 16), at(2026, 4, 7), false);
        QCOMPARE(lines(spring), (QStringList{u"2026-03-16 09:00-10:00 Weekly"_s, u"2026-03-23 09:00-10:00 Weekly"_s, u"2026-03-30 09:00-10:00 Weekly"_s,
                                             u"2026-04-06 09:00-10:00 Weekly"_s}));
        QCOMPARE(spring.at(1).start.offsetFromUtc(), 3600);
        QCOMPARE(spring.at(2).start.offsetFromUtc(), 7200);
        // and back on 25 October
        const auto autumn = s.occurrences(at(2026, 10, 19), at(2026, 10, 27), false);
        QCOMPARE(lines(autumn), (QStringList{u"2026-10-19 09:00-10:00 Weekly"_s, u"2026-10-26 09:00-10:00 Weekly"_s}));
        QCOMPARE(autumn.at(0).start.offsetFromUtc(), 7200);
        QCOMPARE(autumn.at(1).start.offsetFromUtc(), 3600);
    }

    void theDayTheClocksChange()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        // 29 March 2026 has 23 hours, 25 October 25: the views still place events by the wall clock
        QVERIFY(!s.save(blank(s, u"2026-03-29"_s, 12 * 60, 13 * 60, u"Lunch"_s)).isEmpty());
        QVERIFY(!s.save(blank(s, u"2026-10-25"_s, 12 * 60, 13 * 60, u"Lunch"_s)).isEmpty());
        for (const QString &day : {u"2026-03-29"_s, u"2026-10-25"_s}) {
            const QVariantList timed = s.days(day, 1).first().toMap().value(u"timed"_s).toList();
            QCOMPARE(timed.size(), 1);
            QCOMPARE(timed.first().toMap().value(u"top"_s).toInt(), 720);
            QCOMPARE(timed.first().toMap().value(u"bottom"_s).toInt(), 780);
        }
    }

    void plannedInAnotherTimeZone()
    {
        const QString folder = freshFolder();
        // 09:00 in New York, every week. The United States change their clocks
        // on 8 March 2026, Europe on 29 March: three weeks an hour earlier here
        QVERIFY(writeFile(folder + u"/work.ics"_s, calendarOf("BEGIN:VEVENT\r\nUID:ny-1\r\nSUMMARY:Call New York\r\n"
                                                              "DTSTART;TZID=America/New_York:20260302T090000\r\n"
                                                              "DTEND;TZID=America/New_York:20260302T093000\r\n"
                                                              "RRULE:FREQ=WEEKLY;COUNT=6\r\nEND:VEVENT\r\n")));
        Store s(Store::Blocking, folder);
        QCOMPARE(starts(s.occurrences(at(2026, 3, 1), at(2026, 5, 1), false)),
                 (QStringList{u"03-02 15:00"_s, u"03-09 14:00"_s, u"03-16 14:00"_s, u"03-23 14:00"_s, u"03-30 15:00"_s, u"04-06 15:00"_s}));
        const QVariantMap e = s.event(u"work"_s, u"ny-1"_s);
        QCOMPARE(e.value(u"zone"_s).toString(), u"America/New_York"_s);

        // moved by an hour here: still planned in New York, and an hour later there
        QVariantMap one = occurrenceAt(s, at(2026, 3, 9, 14, 0));
        QVERIFY(!one.isEmpty());
        QVERIFY(!s.move(u"work"_s, u"ny-1"_s, one.value(u"recurrenceId"_s).toString(), u"2026-03-09T15:00"_s, u"2026-03-09T15:30"_s, u"all"_s).isEmpty());
        QCOMPARE(starts(s.occurrences(at(2026, 3, 1), at(2026, 5, 1), false)),
                 (QStringList{u"03-02 16:00"_s, u"03-09 15:00"_s, u"03-16 15:00"_s, u"03-23 15:00"_s, u"03-30 16:00"_s, u"04-06 16:00"_s}));
        QVERIFY(readFile(folder + u"/work.ics"_s).contains("DTSTART;TZID=America/New_York:20260302T100000"));
    }

    // ---- one instance, this and the following, all ---------------------------------------

    void changeOneInstance()
    {
        const QString folder = freshFolder();
        Store s(Store::Blocking, folder);
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2027-02-01"_s, 9 * 60, 10 * 60, u"Daily"_s);
        e[u"repeat"_s] = repeat(u"daily"_s, 1, {}, u"count"_s, {}, 5);
        const QString uid = s.save(e);

        QVariantMap third = occurrenceAt(s, at(2027, 2, 3, 9, 0));
        QVERIFY(third.value(u"repeating"_s).toBool());
        QVariantMap data = s.event(u"work"_s, uid, third.value(u"recurrenceId"_s).toString());
        QCOMPARE(data.value(u"startDay"_s).toString(), u"2027-02-03"_s);
        data[u"title"_s] = u"Daily, later"_s;
        data[u"startMinute"_s] = 14 * 60;
        data[u"endMinute"_s] = 15 * 60;
        QCOMPARE(s.save(data, u"one"_s), uid);
        QCOMPARE(lines(s.occurrences(at(2027, 2, 1), at(2027, 3, 1), false)),
                 (QStringList{u"2027-02-01 09:00-10:00 Daily"_s, u"2027-02-02 09:00-10:00 Daily"_s, u"2027-02-03 14:00-15:00 Daily, later"_s,
                              u"2027-02-04 09:00-10:00 Daily"_s, u"2027-02-05 09:00-10:00 Daily"_s}));
        QVERIFY(readFile(folder + u"/work.ics"_s).contains("RECURRENCE-ID"));

        // the exception again: it is changed, not doubled
        QVariantMap moved = occurrenceAt(s, at(2027, 2, 3, 14, 0));
        QVERIFY(!moved.isEmpty());
        data = s.event(u"work"_s, uid, moved.value(u"recurrenceId"_s).toString());
        QVERIFY(data.value(u"exception"_s).toBool());
        QCOMPARE(data.value(u"title"_s).toString(), u"Daily, later"_s);
        data[u"startMinute"_s] = 16 * 60;
        data[u"endMinute"_s] = 17 * 60;
        s.save(data, u"one"_s);
        QCOMPARE(s.occurrences(at(2027, 2, 3), at(2027, 2, 4), false).size(), 1);
        QCOMPARE(starts(s.occurrences(at(2027, 2, 3), at(2027, 2, 4), false)), (QStringList{u"02-03 16:00"_s}));

        // an exception moved to another day is found on that day, and its old day is empty
        data = s.event(u"work"_s, uid, moved.value(u"recurrenceId"_s).toString());
        data[u"startDay"_s] = u"2027-02-20"_s;
        data[u"endDay"_s] = u"2027-02-20"_s;
        s.save(data, u"one"_s);
        QCOMPARE(s.occurrences(at(2027, 2, 3), at(2027, 2, 4), false).size(), 0);
        QCOMPARE(lines(s.occurrences(at(2027, 2, 20), at(2027, 2, 21), false)), (QStringList{u"2027-02-20 16:00-17:00 Daily, later"_s}));

        // the same after reading the file again
        Store again(Store::Blocking, folder);
        QCOMPARE(again.occurrences(at(2027, 2, 1), at(2027, 3, 1), false).size(), 5);
        QCOMPARE(lines(again.occurrences(at(2027, 2, 20), at(2027, 2, 21), false)), (QStringList{u"2027-02-20 16:00-17:00 Daily, later"_s}));
    }

    void changeThisAndFollowing()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2027-02-01"_s, 9 * 60, 10 * 60, u"Course"_s);
        e[u"repeat"_s] = repeat(u"daily"_s, 1, {}, u"count"_s, {}, 6);
        const QString uid = s.save(e);
        // the fifth gets an exception first: it belongs to the second half afterwards
        QVariantMap fifth = s.event(u"work"_s, uid, occurrenceAt(s, at(2027, 2, 5, 9, 0)).value(u"recurrenceId"_s).toString());
        fifth[u"title"_s] = u"Course (exam)"_s;
        s.save(fifth, u"one"_s);

        QVariantMap data = s.event(u"work"_s, uid, occurrenceAt(s, at(2027, 2, 4, 9, 0)).value(u"recurrenceId"_s).toString());
        data[u"title"_s] = u"Course, part two"_s;
        const QString second = s.save(data, u"following"_s);
        QVERIFY(!second.isEmpty());
        QVERIFY(second != uid);
        // six in all, as before: three and three
        QCOMPARE(lines(s.occurrences(at(2027, 2, 1), at(2027, 3, 1), false)),
                 (QStringList{u"2027-02-01 09:00-10:00 Course"_s, u"2027-02-02 09:00-10:00 Course"_s, u"2027-02-03 09:00-10:00 Course"_s,
                              u"2027-02-04 09:00-10:00 Course, part two"_s, u"2027-02-05 09:00-10:00 Course (exam)"_s,
                              u"2027-02-06 09:00-10:00 Course, part two"_s}));
        QCOMPARE(s.event(u"work"_s, second).value(u"repeat"_s).toMap().value(u"count"_s).toInt(), 3);

        // the following ones at another time: the old exception has no place there
        data = s.event(u"work"_s, second, occurrenceAt(s, at(2027, 2, 4, 9, 0)).value(u"recurrenceId"_s).toString());
        data[u"startMinute"_s] = 11 * 60;
        data[u"endMinute"_s] = 12 * 60;
        QVERIFY(!s.save(data, u"following"_s).isEmpty());
        QCOMPARE(starts(s.occurrences(at(2027, 2, 1), at(2027, 3, 1), false)),
                 (QStringList{u"02-01 09:00"_s, u"02-02 09:00"_s, u"02-03 09:00"_s, u"02-04 11:00"_s, u"02-05 11:00"_s, u"02-06 11:00"_s}));
    }

    void changeAllFromALaterInstance()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        // Mondays from 22 March 2027, over the start of summer time (28 March)
        QVariantMap e = blank(s, u"2027-03-22"_s, 9 * 60, 10 * 60, u"Weekly"_s);
        e[u"repeat"_s] = repeat(u"weekly"_s, 1, {1}, u"count"_s, {}, 4);
        const QString uid = s.save(e);
        // one is left out, one has its own title
        QVERIFY(s.remove(u"work"_s, uid, occurrenceAt(s, at(2027, 4, 5, 9, 0)).value(u"recurrenceId"_s).toString(), u"one"_s));
        QVariantMap own = s.event(u"work"_s, uid, occurrenceAt(s, at(2027, 4, 12, 9, 0)).value(u"recurrenceId"_s).toString());
        own[u"title"_s] = u"Weekly (last)"_s;
        s.save(own, u"one"_s);

        // the one after the change of the clocks is moved to Tuesday 10:30, for all
        QVariantMap data = s.event(u"work"_s, uid, occurrenceAt(s, at(2027, 3, 29, 9, 0)).value(u"recurrenceId"_s).toString());
        data[u"startDay"_s] = u"2027-03-30"_s;
        data[u"endDay"_s] = u"2027-03-30"_s;
        data[u"startMinute"_s] = 10 * 60 + 30;
        data[u"endMinute"_s] = 12 * 60;
        // the days of the week follow the move
        data[u"repeat"_s] = repeat(u"weekly"_s, 1, {2}, u"count"_s, {}, 4);
        QCOMPARE(s.save(data, u"all"_s), uid);
        // other days of the week: the left-out day and the exception have no place any more
        QCOMPARE(lines(s.occurrences(at(2027, 3, 1), at(2027, 5, 1), false)),
                 (QStringList{u"2027-03-23 10:30-12:00 Weekly"_s, u"2027-03-30 10:30-12:00 Weekly"_s, u"2027-04-06 10:30-12:00 Weekly"_s,
                              u"2027-04-13 10:30-12:00 Weekly"_s}));

        // only the title, from a later instance: times, the left-out day and the exception stay
        Store t(Store::Blocking, freshFolder());
        t.addCalendar(u"Work"_s, {});
        e = blank(t, u"2027-03-22"_s, 9 * 60, 10 * 60, u"Weekly"_s);
        e[u"repeat"_s] = repeat(u"weekly"_s, 1, {1}, u"count"_s, {}, 4);
        const QString u2 = t.save(e);
        QVERIFY(t.remove(u"work"_s, u2, occurrenceAt(t, at(2027, 4, 5, 9, 0)).value(u"recurrenceId"_s).toString(), u"one"_s));
        own = t.event(u"work"_s, u2, occurrenceAt(t, at(2027, 4, 12, 9, 0)).value(u"recurrenceId"_s).toString());
        own[u"title"_s] = u"Weekly (last)"_s;
        t.save(own, u"one"_s);
        data = t.event(u"work"_s, u2, occurrenceAt(t, at(2027, 3, 29, 9, 0)).value(u"recurrenceId"_s).toString());
        data[u"title"_s] = u"Weekly review"_s;
        t.save(data, u"all"_s);
        QCOMPARE(lines(t.occurrences(at(2027, 3, 1), at(2027, 5, 1), false)),
                 (QStringList{u"2027-03-22 09:00-10:00 Weekly review"_s, u"2027-03-29 09:00-10:00 Weekly review"_s, u"2027-04-12 09:00-10:00 Weekly (last)"_s}));

        // an hour later for all: the left-out day stays left out, the exception stays an exception
        data = t.event(u"work"_s, u2, occurrenceAt(t, at(2027, 3, 29, 9, 0)).value(u"recurrenceId"_s).toString());
        data[u"startMinute"_s] = 10 * 60;
        data[u"endMinute"_s] = 11 * 60;
        t.save(data, u"all"_s);
        QCOMPARE(lines(t.occurrences(at(2027, 3, 1), at(2027, 5, 1), false)),
                 (QStringList{u"2027-03-22 10:00-11:00 Weekly review"_s, u"2027-03-29 10:00-11:00 Weekly review"_s, u"2027-04-12 09:00-10:00 Weekly (last)"_s}));
    }

    void deleteOneFollowingAllAndUndo()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2027-02-01"_s, -1, -1, u"Holiday week"_s);
        e[u"repeat"_s] = repeat(u"daily"_s, 1, {}, u"count"_s, {}, 7);
        const QString uid = s.save(e);
        auto count = [&] { return s.occurrences(at(2027, 1, 1), at(2027, 4, 1), false).size(); };
        QCOMPARE(count(), 7);

        QVERIFY(s.remove(u"work"_s, uid, occurrenceAt(s, at(2027, 2, 3)).value(u"recurrenceId"_s).toString(), u"one"_s));
        QCOMPARE(count(), 6);
        QCOMPARE(s.occurrences(at(2027, 2, 3), at(2027, 2, 4), false).size(), 0);
        QCOMPARE(s.undoText(), u"Delete event"_s);
        s.undo();
        QCOMPARE(count(), 7);

        QVERIFY(s.remove(u"work"_s, uid, occurrenceAt(s, at(2027, 2, 5)).value(u"recurrenceId"_s).toString(), u"following"_s));
        QCOMPARE(starts(s.occurrences(at(2027, 1, 1), at(2027, 4, 1), false), u"dd"_s), (QStringList{u"01"_s, u"02"_s, u"03"_s, u"04"_s}));
        s.undo();
        QCOMPARE(count(), 7);

        QVERIFY(s.remove(u"work"_s, uid, occurrenceAt(s, at(2027, 2, 5)).value(u"recurrenceId"_s).toString(), u"all"_s));
        QCOMPARE(count(), 0);
        s.undo();
        QCOMPARE(count(), 7);
        // "following" from the first one: nothing is left of it
        QVERIFY(s.remove(u"work"_s, uid, occurrenceAt(s, at(2027, 2, 1)).value(u"recurrenceId"_s).toString(), u"following"_s));
        QCOMPARE(count(), 0);
        QVERIFY(!s.remove(u"work"_s, u"no-such-event"_s));
        // every step back: the event, then the calendar itself
        while (s.canUndo()) s.undo();
        QCOMPARE(s.calendars().size(), s.holidaysAvailable() && !s.holidayRegion().isEmpty() ? 1 : 0);
    }

    // ---- what the views get -------------------------------------------------------------

    void daysForTheViews()
    {
        Store s(Store::Blocking, freshFolder());
        s.addCalendar(u"Work"_s, {});
        s.setHolidayRegion(QString());
        QVariantMap trip = blank(s, u"2026-12-23"_s, -1, -1, u"Trip"_s);
        trip[u"endDay"_s] = u"2026-12-25"_s;
        s.save(trip);
        s.save(blank(s, u"2026-12-24"_s, 9 * 60, 11 * 60, u"A"_s));
        s.save(blank(s, u"2026-12-24"_s, 10 * 60, 12 * 60, u"B"_s));
        s.save(blank(s, u"2026-12-24"_s, 10 * 60 + 30, 11 * 60, u"C"_s));
        s.save(blank(s, u"2026-12-24"_s, 14 * 60, 15 * 60, u"D"_s));
        // over midnight
        QVariantMap night = blank(s, u"2026-12-24"_s, 22 * 60, 23 * 60, u"Night"_s);
        night[u"endDay"_s] = u"2026-12-25"_s;
        night[u"endMinute"_s] = 2 * 60;
        s.save(night);

        const QVariantList days = s.days(u"2026-12-22"_s, 5);
        QCOMPARE(days.size(), 5);
        auto allDay = [&](int i) { return days.at(i).toMap().value(u"allDay"_s).toList(); };
        auto timed = [&](int i) { return days.at(i).toMap().value(u"timed"_s).toList(); };
        QCOMPARE(allDay(0).size(), 0);
        QCOMPARE(allDay(1).size(), 1);
        QCOMPARE(allDay(1).first().toMap().value(u"continuesAfter"_s).toBool(), true);
        QCOMPARE(allDay(1).first().toMap().value(u"continuesBefore"_s).toBool(), false);
        QCOMPARE(allDay(2).first().toMap().value(u"continuesBefore"_s).toBool(), true);
        QCOMPARE(allDay(3).first().toMap().value(u"continuesAfter"_s).toBool(), false);
        QCOMPARE(allDay(3).first().toMap().value(u"endDay"_s).toString(), u"2026-12-25"_s);
        QCOMPARE(allDay(4).size(), 0);

        // A, B and C overlap: three columns; D is alone; Night runs to the end of the day
        const QVariantList d = timed(2);
        QCOMPARE(d.size(), 5);
        QMap<QString, QVariantMap> by;
        for (const QVariant &v : d) by.insert(v.toMap().value(u"title"_s).toString(), v.toMap());
        QCOMPARE(by[u"A"_s].value(u"cols"_s).toInt(), 3);
        QCOMPARE(by[u"B"_s].value(u"cols"_s).toInt(), 3);
        QCOMPARE(by[u"C"_s].value(u"cols"_s).toInt(), 3);
        QCOMPARE(QSet<int>({by[u"A"_s].value(u"col"_s).toInt(), by[u"B"_s].value(u"col"_s).toInt(), by[u"C"_s].value(u"col"_s).toInt()}).size(), 3);
        QCOMPARE(by[u"D"_s].value(u"cols"_s).toInt(), 1);
        QCOMPARE(by[u"Night"_s].value(u"top"_s).toInt(), 22 * 60);
        QCOMPARE(by[u"Night"_s].value(u"bottom"_s).toInt(), 24 * 60);
        QCOMPARE(by[u"Night"_s].value(u"continuesAfter"_s).toBool(), true);
        const QVariantMap rest = timed(3).first().toMap();
        QCOMPARE(rest.value(u"title"_s).toString(), u"Night"_s);
        QCOMPARE(rest.value(u"top"_s).toInt(), 0);
        QCOMPARE(rest.value(u"bottom"_s).toInt(), 120);

        // search: title, place and notes, whatever the case
        QCOMPARE(s.days(u"2026-12-22"_s, 5, u"night"_s).at(2).toMap().value(u"timed"_s).toList().size(), 1);
        QCOMPARE(s.agenda(u"2026-01-01"_s, 730, u"TRIP"_s).size(), 1);
        QCOMPARE(s.agenda(u"2026-01-01"_s, 730, u"nothing like it"_s).size(), 0);
        // the agenda: only days with events, in order
        const QVariantList agenda = s.agenda(u"2026-12-01"_s, 60);
        QCOMPARE(agenda.size(), 2);
        QCOMPARE(agenda.at(0).toMap().value(u"day"_s).toString(), u"2026-12-23"_s);
        QCOMPARE(agenda.at(1).toMap().value(u"events"_s).toList().size(), 5);

        // a hidden calendar shows nothing
        s.setVisible(u"work"_s, false);
        QCOMPARE(s.agenda(u"2026-12-01"_s, 60).size(), 0);
        s.setVisible(u"work"_s, true);

        // moving an all-day event of several days keeps its length
        const QVariantMap t = allDay(1).first().toMap();
        QVERIFY(!s.move(u"work"_s, t.value(u"uid"_s).toString(), QString(), u"2026-12-28T00:00"_s, u"2026-12-30T00:00"_s).isEmpty());
        QCOMPARE(s.days(u"2026-12-28"_s, 3).at(2).toMap().value(u"allDay"_s).toList().size(), 1);
        QCOMPARE(s.days(u"2026-12-31"_s, 1).at(0).toMap().value(u"allDay"_s).toList().size(), 0);
    }

    void holidaysAreACalendarOfTheirOwn()
    {
        Store s(Store::Blocking, freshFolder());
        if (!s.holidaysAvailable()) QSKIP("built without KHolidays");
        QString germany;
        const QVariantList regions = s.holidayRegions();
        for (const QVariant &r : regions)
            if (r.toMap().value(u"code"_s).toString().startsWith(u"de_")) germany = r.toMap().value(u"code"_s).toString();
        QVERIFY2(!germany.isEmpty(), "no holidays of Germany");
        s.setHolidayRegion(germany);
        const QVariantList list = s.calendars();
        QCOMPARE(list.last().toMap().value(u"id"_s).toString(), u"holidays"_s);
        const QVariantList day = s.days(u"2026-12-25"_s, 1).first().toMap().value(u"allDay"_s).toList();
        QVERIFY(!day.isEmpty());
        QVERIFY(day.first().toMap().value(u"holiday"_s).toBool());
        QVERIFY(day.first().toMap().value(u"readOnly"_s).toBool());
        s.setVisible(u"holidays"_s, false);
        QCOMPARE(s.days(u"2026-12-25"_s, 1).first().toMap().value(u"allDay"_s).toList().size(), 0);
        // remembered
        Store again(Store::Blocking, s.folder());
        QCOMPARE(again.holidayRegion(), germany);
        QCOMPARE(again.calendars().last().toMap().value(u"visible"_s).toBool(), false);
    }

    // ---- awkward files ------------------------------------------------------------------

    void awkwardButValid()
    {
        const QString folder = freshFolder();
        const QByteArray file =
            // folded lines, escapes, markup in a title, a bare line feed in between
            "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//Program//EN\r\n"
            "BEGIN:VTIMEZONE\r\nTZID:W. Europe Standard Time\r\n"
            "BEGIN:STANDARD\r\nDTSTART:16011028T030000\r\nRRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=10\r\nTZOFFSETFROM:+0200\r\nTZOFFSETTO:+0100\r\nEND:STANDARD\r\n"
            "BEGIN:DAYLIGHT\r\nDTSTART:16010325T020000\r\nRRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=3\r\nTZOFFSETFROM:+0100\r\nTZOFFSETTO:+0200\r\nEND:DAYLIGHT\r\n"
            "END:VTIMEZONE\r\n"
            "BEGIN:VEVENT\r\nUID:folded-1\r\nSUMMARY:A very long title that another program folded over two li\r\n nes\\, with a comma <script>alert(1)</script>\r\n"
            "DESCRIPTION:First line\\nSecond line\\; done\r\nDTSTART;TZID=W. Europe Standard Time:20270706T140000\r\nDTEND;TZID=W. Europe Standard Time:20270706T150000\r\nEND:VEVENT\r\n"
            // a length instead of an end, in UTC
            "BEGIN:VEVENT\nUID:utc-1\nSUMMARY:UTC with a length\nDTSTART:20270707T120000Z\nDURATION:PT90M\nEND:VEVENT\n"
            // no end at all, no title
            "BEGIN:VEVENT\r\nUID:bare-1\r\nDTSTART;VALUE=DATE:20270708\r\nEND:VEVENT\r\n"
            // a task and a line nobody knows: kept, not shown
            "BEGIN:VTODO\r\nUID:todo-1\r\nSUMMARY:Not an event\r\nEND:VTODO\r\n"
            "BEGIN:VEVENT\r\nUID:odd-1\r\nSUMMARY:Odd\r\nX-SOMETHING-ELSE;X-PARAM=1:whatever\r\nDTSTART:20270709T080000\r\nDTEND:20270709T090000\r\nEND:VEVENT\r\n"
            // one instance of a series that is not in the file
            "BEGIN:VEVENT\r\nUID:orphan-1\r\nSUMMARY:Orphan\r\nRECURRENCE-ID:20270710T100000Z\r\nDTSTART:20270710T110000Z\r\nDTEND:20270710T120000Z\r\nEND:VEVENT\r\n"
            "END:VCALENDAR\r\n";
        QVERIFY(writeFile(folder + u"/other.ics"_s, file));
        Store s(Store::Blocking, folder);
        s.setHolidayRegion(QString());
        const QVariantMap cal = s.calendars().first().toMap();
        QCOMPARE(cal.value(u"error"_s).toString(), QString());
        QCOMPARE(cal.value(u"name"_s).toString(), u"Other"_s);
        QCOMPARE(lines(s.occurrences(at(2027, 7, 1), at(2027, 8, 1), false)),
                 (QStringList{u"2027-07-06 14:00-15:00 A very long title that another program folded over two lines, with a comma <script>alert(1)</script>"_s,
                              u"2027-07-07 14:00-15:30 UTC with a length"_s, u"2027-07-08 all day "_s, u"2027-07-09 08:00-09:00 Odd"_s,
                              u"2027-07-10 13:00-14:00 Orphan"_s}));
        QCOMPARE(s.event(u"other"_s, u"folded-1"_s).value(u"notes"_s).toString(), u"First line\nSecond line; done"_s);
        QCOMPARE(s.toMap(s.occurrences(at(2027, 7, 8), at(2027, 7, 9), false).first()).value(u"title"_s).toString(), u"(No title)"_s);

        // the orphan can be changed and deleted like any event
        const QVariantMap orphan = occurrenceAt(s, at(2027, 7, 10, 13, 0));
        QVariantMap data = s.event(u"other"_s, u"orphan-1"_s, orphan.value(u"recurrenceId"_s).toString());
        QCOMPARE(data.value(u"title"_s).toString(), u"Orphan"_s);
        data[u"title"_s] = u"Adopted"_s;
        QVERIFY2(!s.save(data, u"one"_s).isEmpty(), qPrintable(s.lastError() + u" | "_s + orphan.value(u"recurrenceId"_s).toString()));
        QCOMPARE(lines(s.occurrences(at(2027, 7, 10), at(2027, 7, 11), false)), (QStringList{u"2027-07-10 13:00-14:00 Adopted"_s}));
        QVERIFY(s.remove(u"other"_s, u"orphan-1"_s, orphan.value(u"recurrenceId"_s).toString(), u"one"_s));
        QCOMPARE(s.occurrences(at(2027, 7, 10), at(2027, 7, 11), false).size(), 0);

        // written back: the task is still there, and the file as it was is kept beside it
        const QByteArray written = readFile(folder + u"/other.ics"_s);
        QVERIFY(written.contains("BEGIN:VTODO"));
        QVERIFY(written.contains("X-SOMETHING-ELSE"));
        QCOMPARE(readFile(folder + u"/other.ics~"_s), file);
    }

    void brokenFilesAreLeftAlone_data()
    {
        QTest::addColumn<QByteArray>("bytes");
        QTest::newRow("not a calendar") << QByteArray("Dear diary,\ntoday nothing happened.\n");
        QTest::newRow("binary") << QByteArray("\x00\x01\x02\xff\xfe BEGIN:VEVENT \x00\x00", 24);
        QTest::newRow("cut off") << QByteArray("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:cut-1\r\nSUMMARY:Half an ev");
        QTest::newRow("events that do not parse") << calendarOf("BEGIN:VEVENT\r\nUID\r\nDTSTART:not a date\r\nEND:VEVE\r\n");
        QTest::newRow("html") << QByteArray("<!DOCTYPE html><html><body>404 not found</body></html>");
    }
    void brokenFilesAreLeftAlone()
    {
        QFETCH(QByteArray, bytes);
        const QString folder = freshFolder();
        QVERIFY(writeFile(folder + u"/broken.ics"_s, bytes));
        Store s(Store::Blocking, folder);
        const QVariantMap cal = s.calendars().first().toMap();
        QVERIFY2(!cal.value(u"error"_s).toString().isEmpty(), "no error reported");
        QVERIFY(cal.value(u"readOnly"_s).toBool());
        QCOMPARE(s.occurrences(at(2020, 1, 1), at(2030, 1, 1), false).size(), 0);
        // nothing can be written into it, and it is not offered for new events
        QVariantMap e = s.blank(u"2026-12-24"_s, 600, 660);
        e[u"calendarId"_s] = u"broken"_s;
        QVERIFY(s.save(e).isEmpty());
        QCOMPARE(s.writableCalendar(u"broken"_s), QString());
        QCOMPARE(readFile(folder + u"/broken.ics"_s), bytes);
    }

    void emptyAndTooLarge()
    {
        const QString folder = freshFolder();
        QVERIFY(writeFile(folder + u"/empty.ics"_s, QByteArray()));
        // 40 MB of nothing: refused by its size, never read
        QFile big(folder + u"/huge.ics"_s);
        QVERIFY(big.open(QIODevice::WriteOnly));
        QVERIFY(big.resize(40 * 1024 * 1024));
        big.close();
        QElapsedTimer t;
        t.start();
        Store s(Store::Blocking, folder);
        QVERIFY(t.elapsed() < 2000);
        QVariantMap empty, huge;
        for (const QVariant &c : s.calendars()) {
            if (c.toMap().value(u"id"_s).toString() == u"empty") empty = c.toMap();
            if (c.toMap().value(u"id"_s).toString() == u"huge") huge = c.toMap();
        }
        QCOMPARE(empty.value(u"error"_s).toString(), QString());
        QVERIFY(!empty.value(u"readOnly"_s).toBool());
        QVERIFY(huge.value(u"error"_s).toString().contains(u"32 MB"_s));
        // the empty one can be used
        QVariantMap e = s.blank(u"2026-12-24"_s, 600, 660);
        e[u"calendarId"_s] = u"empty"_s;
        QVERIFY(!s.save(e).isEmpty());
    }

    void everyMinuteForEver()
    {
        const QString folder = freshFolder();
        QVERIFY(writeFile(folder + u"/loop.ics"_s, calendarOf("BEGIN:VEVENT\r\nUID:loop-1\r\nSUMMARY:Tick\r\nDTSTART:20200101T000000Z\r\nDTEND:20200101T000100Z\r\n"
                                                              "RRULE:FREQ=MINUTELY\r\nEND:VEVENT\r\n"
                                                              "BEGIN:VEVENT\r\nUID:loop-2\r\nSUMMARY:Tock\r\nDTSTART:20200101T000000Z\r\nDTEND:20200101T010000Z\r\n"
                                                              "RRULE:FREQ=HOURLY\r\nEND:VEVENT\r\n")));
        Store s(Store::Blocking, folder);
        QElapsedTimer t;
        t.start();
        // six weeks, as the month view asks: 60 000 minutes
        const QVariantList days = s.days(u"2026-11-30"_s, 42);
        QVERIFY2(t.elapsed() < 5000, qPrintable(QString::number(t.elapsed())));
        QCOMPARE(days.size(), 42);
        const auto all = s.occurrences(at(2026, 11, 30), at(2027, 1, 11), false);
        QVERIFY2(all.size() <= 1000, qPrintable(QString::number(all.size())));
        QVERIFY(all.size() >= 500);
    }

    void aHugeCalendar()
    {
        const QString folder = freshFolder();
        // 20 000 events over ten years, 2 000 of them repeating
        QByteArray body;
        body.reserve(4 * 1024 * 1024);
        QDate day(2020, 1, 1);
        for (int i = 0; i < 20000; ++i) {
            const QByteArray stamp = day.addDays(i % 3650).toString(u"yyyyMMdd"_s).toLatin1();
            body += "BEGIN:VEVENT\r\nUID:bulk-" + QByteArray::number(i) + "\r\nSUMMARY:Event number " + QByteArray::number(i)
                + "\r\nDTSTART;TZID=Europe/Berlin:" + stamp + "T" + QByteArray::number(10 + i % 10) + "0000\r\nDTEND;TZID=Europe/Berlin:" + stamp + "T"
                + QByteArray::number(10 + i % 10) + "3000\r\n" + (i % 10 == 0 ? "RRULE:FREQ=WEEKLY\r\n" : "") + "END:VEVENT\r\n";
        }
        QVERIFY(writeFile(folder + u"/bulk.ics"_s, calendarOf(body)));

        // read in a worker thread: the caller's event loop keeps turning
        Store s(Store::Threaded, folder);
        QVERIFY(s.loading());
        int turns = 0;
        QElapsedTimer t;
        t.start();
        while (s.loading() && t.elapsed() < 120000) {
            QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
            ++turns;
        }
        QVERIFY2(!s.loading(), "still reading after two minutes");
        QVERIFY2(turns > 5, qPrintable(u"the event loop turned only %1 times while reading"_s.arg(turns)));
        QCOMPARE(s.calendars().first().toMap().value(u"count"_s).toInt(), 20000);
        qInfo("20 000 events read in %lld ms", t.elapsed());

        t.restart();
        const QVariantList month = s.days(u"2026-11-30"_s, 42);
        qInfo("six weeks of them in %lld ms", t.elapsed());
        QVERIFY2(t.elapsed() < 3000, qPrintable(QString::number(t.elapsed())));
        QCOMPARE(month.size(), 42);
        QVERIFY(month.first().toMap().value(u"timed"_s).toList().size() > 100);
    }

    // ---- another program, import, export, subscriptions ----------------------------------

    void aFileChangedByAnotherProgram()
    {
        const QString folder = freshFolder();
        QVERIFY(writeFile(folder + u"/shared.ics"_s, calendarOf("BEGIN:VEVENT\r\nUID:one\r\nSUMMARY:One\r\nDTSTART:20270301T090000\r\nDTEND:20270301T100000\r\nEND:VEVENT\r\n")));
        Store s(Store::Threaded, folder);
        QVERIFY(s.waitLoaded());
        QCOMPARE(lines(s.occurrences(at(2027, 3, 1), at(2027, 3, 8), false)), (QStringList{u"2027-03-01 09:00-10:00 One"_s}));

        // rewritten in place
        QSignalSpy changed(&s, &Store::changed);
        QVERIFY(writeFile(folder + u"/shared.ics"_s, calendarOf("BEGIN:VEVENT\r\nUID:one\r\nSUMMARY:One, moved\r\nDTSTART:20270302T090000\r\nDTEND:20270302T100000\r\nEND:VEVENT\r\n"
                                                                "BEGIN:VEVENT\r\nUID:two\r\nSUMMARY:Two\r\nDTSTART:20270303T090000\r\nDTEND:20270303T100000\r\nEND:VEVENT\r\n")));
        QTRY_COMPARE_WITH_TIMEOUT(s.occurrences(at(2027, 3, 1), at(2027, 3, 8), false).size(), 2, 5000);
        QCOMPARE(lines(s.occurrences(at(2027, 3, 1), at(2027, 3, 8), false)), (QStringList{u"2027-03-02 09:00-10:00 One, moved"_s, u"2027-03-03 09:00-10:00 Two"_s}));
        QVERIFY(changed.size() >= 1);

        // replaced by a renamed file, as most programs save
        QVERIFY(writeFile(folder + u"/shared.tmp"_s, calendarOf("BEGIN:VEVENT\r\nUID:three\r\nSUMMARY:Three\r\nDTSTART:20270304T090000\r\nDTEND:20270304T100000\r\nEND:VEVENT\r\n")));
        QVERIFY(QFile::remove(folder + u"/shared.ics"_s));
        QVERIFY(QFile::rename(folder + u"/shared.tmp"_s, folder + u"/shared.ics"_s));
        QTRY_COMPARE_WITH_TIMEOUT(lines(s.occurrences(at(2027, 3, 1), at(2027, 3, 8), false)), (QStringList{u"2027-03-04 09:00-10:00 Three"_s}), 5000);

        // our own change does not come back as a change from outside
        QVariantMap e = s.blank(u"2027-03-05"_s, 600, 660);
        e[u"title"_s] = u"Ours"_s;
        e[u"calendarId"_s] = u"shared"_s;
        QVERIFY(!s.save(e).isEmpty());
        const int revision = s.revision();
        QTest::qWait(800);
        QCOMPARE(s.revision(), revision);

        // a new file is a new calendar, a removed one is gone
        QVERIFY(writeFile(folder + u"/new-one.ics"_s, calendarOf("BEGIN:VEVENT\r\nUID:n\r\nSUMMARY:New\r\nDTSTART:20270306T090000\r\nDTEND:20270306T100000\r\nEND:VEVENT\r\n")));
        QTRY_COMPARE_WITH_TIMEOUT(s.occurrences(at(2027, 3, 6), at(2027, 3, 7), false).size(), 1, 5000);
        QVERIFY(QFile::remove(folder + u"/new-one.ics"_s));
        QTRY_COMPARE_WITH_TIMEOUT(s.occurrences(at(2027, 3, 6), at(2027, 3, 7), false).size(), 0, 5000);

        // and one that turns into rubbish shows its error instead of old events
        QVERIFY(writeFile(folder + u"/shared.ics"_s, "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:cut"));
        QTRY_VERIFY_WITH_TIMEOUT(!s.calendars().first().toMap().value(u"error"_s).toString().isEmpty(), 5000);
        QCOMPARE(s.occurrences(at(2027, 3, 1), at(2027, 3, 8), false).size(), 0);
    }

    void importAndExport()
    {
        const QString folder = freshFolder();
        const QString file = m_dir.path() + u"/To import.ics"_s;
        QVERIFY(writeFile(file, calendarOf("BEGIN:VEVENT\r\nUID:i1\r\nSUMMARY:Imported one\r\nDTSTART:20270401T090000\r\nDTEND:20270401T100000\r\nEND:VEVENT\r\n"
                                           "BEGIN:VEVENT\r\nUID:i2\r\nSUMMARY:Imported two\r\nDTSTART;VALUE=DATE:20270402\r\nRRULE:FREQ=DAILY;COUNT=3\r\nEND:VEVENT\r\n")));
        Store s(Store::Blocking, folder);
        s.addCalendar(u"Work"_s, {});
        QSignalSpy imported(&s, &Store::imported);
        s.importFile(file, u"work"_s);
        QCOMPARE(imported.size(), 1);
        QCOMPARE(imported.first().at(1).toInt(), 2);
        QCOMPARE(imported.first().at(2).toString(), QString());
        QCOMPARE(s.occurrences(at(2027, 4, 1), at(2027, 5, 1), false).size(), 4);
        // again: nothing is doubled; undo takes the import back
        s.importFile(file, u"work"_s);
        QCOMPARE(s.occurrences(at(2027, 4, 1), at(2027, 5, 1), false).size(), 4);
        s.undo();
        s.undo();
        QCOMPARE(s.occurrences(at(2027, 4, 1), at(2027, 5, 1), false).size(), 0);
        // into a new calendar, named after the file
        s.importFile(file);
        QCOMPARE(s.calendars().at(1).toMap().value(u"name"_s).toString(), u"To import"_s);
        QCOMPARE(s.occurrences(at(2027, 4, 1), at(2027, 5, 1), false).size(), 4);
        // a file that is none: said, and nothing changes
        imported.clear();
        QVERIFY(writeFile(m_dir.path() + u"/letter.ics"_s, "Dear all"));
        s.importFile(m_dir.path() + u"/letter.ics"_s, u"work"_s);
        QVERIFY(!imported.first().at(2).toString().isEmpty());
        s.importFile(m_dir.path() + u"/not-there.ics"_s, u"work"_s);
        QVERIFY(!imported.last().at(2).toString().isEmpty());

        const QString out = m_dir.path() + u"/exported.ics"_s;
        QVERIFY(s.exportCalendar(u"to-import"_s, out));
        Store other(Store::Blocking, freshFolder());
        other.addCalendar(u"Work"_s, {});
        other.importFile(out, u"work"_s);
        QCOMPARE(lines(other.occurrences(at(2027, 4, 1), at(2027, 5, 1), false)), lines(s.occurrences(at(2027, 4, 1), at(2027, 5, 1), false)));
        QVERIFY(!s.exportCalendar(u"no-such"_s, out));
    }

    void aCalendarThatFollowsAnAddress()
    {
        const QString folder = freshFolder();
        const QString source = m_dir.path() + u"/club.ics"_s;
        QVERIFY(writeFile(source, calendarOf("BEGIN:VEVENT\r\nUID:c1\r\nSUMMARY:Club evening\r\nDTSTART:20270501T190000\r\nDTEND:20270501T210000\r\nEND:VEVENT\r\n")));
        Store s(Store::Blocking, folder);
        // only http, https and files
        QVERIFY(s.subscribe(u"Bad"_s, {}, u"ftp://example.org/x.ics"_s).isEmpty());
        QVERIFY(s.subscribe(u"Bad"_s, {}, u"javascript:alert(1)"_s).isEmpty());
        QVERIFY(!s.lastError().isEmpty());
        const QString id = s.subscribe(u"Club"_s, {}, QUrl::fromLocalFile(source).toString());
        QCOMPARE(id, u"club"_s);
        QCOMPARE(lines(s.occurrences(at(2027, 5, 1), at(2027, 6, 1), false)), (QStringList{u"2027-05-01 19:00-21:00 Club evening"_s}));
        const QVariantMap cal = s.calendars().first().toMap();
        QVERIFY(cal.value(u"subscription"_s).toBool());
        QVERIFY(cal.value(u"readOnly"_s).toBool());
        // cannot be changed here
        const Occurrence o = s.occurrences(at(2027, 5, 1), at(2027, 6, 1), false).first();
        QVERIFY(o.readOnly);
        QVERIFY(!s.remove(id, o.uid));
        QVERIFY(s.move(id, o.uid, QString(), u"2027-05-02T19:00"_s, u"2027-05-02T21:00"_s).isEmpty());
        QCOMPARE(s.writableCalendar(id), QString());

        // the source changes: read again on request
        QVERIFY(writeFile(source, calendarOf("BEGIN:VEVENT\r\nUID:c1\r\nSUMMARY:Club evening\r\nDTSTART:20270508T190000\r\nDTEND:20270508T210000\r\nEND:VEVENT\r\n")));
        s.refresh(id);
        QCOMPARE(starts(s.occurrences(at(2027, 5, 1), at(2027, 6, 1), false)), (QStringList{u"05-08 19:00"_s}));
        // the source turns into rubbish: the last good copy stays
        QVERIFY(writeFile(source, "<html>moved</html>"));
        QSignalSpy imported(&s, &Store::imported);
        s.refresh(id);
        QVERIFY(!imported.last().at(2).toString().isEmpty());
        QCOMPARE(starts(s.occurrences(at(2027, 5, 1), at(2027, 6, 1), false)), (QStringList{u"05-08 19:00"_s}));
        // still a subscription after a restart
        Store again(Store::Blocking, folder);
        QVERIFY(again.calendars().first().toMap().value(u"subscription"_s).toBool());
        QCOMPARE(again.occurrences(at(2027, 5, 1), at(2027, 6, 1), false).size(), 1);
        QVERIFY(again.removeCalendar(id));
        QVERIFY(!QFile::exists(folder + u"/club.ics"_s));
        QVERIFY(QFile::exists(source));
    }

    void onlyReading()
    {
        // what --events does: nothing is created or written
        const QString folder = m_dir.path() + u"/not-there-yet"_s;
        {
            Store s(Store::ReadOnly, folder);
            QCOMPARE(s.occurrences(at(2026, 1, 1), at(2027, 1, 1), false).size(), 0);
        }
        QVERIFY(!QDir(folder).exists());
        const QString other = freshFolder();
        QVERIFY(writeFile(other + u"/x.ics"_s, calendarOf("BEGIN:VEVENT\r\nUID:x\r\nSUMMARY:X\r\nDTSTART:20270301T090000\r\nDTEND:20270301T100000\r\nEND:VEVENT\r\n")));
        {
            Store s(Store::ReadOnly, other);
            QCOMPARE(s.occurrences(at(2027, 3, 1), at(2027, 3, 2), false).size(), 1);
        }
        QCOMPARE(QDir(other).entryList(QDir::Files), (QStringList{u"x.ics"_s}));
    }

    // ---- notes as text with links ---------------------------------------------------------

    void linksInNotes()
    {
        Store s(Store::Blocking, freshFolder());
        QCOMPARE(s.linkify(u"See https://example.org/a?b=1&c=2."_s), u"See <a href=\"https://example.org/a?b=1&amp;c=2\">https://example.org/a?b=1&amp;c=2</a>."_s);
        QCOMPARE(s.linkify(u"mail mailto:someone@example.org now"_s), u"mail <a href=\"mailto:someone@example.org\">mailto:someone@example.org</a> now"_s);
        // markup stays text, other schemes stay text
        QCOMPARE(s.linkify(u"<a href=\"https://evil.example\">click</a>"_s), u"&lt;a href=&quot;<a href=\"https://evil.example\">https://evil.example</a>&quot;&gt;click&lt;/a&gt;"_s);
        QCOMPARE(s.linkify(u"javascript:alert(1) file:///etc/passwd ftp://x.example"_s), u"javascript:alert(1) file:///etc/passwd ftp://x.example"_s);
        QCOMPARE(s.linkify(u"<img src=x onerror=alert(1)>\nnext"_s), u"&lt;img src=x onerror=alert(1)&gt;<br>next"_s);
        QVERIFY(s.safeLink(u"https://example.org"_s));
        QVERIFY(s.safeLink(u"mailto:a@example.org"_s));
        QVERIFY(!s.safeLink(u"file:///etc/passwd"_s));
        QVERIFY(!s.safeLink(u"javascript:alert(1)"_s));
        QVERIFY(!s.safeLink(u"smb://server/share"_s));
    }

    // ---- reminders --------------------------------------------------------------------------

    void reminders()
    {
        Dates *clock = Dates::instance();
        clock->setNow(u"2026-12-24T09:00"_s);
        const QString folder = freshFolder();
        const QString state = folder + u"/state/last"_s;
        Store s(Store::Blocking, folder);
        s.addCalendar(u"Work"_s, {});
        QVariantMap e = blank(s, u"2026-12-24"_s, 10 * 60, 11 * 60, u"Dentist <b>!</b>"_s);
        e[u"reminder"_s] = 15;
        e[u"location"_s] = u"Main street 1"_s;
        s.save(e);
        QVariantMap daily = blank(s, u"2026-12-24"_s, 12 * 60, 12 * 60 + 30, u"Lunch"_s);
        daily[u"reminder"_s] = 0;
        daily[u"repeat"_s] = repeat(u"daily"_s);
        s.save(daily);
        QVariantMap quiet = blank(s, u"2026-12-24"_s, 9 * 60 + 30, 10 * 60, u"No reminder"_s);
        s.save(quiet);

        {
            Reminders r(&s, state);
            QSignalSpy due(&r, &Reminders::due);
            r.check();
            QCOMPARE(due.size(), 0);
            QCOMPARE(QDateTime::fromMSecsSinceEpoch(r.next()), at(2026, 12, 24, 9, 45));
            clock->setNow(u"2026-12-24T09:44"_s);
            QCOMPARE(due.size(), 0);
            clock->setNow(u"2026-12-24T09:45"_s);
            QCOMPARE(due.size(), 1);
            const QVariantMap m = due.first().first().toMap();
            QCOMPARE(m.value(u"title"_s).toString(), u"Dentist <b>!</b>"_s);
            QCOMPARE(m.value(u"text"_s).toString(), u"10:00 – 11:00 · Main street 1"_s);
            // once
            r.check();
            clock->setNow(u"2026-12-24T09:50"_s);
            QCOMPARE(due.size(), 1);
            QCOMPARE(QDateTime::fromMSecsSinceEpoch(r.next()), at(2026, 12, 24, 12, 0));
            clock->setNow(u"2026-12-24T12:00"_s);
            QCOMPARE(due.size(), 2);
            QCOMPARE(due.last().first().toMap().value(u"title"_s).toString(), u"Lunch"_s);
            QCOMPARE(QDateTime::fromMSecsSinceEpoch(r.next()), at(2026, 12, 25, 12, 0));
            QCOMPARE(r.sent().size(), 2);
        }
        // the program was not running from 12:00 on the 24th until 12:10 on the 26th:
        // the lunch that is on right now is reported, the one of the 25th is over
        clock->setNow(u"2026-12-26T12:10"_s);
        {
            Reminders r(&s, state);
            QSignalSpy due(&r, &Reminders::due);
            r.check();
            QCOMPARE(due.size(), 1);
            QCOMPARE(due.first().first().toMap().value(u"startDay"_s).toString(), u"2026-12-26"_s);
            // an event added when its reminder time has already passed: it was just made, no reminder
            QVariantMap late = blank(s, u"2026-12-26"_s, 12 * 60 + 30, 13 * 60, u"Added late"_s);
            late[u"reminder"_s] = 60;
            s.save(late);
            r.check();
            QCOMPARE(due.size(), 1);
            // the clock set back: nothing old comes again
            clock->setNow(u"2026-12-26T11:00"_s);
            QCOMPARE(due.size(), 1);
        }
        // a first start (no state): nothing from the past
        QFile::remove(state);
        clock->setNow(u"2026-12-27T12:20"_s);
        {
            Reminders r(&s, state);
            QSignalSpy due(&r, &Reminders::due);
            r.check();
            QCOMPARE(due.size(), 0);
            // a hidden calendar does not remind
            s.setVisible(u"work"_s, false);
            clock->setNow(u"2026-12-28T12:00"_s);
            QCOMPARE(due.size(), 0);
            s.setVisible(u"work"_s, true);
        }
    }
};

int main(int argc, char **argv)
{
    // before anything asks for the time zone or the language
    qputenv("TZ", "Europe/Berlin");
    qputenv("LANGUAGE", "en");
    QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedKingdom));
    QCoreApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-calendar");
    Dates dates(true);
    CalendarTest test;
    return QTest::qExec(&test, argc, argv);
}

#include "calendartest.moc"
