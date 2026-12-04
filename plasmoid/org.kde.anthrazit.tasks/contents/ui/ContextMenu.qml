/*
    Rechtsklick-Menü einer Schaltfläche. Wird bei jedem Öffnen neu erzeugt
    (die Sprunglisten und zuletzt verwendeten Dateien ändern sich) und beim
    Schließen wieder entfernt.

    Aufbau wie bei KDE / Windows 11:
      App-Aktionen (Sprungliste, z. B. „Neues privates Fenster“)
      Orte (Dateimanager) und zuletzt verwendete Dateien
      ───
      Neues Fenster · Anheften/Lösen
      ───
      Mehr ▸ (Verschieben, Größe, im Vordergrund, Vollbild, alle Arbeitsflächen)
      Minimieren · Maximieren · Schließen

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

PlasmaExtras.Menu {
    id: menu

    required property Item task
    required property var tasksModel
    required property var modelIndex
    property var kde: null          // KdeBackend.qml oder null

    readonly property var m: task.model
    readonly property url launcherUrl: task.launcherUrl
    readonly property bool hasLauncher: launcherUrl.toString() !== ""
    readonly property bool isWindow: task.isWindow
    readonly property bool isGroup: task.isGroup

    visualParent: task
    placement: {
        switch (Plasmoid.location) {
        case PlasmaCore.Types.TopEdge: return PlasmaExtras.Menu.BottomPosedLeftAlignedPopup;
        case PlasmaCore.Types.LeftEdge: return PlasmaExtras.Menu.RightPosedTopAlignedPopup;
        case PlasmaCore.Types.RightEdge: return PlasmaExtras.Menu.LeftPosedTopAlignedPopup;
        default: return PlasmaExtras.Menu.TopPosedLeftAlignedPopup;
        }
    }
    minimumWidth: task.width

    onStatusChanged: {
        if (status === PlasmaExtras.Menu.Closed) {
            Qt.callLater(menu.destroy);
        }
    }

    function show() {
        loadDynamicItems();
        openRelative();
    }

    // ---- Sprungliste, Orte, zuletzt verwendet ---------------------------------
    // (als Eigenschaft: direkte Kinder des Menüs dürfen nur Einträge sein)
    property Component dynamicItem: Component {
        PlasmaExtras.MenuItem {}
    }

    function addActions(actions, title) {
        if (!actions || actions.length === 0) return false;
        if (title) {
            menu.addMenuItem(dynamicItem.createObject(menu, { section: true, text: title }), firstStaticItem);
        }
        for (let i = 0; i < actions.length; ++i) {
            const a = actions[i];
            const item = dynamicItem.createObject(menu, { action: a });
            menu.addMenuItem(item, firstStaticItem);
        }
        return true;
    }

    function loadDynamicItems() {
        if (!kde || !hasLauncher) return;
        const b = kde.backend;
        let any = false;
        any = addActions(b.jumpListActions(launcherUrl, menu), "") || any;
        any = addActions(b.placesActions(launcherUrl, false, menu), i18n("Orte")) || any;
        any = addActions(b.recentDocumentActions(launcherUrl, menu), i18n("Zuletzt verwendet")) || any;
        if (any) {
            const sep = dynamicItem.createObject(menu, { separator: true });
            menu.addMenuItem(sep, firstStaticItem);
        }
    }

    // ---- Feste Einträge -------------------------------------------------------
    PlasmaExtras.MenuItem {
        id: firstStaticItem
        text: i18n("Neues Fenster")
        icon: "window-new"
        visible: menu.m.CanLaunchNewInstance === true && !menu.task.isLauncher
        onClicked: menu.tasksModel.requestNewInstance(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.task.isLauncher ? i18n("Starten") : ""
        icon: "media-playback-start"
        visible: menu.task.isLauncher
        onClicked: menu.tasksModel.requestActivate(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.task.pinned ? i18n("Von der Taskleiste lösen") : i18n("An die Taskleiste anheften")
        icon: menu.task.pinned ? "window-unpin" : "window-pin"
        visible: menu.hasLauncher
        onClicked: menu.task.pinned ? menu.tasksModel.requestRemoveLauncher(menu.launcherUrl)
                                    : menu.tasksModel.requestAddLauncher(menu.launcherUrl)
    }

    PlasmaExtras.MenuItem {
        separator: true
        visible: menu.isWindow
    }

    PlasmaExtras.MenuItem {
        id: moreItem
        text: i18n("Mehr")
        icon: "view-more-symbolic"
        visible: menu.isWindow && !menu.isGroup

        readonly property PlasmaExtras.Menu moreMenu: PlasmaExtras.Menu {
            visualParent: moreItem.action

            PlasmaExtras.MenuItem {
                text: i18n("Verschieben")
                icon: "transform-move"
                enabled: menu.m.IsMovable === true
                onClicked: menu.tasksModel.requestMove(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Größe ändern")
                icon: "transform-scale"
                enabled: menu.m.IsResizable === true
                onClicked: menu.tasksModel.requestResize(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Immer im Vordergrund")
                icon: "window-keep-above"
                checkable: true
                checked: menu.m.IsKeepAbove === true
                onClicked: menu.tasksModel.requestToggleKeepAbove(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Vollbild")
                icon: "view-fullscreen"
                checkable: true
                checked: menu.m.IsFullScreen === true
                enabled: menu.m.IsFullScreenable === true
                onClicked: menu.tasksModel.requestToggleFullScreen(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Auf allen Arbeitsflächen")
                icon: "virtual-desktops"
                checkable: true
                checked: menu.m.IsOnAllVirtualDesktops === true
                enabled: menu.m.IsVirtualDesktopsChangeable === true
                onClicked: menu.tasksModel.requestVirtualDesktops(menu.modelIndex,
                        menu.m.IsOnAllVirtualDesktops === true ? [menu.tasksModel.virtualDesktop] : [])
            }
        }
    }

    PlasmaExtras.MenuItem {
        text: menu.m.IsMinimized === true ? i18n("Wiederherstellen") : i18n("Minimieren")
        icon: menu.m.IsMinimized === true ? "window-restore" : "window-minimize"
        visible: menu.isWindow && !menu.isGroup && menu.m.IsMinimizable === true
        onClicked: menu.tasksModel.requestToggleMinimized(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.m.IsMaximized === true ? i18n("Maximierung aufheben") : i18n("Maximieren")
        icon: menu.m.IsMaximized === true ? "window-restore" : "window-maximize"
        visible: menu.isWindow && !menu.isGroup && menu.m.IsMaximizable === true
        onClicked: menu.tasksModel.requestToggleMaximized(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.isGroup ? i18n("Alle Fenster schließen") : i18n("Schließen")
        icon: "window-close"
        visible: menu.isWindow
        onClicked: menu.tasksModel.requestClose(menu.modelIndex)
    }
}
