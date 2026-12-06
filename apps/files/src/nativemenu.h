/*
    A right-click menu as a real QMenu, like Dolphin's: a popup of its own
    that KWin places at the pointer and that may reach past the window. QML
    describes it as a list of entries:

        { id, text, icon, enabled, checkable, checked, bold, shortcut }
        { id, text, radio: "group", checked }                 one of a choice
        { separator: true }
        { fileActions: [ urls ] }        the service menus (compress, …), as in Dolphin
        { text, icon, enabled, items: [ …entries… ] }        a submenu
        { iconRow: [ { id, icon, text, enabled } ] }          a row of symbols

    and gets triggered(id) back.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QQuickItem>
#include <QPointF>
#include <QVariant>

class QMenu;
class QQuickItem;

class NativeMenu : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool opened READ opened NOTIFY openedChanged)
    // what the last popup() was asked to show (tests): ids and the point in
    // the window
    Q_PROPERTY(QStringList lastIds READ lastIds NOTIFY openedChanged)
    Q_PROPERTY(QPointF lastPoint READ lastPoint NOTIFY openedChanged)
    // a see-through, blurred background, like the window's
    Q_PROPERTY(bool translucent MEMBER m_translucent NOTIFY translucentChanged)

public:
    explicit NativeMenu(QObject *parent = nullptr);
    ~NativeMenu() override;

    bool opened() const;
    QStringList lastIds() const { return m_lastIds; }
    QPointF lastPoint() const { return m_lastPoint; }

    // shows the menu at x, y of item
    Q_INVOKABLE void popup(QQuickItem *item, qreal x, qreal y, const QVariantList &entries);
    Q_INVOKABLE void close();
    // a button's menu: the same button again closes it (the click that
    // closes the open menu also reaches the button, it must not reopen it)
    Q_INVOKABLE void toggle(QQuickItem *item, qreal x, qreal y, const QVariantList &entries);
    // a picture of the last menu, without showing it (tests)
    Q_INVOKABLE bool saveImage(const QString &path, int submenu = -1);

Q_SIGNALS:
    void triggered(const QString &id);
    void openedChanged();
    void translucentChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void fill(QMenu *menu, const QVariantList &entries);
    void style(QMenu *menu);

    QPointer<QMenu> m_menu;
    QStringList m_lastIds;
    QPointF m_lastPoint;
    bool m_translucent = false;
    QPointer<QQuickItem> m_item;
    qint64 m_closedAt = 0;
};
