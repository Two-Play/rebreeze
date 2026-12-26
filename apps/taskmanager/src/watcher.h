/*
    The RAM watcher: runs without a window (rebreeze-taskmanager --watch,
    started with the session), checks the memory every few seconds and
    shows a notification when it is fuller than the limit (90 % by
    default). The notification names the biggest apps and opens the task
    manager. It goes away by itself once the memory is free again.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "appinfo.h"
#include "procscan.h"

#include <QObject>
#include <QTimer>

class Watcher : public QObject
{
    Q_OBJECT
public:
    explicit Watcher(QObject *parent = nullptr);

private Q_SLOTS:
    void check();
    void actionInvoked(uint id, const QString &action);
    void activationToken(uint id, const QString &token);
    void notificationClosed(uint id, uint reason);

private:
    QString biggestApps();
    void notify(double percent, const MemInfo &mem);
    void closeNotification();

    QTimer m_timer;
    ProcScanner m_scanner;
    AppInfo m_apps;
    uint m_notification = 0;
    bool m_notifyPending = false; // Notify sent, id not yet back
    bool m_warned = false;
    QString m_token;
};
