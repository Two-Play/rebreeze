/*
    The alarms: a time of day, a name, the days it repeats on (none: once),
    a sound, the snooze length and on/off. Kept in rebreeze-clockrc,
    [Alarms][<id>].

    Each alarm knows the next moment it rings (next), in the local time
    zone, so a change of daylight saving time moves it with the clock: an
    alarm at 02:30 on the night the clocks go forward rings at 03:30, on
    the night they go back it rings once, at the first 02:30.

    check() compares with the clock (ClockSource): an alarm that is due
    starts ringing (startedRinging), one more than an hour late (the
    computer was off) is reported as missed instead. A ringing alarm is
    snoozed or dismissed, or falls silent by itself after the ring length
    of the settings.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QTimeZone>

class AlarmModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    // the alarms ringing now: {alarmId, name, due, timeText, sound, snooze}
    Q_PROPERTY(QVariantList ringing READ ringing NOTIFY ringingChanged)
    // the next alarm (ms since 1970), 0 if none is on
    Q_PROPERTY(qint64 nextDue READ nextDue NOTIFY scheduleChanged)
    // the next time an alarm goes off (for the display; nextDue also holds the end of ringing)
    Q_PROPERTY(qint64 nextAlarm READ nextAlarm NOTIFY scheduleChanged)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        HourRole,
        MinuteRole,
        NameRole,
        DaysRole,
        SoundRole,
        SnoozeRole,
        EnabledRole,
        NextRole,
        SnoozedRole,
        DaysTextRole,
    };
    // the days of the week as bits, Monday first
    enum Day { Monday = 1, Tuesday = 2, Wednesday = 4, Thursday = 8, Friday = 16, Saturday = 32, Sunday = 64 };
    static constexpr int Weekdays = 31, Weekend = 96, EveryDay = 127;
    // later than this, an alarm is missed rather than rung
    static constexpr qint64 LateLimit = 60 * 60 * 1000;

    explicit AlarmModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // the first moment after `after` the alarm rings, in that time zone
    static qint64 nextRing(int hour, int minute, int days, qint64 after, const QTimeZone &zone);
    Q_INVOKABLE static QString daysText(int days);
    // when an alarm with these values would ring next, from now
    Q_INVOKABLE qint64 preview(int hour, int minute, int days) const;
    // the days of the week in the language's order: [{day (bit), name}]
    Q_INVOKABLE static QVariantList weekDays();

    Q_INVOKABLE QString add(int hour, int minute, const QString &name, int days, const QString &sound, int snooze);
    // keys as the roles: hour, minute, name, days, sound, snooze, enabled
    Q_INVOKABLE void update(const QString &id, const QVariantMap &values);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void setEnabled(const QString &id, bool enabled);
    Q_INVOKABLE QVariantMap get(const QString &id) const;
    Q_INVOKABLE int indexOf(const QString &id) const;

    Q_INVOKABLE void snooze(const QString &id);
    Q_INVOKABLE void dismiss(const QString &id);
    Q_INVOKABLE bool isRinging(const QString &id) const;

    QVariantList ringing() const { return m_ringing; }
    qint64 nextDue() const;
    qint64 nextAlarm() const;

public Q_SLOTS:
    // rings what is due; call it when the clock ticks or jumps
    void check();

Q_SIGNALS:
    void countChanged();
    void ringingChanged();
    void scheduleChanged();
    void startedRinging(const QString &id);
    // dismissed, snoozed or fallen silent
    void stoppedRinging(const QString &id, bool silenced);
    // due while the computer was off or asleep for long
    void missed(const QString &id, const QString &name, qint64 due);

private:
    struct Alarm {
        QString id;
        int hour = 7, minute = 0;
        QString name;
        int days = 0;
        QString sound;
        int snooze = 10;
        bool enabled = true;
        qint64 next = 0;
        qint64 snoozedUntil = 0;
    };
    void load();
    void save(const Alarm &a);
    void saveOrder();
    void reschedule(Alarm &a, qint64 after);
    void ring(const Alarm &a, qint64 due);
    void stopRinging(const QString &id, bool silenced);
    void changedRow(int row);
    void zoneMayHaveChanged();

    QString m_zone;
    QList<Alarm> m_alarms;
    QVariantList m_ringing;
};
