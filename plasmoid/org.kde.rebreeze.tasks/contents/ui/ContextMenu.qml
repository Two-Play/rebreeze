/*
    Right-click menu of a button. Recreated every time it opens (the jump
    lists and recently used files change) and removed again when it closes.

    Layout as in KDE / Windows 11:
      App actions (jump list, e.g. "New private window")
      Places (file manager) and recently used files
      ───
      New window · Pin/Unpin
      ───
      More ▸ (Move, Resize, Keep above, Fullscreen, All desktops)
      Minimize · Maximize · Close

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
    property var kde: null          // KdeBackend.qml or null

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

    // ---- Jump list, places, recently used -------------------------------------
    // (as a property: direct children of the menu may only be entries)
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
        any = addActions(b.placesActions(launcherUrl, false, menu), i18n("Places")) || any;
        any = addActions(b.recentDocumentActions(launcherUrl, menu), i18n("Recently Used")) || any;
        if (any) {
            const sep = dynamicItem.createObject(menu, { separator: true });
            menu.addMenuItem(sep, firstStaticItem);
        }
    }

    // ---- Fixed entries --------------------------------------------------------
    PlasmaExtras.MenuItem {
        id: firstStaticItem
        text: i18n("New Window")
        icon: "window-new"
        visible: menu.m.CanLaunchNewInstance === true && !menu.task.isLauncher
        onClicked: menu.tasksModel.requestNewInstance(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.task.isLauncher ? i18n("Launch") : ""
        icon: "media-playback-start"
        visible: menu.task.isLauncher
        onClicked: menu.tasksModel.requestActivate(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.task.pinned ? i18n("Unpin from Taskbar") : i18n("Pin to Taskbar")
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
        text: i18n("More")
        icon: "view-more-symbolic"
        visible: menu.isWindow && !menu.isGroup

        readonly property PlasmaExtras.Menu moreMenu: PlasmaExtras.Menu {
            visualParent: moreItem.action

            PlasmaExtras.MenuItem {
                text: i18n("Move")
                icon: "transform-move"
                enabled: menu.m.IsMovable === true
                onClicked: menu.tasksModel.requestMove(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Resize")
                icon: "transform-scale"
                enabled: menu.m.IsResizable === true
                onClicked: menu.tasksModel.requestResize(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Keep Above Others")
                icon: "window-keep-above"
                checkable: true
                checked: menu.m.IsKeepAbove === true
                onClicked: menu.tasksModel.requestToggleKeepAbove(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("Fullscreen")
                icon: "view-fullscreen"
                checkable: true
                checked: menu.m.IsFullScreen === true
                enabled: menu.m.IsFullScreenable === true
                onClicked: menu.tasksModel.requestToggleFullScreen(menu.modelIndex)
            }
            PlasmaExtras.MenuItem {
                text: i18n("On All Desktops")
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
        text: menu.m.IsMinimized === true ? i18n("Restore") : i18n("Minimize")
        icon: menu.m.IsMinimized === true ? "window-restore" : "window-minimize"
        visible: menu.isWindow && !menu.isGroup && menu.m.IsMinimizable === true
        onClicked: menu.tasksModel.requestToggleMinimized(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.m.IsMaximized === true ? i18n("Restore Size") : i18n("Maximize")
        icon: menu.m.IsMaximized === true ? "window-restore" : "window-maximize"
        visible: menu.isWindow && !menu.isGroup && menu.m.IsMaximizable === true
        onClicked: menu.tasksModel.requestToggleMaximized(menu.modelIndex)
    }
    PlasmaExtras.MenuItem {
        text: menu.isGroup ? i18n("Close All Windows") : i18n("Close")
        icon: "window-close"
        visible: menu.isWindow
        onClicked: menu.tasksModel.requestClose(menu.modelIndex)
    }
}
