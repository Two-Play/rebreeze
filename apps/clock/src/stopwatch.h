/*
    The stopwatch: start, stop, laps with lap and total (split) time in
    hundredths of a second, the best and the worst lap marked. It runs on
    the steady clock, so setting the time does not change it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class Stopwatch : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY changed)
    // started at least once since the last reset
    Q_PROPERTY(bool started READ started NOTIFY changed)
    // newest first: {number, lap, split, lapText, splitText, best, worst}
    Q_PROPERTY(QVariantList laps READ laps NOTIFY changed)
    Q_PROPERTY(int lapCount READ lapCount NOTIFY changed)

public:
    explicit Stopwatch(QObject *parent = nullptr);

    bool running() const { return m_running; }
    bool started() const { return m_running || m_stored > 0; }
    QVariantList laps() const;
    int lapCount() const { return int(m_splits.size()); }

    Q_INVOKABLE qint64 elapsed() const;
    Q_INVOKABLE qint64 currentLap() const;
    Q_INVOKABLE QString text(qint64 ms) const;
    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void toggle();
    Q_INVOKABLE void lap();
    Q_INVOKABLE void reset();
    // a table of the laps, oldest first, for the clipboard
    Q_INVOKABLE QString lapsText() const;

Q_SIGNALS:
    void changed();

private:
    bool m_running = false;
    qint64 m_since = 0;   // steady clock at the last start
    qint64 m_stored = 0;  // time before the last start
    QList<qint64> m_splits;
};
