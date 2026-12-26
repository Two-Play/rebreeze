/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "alarms.h"
#include "clocksource.h"
#include "config.h"

#include <KConfigGroup>
#include <KLocalizedString>

#include <QLocale>
#include <QUuid>

#include <algorithm>

using namespace Qt::StringLiterals;

AlarmModel::AlarmModel(QObject *parent)
    : QAbstractListModel(parent)
{
    load();
    // the clock ticks: ring what is due; it jumped: everything again
    connect(ClockSource::instance(), &ClockSource::tick, this, &AlarmModel::check);
    connect(ClockSource::instance(), &ClockSource::jumped, this, &AlarmModel::zoneMayHaveChanged);
    // the ring length may change
    connect(Config::instance(), &Config::changed, this, &AlarmModel::scheduleChanged);
    // no check() here: the first one is main's, once the surface is connected
    // (else what is due at the start rings with nobody to show it)
}

void AlarmModel::zoneMayHaveChanged()
{
    // the time zone was changed: the stored times of the next rings are
    // those of the old zone
    const QString zone = ClockSource::instance()->zoneId();
    if (zone != m_zone) {
        m_zone = zone;
        Config::instance()->file()->group(u"Alarms"_s).writeEntry("Zone", zone);
        const qint64 now = ClockSource::instance()->nowMs();
        for (int row = 0; row < m_alarms.size(); ++row) {
            Alarm &a = m_alarms[row];
            if (!a.enabled) continue;
            reschedule(a, now);
            save(a);
            changedRow(row);
        }
        Q_EMIT scheduleChanged();
    }
    check();
}

int AlarmModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_alarms.size());
}

QHash<int, QByteArray> AlarmModel::roleNames() const
{
    return {{IdRole, "alarmId"}, {HourRole, "hour"},       {MinuteRole, "minute"},   {NameRole, "name"},
            {DaysRole, "days"},  {SoundRole, "sound"},     {SnoozeRole, "snooze"},   {EnabledRole, "active"},
            {NextRole, "next"},  {SnoozedRole, "snoozed"}, {DaysTextRole, "daysText"}};
}

QVariant AlarmModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_alarms.size()) return {};
    const Alarm &a = m_alarms.at(index.row());
    switch (role) {
    case IdRole: return a.id;
    case HourRole: return a.hour;
    case MinuteRole: return a.minute;
    case NameRole: return a.name;
    case DaysRole: return a.days;
    case SoundRole: return a.sound;
    case SnoozeRole: return a.snooze;
    case EnabledRole: return a.enabled;
    case NextRole: {
        if (a.snoozedUntil > 0) return a.snoozedUntil;
        return a.enabled ? a.next : 0;
    }
    case SnoozedRole: return a.snoozedUntil > 0;
    case DaysTextRole: return daysText(a.days);
    }
    return {};
}

// ---- when ---------------------------------------------------------------------

qint64 AlarmModel::nextRing(int hour, int minute, int days, qint64 after, const QTimeZone &zone)
{
    const QDate start = QDateTime::fromMSecsSinceEpoch(after, zone).date();
    // a day more than a week: the alarm may already be past today
    for (int d = 0; d <= 8; ++d) {
        const QDate date = start.addDays(d);
        if (days != 0 && !(days & (1 << (date.dayOfWeek() - 1)))) continue;
        // a time the clocks skip (02:30 when they go forward) counts as
        // if they had not: an hour later; a time that comes twice counts
        // the first time
        const QDateTime t(date, QTime(hour, minute), zone, QDateTime::TransitionResolution::RelativeToBefore);
        const qint64 ms = t.toMSecsSinceEpoch();
        if (ms > after) return ms;
    }
    return 0;
}

