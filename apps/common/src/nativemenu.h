/*
    A right-click menu as a real QMenu, like Dolphin's: a popup of its own
    that KWin places at the pointer and that may reach past the window. QML
    describes it as a list of entries:

        { id, text, icon, enabled, checkable, checked, bold, shortcut }
                                         icon: a theme icon's name, or a picture
                                         file (absolute path or file:// address)
        { id, text, radio: "group", checked }                 one of a choice
        { separator: true }
        { fileActions: [ urls ] }        the service menus (compress, …), as in Dolphin
                                         (added by the Files app, see addEntryHandler)
        { text, icon, enabled, items: [ …entries… ] }        a submenu
        { iconRow: [ { id, icon, text, label, enabled } ] }   large symbols side by side,
                                         named below (label, else text)

    and gets triggered(id) back.

    Part of ReBreeze.Ui.Native: every ReBreeze app uses it for context menus,
    button menus and the lists of drop-down boxes (the ReBreeze.Style
    ComboBox), so they all look alike: round corners, roomy entries, a soft
    filled hover, accent marks, blur when the window is see-through.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "rebreezeui_export.h"

#include <QObject>

#include <functional>
#include <QPointer>
#include <QQuickItem>
#include <QPointF>
#include <QVariant>

class QMenu;
class QQuickItem;

class REBREEZEUI_EXPORT NativeMenu : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool opened READ opened NOTIFY openedChanged)
    // what the last popup() was asked to show (tests): ids and the point in
    // the window
    Q_PROPERTY(QStringList lastIds READ lastIds NOTIFY openedChanged)
    Q_PROPERTY(QPointF lastPoint READ lastPoint NOTIFY openedChanged)
    // a see-through, blurred background; follows the shared Glass setting
    // (blur on) unless set
    Q_PROPERTY(bool translucent READ translucent WRITE setTranslucent NOTIFY translucentChanged)
    // drop-down lists: at least as wide as the box, and the chosen entry
    // placed over the box (QMenu::popup's atAction)
    Q_PROPERTY(int minimumWidth MEMBER m_minimumWidth NOTIFY layoutChanged)
    Q_PROPERTY(QString currentId MEMBER m_currentId NOTIFY layoutChanged)
    // the menu's right edge at the given point (menus of cards and buttons
    // at the right side of a page)
    Q_PROPERTY(bool rightAligned MEMBER m_rightAligned NOTIFY layoutChanged)

public:
    explicit NativeMenu(QObject *parent = nullptr);
    ~NativeMenu() override;

    bool opened() const;
    bool translucent() const;
    void setTranslucent(bool on);
    QStringList lastIds() const { return m_lastIds; }
    QPointF lastPoint() const { return m_lastPoint; }

    // shows the menu at x, y of item
    Q_INVOKABLE void popup(QQuickItem *item, qreal x, qreal y, const QVariantList &entries);
    // shows the menu where the pointer is (a right click on a list row)
    Q_INVOKABLE void popupAtCursor(QQuickItem *item, const QVariantList &entries);
    Q_INVOKABLE void close();
    // a button's menu: the same button again closes it (the click that
    // closes the open menu also reaches the button, it must not reopen it)
    Q_INVOKABLE void toggle(QQuickItem *item, qreal x, qreal y, const QVariantList &entries);
    // a picture of the last menu, without showing it (tests)
    Q_INVOKABLE bool saveImage(const QString &path, int submenu = -1);

    // Entries the library does not know (e.g. { fileActions } of the Files
    // app): a handler adds them to the menu and returns true, or returns false.
    using EntryHandler = std::function<bool(NativeMenu *, QMenu *, const QVariantMap &)>;
    static void addEntryHandler(const EntryHandler &handler);
    // for handlers: the look of a (sub)menu, and an id for lastIds
    void style(QMenu *menu);
    void noteId(const QString &id) { m_lastIds << id; }

Q_SIGNALS:
    void triggered(const QString &id);
    void openedChanged();
    void translucentChanged();
    void layoutChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void fill(QMenu *menu, const QVariantList &entries);
    void show(QQuickItem *item, QPointF scenePoint, const QVariantList &entries);

    QPointer<QMenu> m_menu;
    QStringList m_lastIds;
    QPointF m_lastPoint;
    bool m_translucent = false;
    bool m_translucentSet = false;
    int m_minimumWidth = 0;
    bool m_rightAligned = false;
    QString m_currentId;
    QAction *m_currentAction = nullptr;
    QPointer<QQuickItem> m_item;
    qint64 m_closedAt = 0;
};
