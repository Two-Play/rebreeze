/*
    The app's one source of "now", and the date arithmetic and texts the
    views share. Days travel between QML and C++ as "yyyy-MM-dd", times
    of day as minutes since midnight, both in the local time zone: no
    JavaScript Date is involved, so nothing depends on how the engine
    sees the time zone.

    In the tests the clock is a fake one that only moves when told to
    (setNow).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDate>
#include <QDateTime>
#include <QObject>
#include <QTimer>
#include <QVariantList>

class Dates : public QObject
{
    Q_OBJECT
    // today as "yyyy-MM-dd" and the minute of the day, updated each minute
    Q_PROPERTY(QString today READ today NOTIFY todayChanged)
    Q_PROPERTY(int nowMinute READ nowMinute NOTIFY minuteChanged)
    Q_PROPERTY(bool fake READ fake CONSTANT)
    // from the locale: 1 Monday … 7 Sunday, and 24 or 12 hours
    Q_PROPERTY(int firstDayOfWeek READ firstDayOfWeek CONSTANT)
    Q_PROPERTY(bool use24 READ use24 CONSTANT)

public:
    explicit Dates(bool fake = false, QObject *parent = nullptr);
    static Dates *instance();

    bool fake() const { return m_fake; }
    QDateTime now() const;
    qint64 nowMs() const { return now().toMSecsSinceEpoch(); }
    QString today() const { return iso(now().date()); }
    int nowMinute() const;
    int firstDayOfWeek() const;
    bool use24() const;

    static QString iso(const QDate &d) { return d.toString(Qt::ISODate); }
    static QDate day(const QString &iso) { return QDate::fromString(iso, Qt::ISODate); }

    // tests: the fake clock, "yyyy-MM-ddTHH:mm" local time
    Q_INVOKABLE void setNow(const QString &isoLocal);

    Q_INVOKABLE QString addDays(const QString &day, int days) const;
    Q_INVOKABLE QString addMonths(const QString &day, int months) const;
    Q_INVOKABLE int daysBetween(const QString &from, const QString &to) const;
    // the first day of the week that holds the day
    Q_INVOKABLE QString weekStart(const QString &day) const;
    Q_INVOKABLE QString monthStart(const QString &day) const;
    // the first cell of a month grid of six weeks
    Q_INVOKABLE QString gridStart(const QString &day) const;
    Q_INVOKABLE int weekNumber(const QString &day) const;
    Q_INVOKABLE int year(const QString &day) const { return Dates::day(day).year(); }
    Q_INVOKABLE int month(const QString &day) const { return Dates::day(day).month(); }
    Q_INVOKABLE int dayOfMonth(const QString &day) const { return Dates::day(day).day(); }
    // 1 Monday … 7 Sunday
    Q_INVOKABLE int dayOfWeek(const QString &day) const { return Dates::day(day).dayOfWeek(); }
    Q_INVOKABLE bool valid(const QString &day) const { return Dates::day(day).isValid(); }

    // texts
    Q_INVOKABLE QString monthTitle(const QString &day) const;     // "December 2026"
    Q_INVOKABLE QString longDate(const QString &day) const;       // "Thursday, 24 December 2026"
    Q_INVOKABLE QString mediumDate(const QString &day) const;     // "Thu, 24 Dec"
    Q_INVOKABLE QString shortDate(const QString &day) const;      // "24/12/2026", as typed
    Q_INVOKABLE QString weekTitle(const QString &from, const QString &to) const;
    Q_INVOKABLE QString dayName(int dayOfWeek, bool narrow = false) const;
    Q_INVOKABLE QString timeText(int minute) const;               // "09:30" or "9:30 AM"
    Q_INVOKABLE QString hourText(int hour) const;                 // "09:00" or "9 AM"
    // what a person typed, to a day or a minute; "" or -1 when it is none
    Q_INVOKABLE QString parseDate(const QString &text) const;
    Q_INVOKABLE int parseTime(const QString &text) const;

    static QString timeRange(const QDateTime &from, const QDateTime &to);
    static QString time(const QTime &t);

Q_SIGNALS:
    void todayChanged();
    void minuteChanged();
    // the wall clock moved by more than its ticks (sleep, time set, tests)
    void jumped();

private:
    void beat();

    bool m_fake;
    QDateTime m_fakeNow;
    QTimer m_timer;
    QString m_lastDay;
    int m_lastMinute = -1;
    qint64 m_lastWall = 0;
    static Dates *s_instance;
};
