/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "tray.h"
#include "server.h"

#include <KLocalizedString>
#include <KStatusNotifierItem>

#include <QAction>
#include <QLocale>
#include <QTime>
#include <QMenu>

using namespace Qt::StringLiterals;

Tray::Tray(Server *server, QObject *parent)
    : QObject(parent)
    , m_server(server)
{
    m_item = new KStatusNotifierItem(u"rebreeze-notifications"_s, this);
    m_item->setCategory(KStatusNotifierItem::SystemServices);
    m_item->setStatus(KStatusNotifierItem::Active);
    m_item->setTitle(i18n("Notifications"));
    m_item->setStandardActionsEnabled(false);

    auto *menu = new QMenu;
    m_dnd = menu->addAction(QIcon::fromTheme(u"notifications-disabled"_s), i18n("Do not disturb"));
    m_dnd->setCheckable(true);
    connect(m_dnd, &QAction::triggered, this, [this](bool on) { m_server->setDoNotDisturb(on); });
    QAction *hour = menu->addAction(QIcon::fromTheme(u"chronometer"_s), i18n("Do not disturb for 1 hour"));
    connect(hour, &QAction::triggered, this, [this] { m_server->setDoNotDisturbFor(60); });
    QAction *clear = menu->addAction(QIcon::fromTheme(u"edit-clear-all"_s), i18n("Clear all notifications"));
    connect(clear, &QAction::triggered, this, [this] { m_server->clearAll(); });
    m_item->setContextMenu(menu);

    connect(m_item, &KStatusNotifierItem::activateRequested, this, [this] { activate(); });
    connect(server, &Server::unreadChanged, this, &Tray::update);
    connect(server, &Server::quietChanged, this, &Tray::update);
    connect(server->history(), &NotificationList::countChanged, this, &Tray::update);
    update();
}

void Tray::activate()
{
    setOpen(!m_open);
}

void Tray::setOpen(bool open)
{
    if (open == m_open) return;
    m_open = open;
    // what the centre shows is seen
    // (also when it closes: what came in meanwhile was in view)
    m_server->markRead();
    Q_EMIT openChanged();
}

void Tray::update()
{
    const int unread = m_server->unread();
    const int all = m_server->history()->rowCount();
    m_iconName = m_server->quiet() ? u"notifications-disabled"_s : unread > 0 ? u"notifications-new"_s : u"notifications"_s;
    QString sub;
    if (m_server->doNotDisturb() && m_server->doNotDisturbUntil().isValid()) {
        sub = i18n("Do not disturb until %1", QLocale().toString(m_server->doNotDisturbUntil().time(), QLocale::ShortFormat));
    } else if (m_server->doNotDisturb()) sub = i18n("Do not disturb is on");
    else if (m_server->scheduledQuiet()) {
        sub = i18n("Quiet hours until %1", QLocale().toString(QTime(m_server->scheduleTo() / 60, m_server->scheduleTo() % 60), QLocale::ShortFormat));
    }
    else if (m_server->inhibitedByApps()) sub = i18n("Paused by an app");
    else if (unread > 0) sub = i18np("1 new notification", "%1 new notifications", unread);
    else if (all > 0) sub = i18np("1 notification", "%1 notifications", all);
    else sub = i18n("No new notifications");
    m_toolTip = sub;
    if (m_item) {
        m_item->setIconByName(m_iconName);
        m_item->setToolTip(m_iconName, i18n("Notifications"), sub);
    }
    if (m_dnd) m_dnd->setChecked(m_server->doNotDisturb());
    Q_EMIT changed();
}
