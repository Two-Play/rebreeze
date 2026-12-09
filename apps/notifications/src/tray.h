/*
    The bell in the system tray (a StatusNotifierItem, id
    "rebreeze-notifications"): a dot when there are notifications not seen
    yet, crossed out while it is quiet (do not disturb). A click opens the
    notification centre, the menu switches do not disturb and clears all.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>

class KStatusNotifierItem;
class QAction;
class Server;

class Tray : public QObject
{
    Q_OBJECT
    // the notification centre is open
    Q_PROPERTY(bool open READ open WRITE setOpen NOTIFY openChanged)
    // what the tray shows (tests)
    Q_PROPERTY(QString iconName READ iconName NOTIFY changed)
    Q_PROPERTY(QString toolTip READ toolTip NOTIFY changed)

public:
    explicit Tray(Server *server, QObject *parent = nullptr);

    bool open() const { return m_open; }
    void setOpen(bool open);
    QString iconName() const { return m_iconName; }
    QString toolTip() const { return m_toolTip; }

    // a click on the bell (tests)
    Q_INVOKABLE void activate();

Q_SIGNALS:
    void openChanged();
    void changed();

private:
    void update();

    Server *m_server;
    QPointer<KStatusNotifierItem> m_item;
    QAction *m_dnd = nullptr;
    bool m_open = false;
    QString m_iconName;
    QString m_toolTip;
};