QString AlarmModel::daysText(int days)
{
    days &= EveryDay;
    if (days == 0) return i18nc("an alarm that does not repeat", "Once");
    if (days == EveryDay) return i18n("Every day");
    if (days == Weekdays) return i18n("Weekdays");
    if (days == Weekend) return i18n("Weekends");
    QStringList names;
    const QLocale locale;
    // in the order of the language's week
    const int first = int(locale.firstDayOfWeek());
    for (int i = 0; i < 7; ++i) {
        const int dow = (first - 1 + i) % 7 + 1;
        if (days & (1 << (dow - 1))) names << locale.dayName(dow, QLocale::ShortFormat);
    }
    return names.join(u", "_s);
}

qint64 AlarmModel::preview(int hour, int minute, int days) const
{
    return nextRing(hour, minute, days & EveryDay, ClockSource::instance()->nowMs(), ClockSource::instance()->zone());
}

QVariantList AlarmModel::weekDays()
{
    QVariantList out;
    const QLocale locale;
    const int first = int(locale.firstDayOfWeek());
    for (int i = 0; i < 7; ++i) {
        const int dow = (first - 1 + i) % 7 + 1;
        out << QVariantMap{{u"day"_s, 1 << (dow - 1)}, {u"name"_s, locale.dayName(dow, QLocale::ShortFormat)}, {u"longName"_s, locale.dayName(dow)}};
    }
    return out;
}

qint64 AlarmModel::nextAlarm() const
{
    qint64 best = 0;
    for (const Alarm &a : m_alarms) {
        for (const qint64 t : {a.snoozedUntil, a.enabled ? a.next : 0}) {
            if (t > 0 && (best == 0 || t < best)) best = t;
        }
    }
    return best;
}

qint64 AlarmModel::nextDue() const
{
    qint64 best = 0;
    auto take = [&best](qint64 t) {
        if (t > 0 && (best == 0 || t < best)) best = t;
    };
    for (const Alarm &a : m_alarms) {
        take(a.snoozedUntil);
        if (a.enabled) take(a.next);
    }
    // a ringing alarm falls silent at its time
    const qint64 ringFor = qint64(Config::instance()->ringMinutes()) * 60000;
    for (const QVariant &v : m_ringing) take(v.toMap().value(u"since"_s).toLongLong() + ringFor);
    return best;
}

void AlarmModel::reschedule(Alarm &a, qint64 after)
{
    a.next = a.enabled ? nextRing(a.hour, a.minute, a.days, after, ClockSource::instance()->zone()) : 0;
}

void AlarmModel::check()
{
    const qint64 now = ClockSource::instance()->nowMs();
    bool schedule = false;
    for (int row = 0; row < m_alarms.size(); ++row) {
        Alarm &a = m_alarms[row];
        bool rowChanged = false;
        if (a.snoozedUntil > 0 && a.snoozedUntil <= now) {
            const qint64 due = a.snoozedUntil;
            a.snoozedUntil = 0;
            rowChanged = true;
            ring(a, due);
        }
        if (a.enabled && a.next > 0 && a.next <= now) {
            const qint64 due = a.next;
            if (a.days == 0) {
                // once: off after it rang
                a.enabled = false;
                a.next = 0;
            } else {
                reschedule(a, now);
            }
            rowChanged = true;
            if (now - due > LateLimit) Q_EMIT missed(a.id, a.name, due);
            else ring(a, due);
        }
        if (a.enabled && a.next == 0) {
            reschedule(a, now);
            rowChanged = true;
        }
        if (rowChanged) {
            save(a);
            changedRow(row);
            schedule = true;
        }
    }
    // nobody answered
    const qint64 ringFor = qint64(Config::instance()->ringMinutes()) * 60000;
    const QVariantList ringing = m_ringing;
    for (const QVariant &v : ringing) {
        const QVariantMap r = v.toMap();
        if (r.value(u"since"_s).toLongLong() + ringFor <= now) {
            stopRinging(r.value(u"alarmId"_s).toString(), true);
            schedule = true;
        }
    }
    if (schedule) Q_EMIT scheduleChanged();
}

