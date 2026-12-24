/*
    The timers: any number, each with a name and a length, running at the
    same time. Each counts down to a moment on the wall clock (endsAt),
    so it keeps going while the window is closed or the computer sleeps,
    and rings (finished) when that moment has come. Kept in
    rebreeze-clockrc, [Timers][<id>].

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QTimer>

class TimerModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(int runningCount READ runningCount NOTIFY stateChanged)
    Q_PROPERTY(int ringingCount READ ringingCount NOTIFY stateChanged)
    Q_PROPERTY(qint64 nextDue READ nextDue NOTIFY stateChanged)

public:
    enum State { Idle, Running, Paused, Ringing };
    Q_ENUM(State)
    enum Roles {
        IdRole = Qt::UserRole + 1,
        NameRole,
        DurationRole,
        TotalRole,
        RemainingRole,
        StateRole,
        ProgressRole,
        RemainingTextRole,
        EndsAtRole,
    };

    explicit TimerModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // a quick length: an unused unnamed timer of that length starts again, else a new one
    Q_INVOKABLE QString addQuick(qint64 durationMs);
    Q_INVOKABLE QString add(const QString &name, qint64 durationMs, bool start = false);
    Q_INVOKABLE void start(const QString &id);
    Q_INVOKABLE void pause(const QString &id);
    Q_INVOKABLE void reset(const QString &id);
    // a minute more; a ringing timer runs again for a minute
    Q_INVOKABLE void addMinute(const QString &id);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void rename(const QString &id, const QString &name);
    Q_INVOKABLE void setDuration(const QString &id, qint64 durationMs);
    Q_INVOKABLE QVariantMap get(const QString &id) const;
    Q_INVOKABLE int indexOf(const QString &id) const;
    // "5 min", "1 h 30 min": the name of a timer without one
    Q_INVOKABLE static QString durationText(qint64 ms);

    int runningCount() const;
    int ringingCount() const;
    qint64 nextDue() const;

public Q_SLOTS:
    void check();

Q_SIGNALS:
    void countChanged();
    void stateChanged();
    void finished(const QString &id, const QString &name);
    // stopped ringing: reset, started again, removed
    void silenced(const QString &id);

private:
    struct Timer {
        QString id;
        QString name;
        qint64 duration = 0;
        qint64 total = 0;      // with the minutes added
        qint64 remaining = 0;  // while not running
        qint64 endsAt = 0;     // while running, wall clock
        State state = Idle;
    };
    qint64 remainingOf(const Timer &t) const;
    void save(const Timer &t);
    void saveOrder();
    void load();
    void changedRow(int row);
    void setState(Timer &t, State s);
    void updateTicking();

    QList<Timer> m_timers;
    QTimer m_ticker;
};
