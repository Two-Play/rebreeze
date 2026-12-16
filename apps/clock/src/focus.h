/*
    Focus sessions: work, a short break, work … and a long break after a
    number of rounds, with a daily goal of work sessions. The lengths come
    from the settings; today's count is kept in rebreeze-clockrc, [Focus].

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QTimer>

class Focus : public QObject
{
    Q_OBJECT
    // "work", "break" or "longBreak"
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(bool running READ running NOTIFY changed)
    // the session was started and not reset
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(qint64 remaining READ remaining NOTIFY ticked)
    Q_PROPERTY(qint64 total READ total NOTIFY changed)
    Q_PROPERTY(QString remainingText READ remainingText NOTIFY ticked)
    // 1 … rounds: the work session within the cycle
    Q_PROPERTY(int round READ round NOTIFY changed)
    Q_PROPERTY(int doneToday READ doneToday NOTIFY changed)
    Q_PROPERTY(qint64 nextDue READ nextDue NOTIFY changed)

public:
    explicit Focus(QObject *parent = nullptr);

    QString phase() const { return m_phase; }
    bool running() const { return m_endsAt > 0; }
    bool active() const { return m_active; }
    qint64 remaining() const;
    qint64 total() const;
    QString remainingText() const;
    int round() const { return m_round; }
    int doneToday() const;
    qint64 nextDue() const { return m_endsAt; }

    Q_INVOKABLE void start();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void toggle();
    // ends the phase now, without counting it
    Q_INVOKABLE void skip();
    Q_INVOKABLE void reset();

public Q_SLOTS:
    void check();

Q_SIGNALS:
    void changed();
    void ticked();
    // a phase ran out: the one that ended and the next
    void phaseEnded(const QString &ended, const QString &next);

private:
    void advance(bool counted);
    qint64 lengthOf(const QString &phase) const;
    void save();

    QString m_phase = QStringLiteral("work");
    bool m_active = false;
    qint64 m_endsAt = 0;
    qint64 m_left = -1; // paused: what was left; -1 the whole phase
    int m_round = 1;
    QTimer m_ticker;
};
