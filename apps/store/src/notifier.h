/*
    The update watcher in the system tray (rebreeze-store --notifier,
    started with the session): looks for updates as often and at the time
    the settings say (UpdatePolicy), in the same way as the store's updates
    page, and shows an icon with their number while there are any, or
    that a restart is due. With automatic updates on it downloads (and
    installs) them by itself, like Discover's unattended updates: through
    PackageKit, whose polkit rules allow updating to the active session
    without a password, so nothing needs root (no dnf-automatic, no system
    timer). Not while paused, nor on a metered connection unless allowed.
    A click opens the store on its updates page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QTimer>

class KStatusNotifierItem;
class QAction;
class Store;

class Notifier : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.StoreNotifier")
public:
    static const QString service;
    explicit Notifier(QObject *parent = nullptr);

public Q_SLOTS:
    // look for updates now (also "rebreeze-store --notifier" a second time)
    Q_SCRIPTABLE void check();

private Q_SLOTS:
    // PackageKit: the updates changed (also after our own refresh)
    void onUpdatesChanged();
    void onNotificationAction(uint id, const QString &action);

private:
    void show();
    // the automatic run after a regular check (metered: the connection is)
    void runAutomatic(bool metered);
    // the tray icon and pop-ups for the state now
    void showState();
    void openStore();
    bool storeOpen() const;
    // every few minutes: is the regular check due?
    void tick();
    // a pop-up for updates not shown before
    void notify(const QVariantMap &state);

    Store *m_store;
    KStatusNotifierItem *m_item;
    QTimer m_timer; // the next regular check
    QTimer m_soon; // a check shortly after something changed
    QElapsedTimer m_since; // since the last check ended
    bool m_scheduled = false; // the running check is the regular one
    bool m_automatic = false; // an automatic update runs
    QStringList m_notified; // updates a pop-up told about
    uint m_popup = 0;
    QAction *m_reboot = nullptr;
};
