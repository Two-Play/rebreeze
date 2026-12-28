/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "dates.h"

#include <KLocalizedString>

#include <QLocale>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

Dates *Dates::s_instance = nullptr;

Dates::Dates(bool fake, QObject *parent)
    : QObject(parent)
    , m_fake(fake)
{
    s_instance = this;
    if (m_fake) m_fakeNow = QDateTime(QDate(2026, 12, 24), QTime(9, 5));
    m_lastDay = today();
    m_lastMinute = nowMinute();
    m_lastWall = nowMs();
    // the real clock: a look every ten seconds is enough for minutes, and
    // notices a jump (sleep, the time was set) soon enough for reminders
    if (!m_fake) {
        m_timer.setInterval(10000);
        connect(&m_timer, &QTimer::timeout, this, &Dates::beat);
        m_timer.start();
    }
}

Dates *Dates::instance()
{
    return s_instance;
}

QDateTime Dates::now() const
{
    return m_fake ? m_fakeNow : QDateTime::currentDateTime();
}

int Dates::nowMinute() const
{
    const QTime t = now().time();
    return t.hour() * 60 + t.minute();
}

void Dates::setNow(const QString &isoLocal)
{
    const QDateTime t = QDateTime::fromString(isoLocal, Qt::ISODate);
    if (!t.isValid()) return;
    m_fake = true;
    m_fakeNow = t;
    m_timer.stop();
    beat();
    Q_EMIT jumped();
}

void Dates::beat()
{
    const qint64 wall = nowMs();
    const bool jump = !m_fake && qAbs(wall - m_lastWall - m_timer.interval()) > 5000;
    m_lastWall = wall;
    if (nowMinute() != m_lastMinute) {
        m_lastMinute = nowMinute();
        Q_EMIT minuteChanged();
    }
    if (today() != m_lastDay) {
        m_lastDay = today();
        Q_EMIT todayChanged();
    }
    if (jump) Q_EMIT jumped();
}

int Dates::firstDayOfWeek() const
{
    return int(QLocale().firstDayOfWeek());
}

bool Dates::use24() const
{
    const QString f = QLocale().timeFormat(QLocale::ShortFormat);
    return !f.contains(u'a', Qt::CaseInsensitive);
}

QString Dates::addDays(const QString &d, int days) const
{
    return iso(day(d).addDays(days));
}

QString Dates::addMonths(const QString &d, int months) const
{
    return iso(day(d).addMonths(months));
}

int Dates::daysBetween(const QString &from, const QString &to) const
{
    return int(day(from).daysTo(day(to)));
}

QString Dates::weekStart(const QString &d) const
{
    const QDate date = day(d);
    const int back = (date.dayOfWeek() - firstDayOfWeek() + 7) % 7;
    return iso(date.addDays(-back));
}

QString Dates::monthStart(const QString &d) const
{
    const QDate date = day(d);
    return iso(QDate(date.year(), date.month(), 1));
}

QString Dates::gridStart(const QString &d) const
{
    return weekStart(monthStart(d));
}

int Dates::weekNumber(const QString &d) const
{
    // the ISO week of the week's Thursday, also for weeks that start on Sunday
    const QDate start = day(weekStart(d));
    const int toThursday = (4 - start.dayOfWeek() + 7) % 7;
    return start.addDays(toThursday).weekNumber();
}

QString Dates::monthTitle(const QString &d) const
{
    const QDate date = day(d);
    return i18nc("month and year, as in December 2026", "%1 %2", QLocale().standaloneMonthName(date.month()), QString::number(date.year()));
}

QString Dates::longDate(const QString &d) const
{
    return QLocale().toString(day(d), QLocale::LongFormat);
}

QString Dates::mediumDate(const QString &d) const
{
    const QDate date = day(d);
    const QLocale l;
    return i18nc("weekday, day and month, as in Thu, 24 Dec", "%1, %2 %3", l.dayName(date.dayOfWeek(), QLocale::ShortFormat), QString::number(date.day()),
                 l.monthName(date.month(), QLocale::ShortFormat));
}

QString Dates::shortDate(const QString &d) const
{
    // four digits for the year: what is shown can be typed back
    QString f = QLocale().dateFormat(QLocale::ShortFormat);
    if (!f.contains(u"yyyy"_s)) f.replace(u"yy"_s, u"yyyy"_s);
    return QLocale().toString(day(d), f);
}