void AlarmModel::ring(const Alarm &a, qint64 due)
{
    if (isRinging(a.id)) return;
    const QDateTime t = ClockSource::instance()->toLocal(due);
    m_ringing << QVariantMap{
        {u"alarmId"_s, a.id},
        {u"name"_s, a.name},
        {u"due"_s, due},
        {u"hour"_s, a.hour},
        {u"minute"_s, a.minute},
        {u"sound"_s, a.sound},
        {u"snooze"_s, a.snooze},
        {u"since"_s, ClockSource::instance()->nowMs()},
        {u"late"_s, ClockSource::instance()->nowMs() - due > 120000},
        {u"timeText"_s, Format::time(t, Config::instance()->use24())},
    };
    Q_EMIT ringingChanged();
    Q_EMIT startedRinging(a.id);
}

bool AlarmModel::isRinging(const QString &id) const
{
    return std::any_of(m_ringing.cbegin(), m_ringing.cend(), [&id](const QVariant &v) {
        return v.toMap().value(u"alarmId"_s).toString() == id;
    });
}

void AlarmModel::stopRinging(const QString &id, bool silenced)
{
    for (int i = 0; i < m_ringing.size(); ++i) {
        if (m_ringing.at(i).toMap().value(u"alarmId"_s).toString() != id) continue;
        m_ringing.removeAt(i);
        Q_EMIT ringingChanged();
        Q_EMIT stoppedRinging(id, silenced);
        return;
    }
}

void AlarmModel::snooze(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Alarm &a = m_alarms[row];
    a.snoozedUntil = ClockSource::instance()->nowMs() + qint64(std::max(1, a.snooze)) * 60000;
    save(a);
    stopRinging(id, false);
    changedRow(row);
    Q_EMIT scheduleChanged();
}

void AlarmModel::dismiss(const QString &id)
{
    const int row = indexOf(id);
    if (row >= 0 && m_alarms[row].snoozedUntil > 0) {
        m_alarms[row].snoozedUntil = 0;
        save(m_alarms[row]);
        changedRow(row);
        Q_EMIT scheduleChanged();
    }
    stopRinging(id, false);
}

// ---- edits ----------------------------------------------------------------------

QString AlarmModel::add(int hour, int minute, const QString &name, int days, const QString &sound, int snooze)
{
    Alarm a;
    a.id = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
    a.hour = std::clamp(hour, 0, 23);
    a.minute = std::clamp(minute, 0, 59);
    a.name = name;
    a.days = days & EveryDay;
    a.sound = sound;
    a.snooze = std::clamp(snooze, 0, 60);
    reschedule(a, ClockSource::instance()->nowMs());
    // sorted by the time of day
    int row = 0;
    while (row < m_alarms.size() && m_alarms.at(row).hour * 60 + m_alarms.at(row).minute <= a.hour * 60 + a.minute) ++row;
    beginInsertRows({}, row, row);
    m_alarms.insert(row, a);
    endInsertRows();
    save(a);
    saveOrder();
    Q_EMIT countChanged();
    Q_EMIT scheduleChanged();
    return a.id;
}

void AlarmModel::update(const QString &id, const QVariantMap &values)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Alarm &a = m_alarms[row];
    if (values.contains(u"hour"_s)) a.hour = std::clamp(values.value(u"hour"_s).toInt(), 0, 23);
    if (values.contains(u"minute"_s)) a.minute = std::clamp(values.value(u"minute"_s).toInt(), 0, 59);
    if (values.contains(u"name"_s)) a.name = values.value(u"name"_s).toString();
    if (values.contains(u"days"_s)) a.days = values.value(u"days"_s).toInt() & EveryDay;
    if (values.contains(u"sound"_s)) a.sound = values.value(u"sound"_s).toString();
    if (values.contains(u"snooze"_s)) a.snooze = std::clamp(values.value(u"snooze"_s).toInt(), 0, 60);
    // an edited alarm is meant to ring
    a.enabled = values.value(u"enabled"_s, true).toBool();
    a.snoozedUntil = 0;
    reschedule(a, ClockSource::instance()->nowMs());
    save(a);
    changedRow(row);
    Q_EMIT scheduleChanged();
}

