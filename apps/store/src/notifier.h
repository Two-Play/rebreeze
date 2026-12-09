/*
    The update watcher in the system tray (rebreeze-store --notifier,
    started with the session): looks for updates now and then, in the same
    way as the store's updates page, and shows an icon with their number
    while there are any. A click opens the store on its updates page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QTimer>

class KStatusNotifierItem;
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

private:
    void show();
    void openStore();
    bool storeOpen() const;

    Store *m_store;
    KStatusNotifierItem *m_item;
    QTimer m_timer; // the next regular check
    QTimer m_soon; // a check shortly after something changed
    QElapsedTimer m_since; // since the last check ended
};