QString Dates::weekTitle(const QString &from, const QString &to) const
{
    const QDate a = day(from), b = day(to);
    const QLocale l;
    if (a.month() == b.month() && a.year() == b.year())
        return i18nc("a week inside one month: 21 – 27 Dec 2026", "%1 – %2 %3 %4", QString::number(a.day()), QString::number(b.day()),
                     l.monthName(b.month(), QLocale::ShortFormat), QString::number(b.year()));
    if (a.year() == b.year())
        return i18nc("a week over two months: 28 Dec – 3 Jan 2026", "%1 %2 – %3 %4 %5", QString::number(a.day()), l.monthName(a.month(), QLocale::ShortFormat),
                     QString::number(b.day()), l.monthName(b.month(), QLocale::ShortFormat), QString::number(b.year()));
    return i18nc("a week over two years: 28 Dec 2026 – 3 Jan 2027", "%1 %2 %3 – %4 %5 %6", QString::number(a.day()),
                 l.monthName(a.month(), QLocale::ShortFormat), QString::number(a.year()), QString::number(b.day()),
                 l.monthName(b.month(), QLocale::ShortFormat), QString::number(b.year()));
}

QString Dates::dayName(int dayOfWeek, bool narrow) const
{
    return QLocale().standaloneDayName(dayOfWeek, narrow ? QLocale::ShortFormat : QLocale::LongFormat);
}

QString Dates::time(const QTime &t)
{
    return QLocale().toString(t, QLocale::ShortFormat);
}

QString Dates::timeText(int minute) const
{
    minute = qBound(0, minute, 24 * 60);
    return time(QTime((minute / 60) % 24, minute % 60));
}

QString Dates::hourText(int hour) const
{
    if (use24()) return time(QTime(hour % 24, 0));
    return QLocale().toString(QTime(hour % 24, 0), u"h AP"_s);
}

QString Dates::timeRange(const QDateTime &from, const QDateTime &to)
{
    if (from == to) return time(from.time());
    return i18nc("from – to, the times of an event", "%1 – %2", time(from.time()), time(to.time()));
}

QString Dates::parseDate(const QString &text) const
{
    const QString t = text.trimmed();
    if (t.isEmpty()) return {};
    QDate d = QDate::fromString(t, Qt::ISODate);
    const QLocale l;
    if (!d.isValid()) {
        QString f = l.dateFormat(QLocale::ShortFormat);
        if (!f.contains(u"yyyy"_s)) f.replace(u"yy"_s, u"yyyy"_s);
        d = l.toDate(t, f);
    }
    if (!d.isValid()) d = l.toDate(t, QLocale::ShortFormat);
    if (!d.isValid()) d = l.toDate(t, QLocale::LongFormat);
    if (!d.isValid()) {
        // 24.12.2026 or 24.12. (this year), whatever the locale
        static const QRegularExpression dotted(u"^(\\d{1,2})\\.(\\d{1,2})\\.(\\d{4})?$"_s);
        const auto m = dotted.match(t);
        if (m.hasMatch()) d = QDate(m.captured(3).isEmpty() ? now().date().year() : m.captured(3).toInt(), m.captured(2).toInt(), m.captured(1).toInt());
    }
    // a calendar, not a history book
    if (!d.isValid() || d.year() < 1900 || d.year() > 2200) return {};
    return iso(d);
}

int Dates::parseTime(const QString &text) const
{
    const QString t = text.trimmed().toLower();
    // 9, 9:30, 09.30, 930, 9am, 9:30 pm
    static const QRegularExpression re(u"^(\\d{1,2})(?:[:.h]?(\\d{2}))?\\s*(a|p|am|pm|a\\.m\\.|p\\.m\\.)?$"_s);
    const auto m = re.match(t);
    if (!m.hasMatch()) {
        const QTime parsed = QLocale().toTime(text.trimmed(), QLocale::ShortFormat);
        return parsed.isValid() ? parsed.hour() * 60 + parsed.minute() : -1;
    }
    int h = m.captured(1).toInt();
    const int min = m.captured(2).isEmpty() ? 0 : m.captured(2).toInt();
    const QString half = m.captured(3);
    if (!half.isEmpty()) {
        if (h < 1 || h > 12) return -1;
        if (half.startsWith(u'p') && h < 12) h += 12;
        if (half.startsWith(u'a') && h == 12) h = 0;
    }
    if (h > 23 || min > 59) return -1;
    return h * 60 + min;
}