void AlarmModel::remove(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    stopRinging(id, false);
    beginRemoveRows({}, row, row);
    m_alarms.removeAt(row);
    endRemoveRows();
    Config::instance()->file()->group(u"Alarms"_s).group(id).deleteGroup();
    saveOrder();
    Q_EMIT countChanged();
    Q_EMIT scheduleChanged();
}

void AlarmModel::setEnabled(const QString &id, bool enabled)
{
    const int row = indexOf(id);
    if (row < 0 || m_alarms[row].enabled == enabled) return;
    Alarm &a = m_alarms[row];
    a.enabled = enabled;
    if (!enabled) a.snoozedUntil = 0;
    // switched off while ringing: the ringing stops too
    if (!enabled) stopRinging(id, false);
    reschedule(a, ClockSource::instance()->nowMs());
    save(a);
    changedRow(row);
    Q_EMIT scheduleChanged();
}

QVariantMap AlarmModel::get(const QString &id) const
{
    const int row = indexOf(id);
    if (row < 0) return {};
    QVariantMap m;
    const auto names = roleNames();
    for (auto it = names.cbegin(); it != names.cend(); ++it) m.insert(QString::fromUtf8(it.value()), data(index(row), it.key()));
    return m;
}

int AlarmModel::indexOf(const QString &id) const
{
    for (int i = 0; i < m_alarms.size(); ++i)
        if (m_alarms.at(i).id == id) return i;
    return -1;
}

void AlarmModel::changedRow(int row)
{
    const QModelIndex i = index(row);
    Q_EMIT dataChanged(i, i);
}

// ---- file -------------------------------------------------------------------------

void AlarmModel::load()
{
    const KConfigGroup all = Config::instance()->file()->group(u"Alarms"_s);
    QStringList order = all.readEntry("Order", QStringList());
    for (const QString &g : all.groupList())
        if (!order.contains(g)) order << g;
    // the zone the stored next rings were computed in (none: an old file)
    m_zone = ClockSource::instance()->zoneId();
    const bool otherZone = all.hasKey("Zone") && all.readEntry("Zone", QString()) != m_zone;
    Config::instance()->file()->group(u"Alarms"_s).writeEntry("Zone", m_zone);
    for (const QString &id : std::as_const(order)) {
        if (!all.hasGroup(id)) continue;
        const KConfigGroup g = all.group(id);
        Alarm a;
        a.id = id;
        a.hour = std::clamp(g.readEntry("Hour", 7), 0, 23);
        a.minute = std::clamp(g.readEntry("Minute", 0), 0, 59);
        a.name = g.readEntry("Name", QString());
        a.days = g.readEntry("Days", 0) & EveryDay;
        a.sound = g.readEntry("Sound", QString());
        a.snooze = std::clamp(g.readEntry("Snooze", 10), 0, 60);
        a.enabled = g.readEntry("Enabled", true);
        // as stored: one due while the app was not running rings now (or is missed)
        a.next = a.enabled && !otherZone ? g.readEntry("Next", qint64(0)) : 0;
        a.snoozedUntil = g.readEntry("SnoozedUntil", qint64(0));
        m_alarms << a;
    }
}

void AlarmModel::save(const Alarm &a)
{
    KConfigGroup g = Config::instance()->file()->group(u"Alarms"_s).group(a.id);
    g.writeEntry("Hour", a.hour);
    g.writeEntry("Minute", a.minute);
    g.writeEntry("Name", a.name);
    g.writeEntry("Days", a.days);
    g.writeEntry("Sound", a.sound);
    g.writeEntry("Snooze", a.snooze);
    g.writeEntry("Enabled", a.enabled);
    g.writeEntry("Next", a.next);
    g.writeEntry("SnoozedUntil", a.snoozedUntil);
    Config::instance()->file()->sync();
}

void AlarmModel::saveOrder()
{
    QStringList ids;
    for (const Alarm &a : std::as_const(m_alarms)) ids << a.id;
    Config::instance()->file()->group(u"Alarms"_s).writeEntry("Order", ids);
    Config::instance()->file()->sync();
}
