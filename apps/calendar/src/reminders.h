/*
    Reminders: which events are about to start. Each event may ask for a
    reminder some minutes before its start (an iCalendar alarm). check()
    reports the ones that became due since the last check, also after
    the computer slept or the program was not running, as long as the
    event is not over yet; the time of the last check is kept in a small
    state file so nothing is reported twice.

    Showing them (a notification) is the app's part: see System.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>

class Store;

class Reminders : public QObject
{
    Q_OBJECT
    // what was reported, the newest last (the tests look at it)
    Q_PROPERTY(QVariantList sent READ sent NOTIFY sentChanged)
    // the next reminder in ms since 1970, 0: none in the next four weeks
    Q_PROPERTY(qint64 next READ next NOTIFY nextChanged)

public:
    // stateFile: where the time of the last check is kept; empty: the user's state folder
    explicit Reminders(Store *store, const QString &stateFile = QString(), QObject *parent = nullptr);

    QVariantList sent() const { return m_sent; }
    qint64 next() const { return m_next; }

    // reports what became due; called by the timer, after a jump of the
    // clock and when the calendars changed
    Q_INVOKABLE void check();

Q_SIGNALS:
    // an occurrence as Store::toMap gives it, with "text": when and where
    void due(const QVariantMap &occurrence);
    void sentChanged();
    void nextChanged();

private:
    void arm();
    qint64 readLast() const;
    void writeLast(qint64 ms) const;

    Store *m_store;
    QString m_stateFile;
    QVariantList m_sent;
    qint64 m_next = 0;
    QTimer m_timer;
    QTimer m_soon;
};
