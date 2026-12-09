/*
    Home page: pinned apps in a grid of six columns (drag to reorder, right
    click to unpin), the categories as blocks with a preview of their apps,
    then "Recommended": recently used files in two columns.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtCore
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: home

    readonly property int columns: 6
    readonly property int maxRecommended: 6
    readonly property bool showRecommended: Plasmoid.configuration.showRecommended

    function reset() {
        flick.contentY = 0;
        pinnedGrid.currentIndex = 0;
        recentGrid.currentIndex = 0;
    }
    function enterFromTop() {
        if (pinnedGrid.count > 0) {
            pinnedGrid.currentIndex = 0;
            pinnedGrid.forceActiveFocus();
        } else if (recentGrid.visible && recentGrid.count > 0) {
            recentGrid.currentIndex = 0;
            recentGrid.forceActiveFocus();
        } else {
            pinnedHeader.button.forceActiveFocus();
        }
    }
    // ── keyboard in the category blocks ──────────────────────────────────
    readonly property int blockColumns: 5
    function blocks() {
        const list = [];
        for (let i = 0; i < blockRepeater.count; ++i) {
            const item = blockRepeater.itemAt(i);
            if (item && item.isCategory)
                list.push(item);
        }
        return list;
    }
    function focusBlock(i) {
        const list = blocks();
        if (list.length === 0)
            return false;
        const item = list[Math.max(0, Math.min(i, list.length - 1))];
        item.forceActiveFocus();
        ensureVisible(item);
        return true;
    }
    function focusAfterBlocks() {
        if (recentGrid.visible && recentGrid.count > 0)
            recentGrid.forceActiveFocus();
        else
            footer.focusFirst();
    }
    function blockKey(block, event) {
        const list = blocks();
        const i = list.indexOf(block);
        switch (event.key) {
        case Qt.Key_Left:
            focusBlock(i - 1);
            break;
        case Qt.Key_Right:
            focusBlock(i + 1);
            break;
        case Qt.Key_Up:
            if (i >= blockColumns)
                focusBlock(i - blockColumns);
            else if (pinnedGrid.count > 0)
                pinnedGrid.forceActiveFocus();
            else
                menu.focusSearch();
            break;
        case Qt.Key_Down:
            if (i + blockColumns < list.length)
                focusBlock(i + blockColumns);
            else
                focusAfterBlocks();
            break;
        case Qt.Key_Tab:
            focusAfterBlocks();
            break;
        case Qt.Key_Backtab:
            pinnedGrid.forceActiveFocus();
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            block.opened();
            break;
        case Qt.Key_Escape:
            menu.focusSearch();
            break;
        default:
            if (!menu.typeToSearch(event))
                return;
        }
        event.accepted = true;
    }

    function ensureVisible(item) {
        if (!item)
            return;
        const p = item.mapToItem(flick.contentItem, 0, 0);
        if (p.y < flick.contentY)
            flick.contentY = Math.max(0, p.y - Kirigami.Units.largeSpacing);
        else if (p.y + item.height > flick.contentY + flick.height)
            flick.contentY = Math.min(flick.contentHeight - flick.height,
                                      p.y + item.height - flick.height + Kirigami.Units.largeSpacing);
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + Kirigami.Units.largeSpacing
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        interactive: pinnedGrid.dragFrom === -1

        PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}

        ColumnLayout {
            id: column
            x: menu.pad
            width: flick.width - menu.pad * 2
            spacing: Kirigami.Units.smallSpacing

            SectionHeader {
                id: pinnedHeader
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                Layout.rightMargin: Kirigami.Units.largeSpacing
                title: i18n("Pinned")
                buttonText: i18n("All apps")
                buttonIcon: "go-next-symbolic"
                onButtonClicked: {
                    menu.showAllApps();
                    menu.page = "all";
                    menu.focusSearch();
                }
            }

            // ── pinned apps ──────────────────────────────────────────────
            GridView {
                id: pinnedGrid
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.preferredHeight: Math.max(1, Math.ceil(count / home.columns)) * cellHeight
                interactive: false
                keyNavigationEnabled: true
                keyNavigationWraps: false
                highlightFollowsCurrentItem: false
                cellWidth: Math.floor(width / home.columns)
                cellHeight: Kirigami.Units.gridUnit * 4.6
                model: root.pinnedModel
                currentIndex: 0
                Accessible.role: Accessible.List
                Accessible.name: i18n("Pinned")

                // drag to reorder (see AppTile.qml)
                readonly property bool reorderable: true
                property int dragFrom: -1
                property int dropIndex: -1
                signal tileDragStarted(var iconSource)
                signal tileDragMoved(point scenePos)
                signal tileDragFinished()
                onTileDragStarted: iconSource => menu.dragStarted(iconSource)
                onTileDragMoved: scenePos => menu.dragMoved(scenePos)
                onTileDragFinished: {
                    const from = dragFrom, to = dropIndex;
                    dragFrom = -1;
                    dropIndex = -1;
                    menu.dragEnded();
                    if (from !== -1 && to !== -1 && from !== to) {
                        root.pinnedModel.moveRow(from, to);
                        currentIndex = to;
                    }
                }

                move: Transition {
                    NumberAnimation { properties: "x,y"; duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
                }
                moveDisplaced: Transition {
                    NumberAnimation { properties: "x,y"; duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
                }

                onCurrentItemChanged: if (activeFocus) home.ensureVisible(currentItem)
                onActiveFocusChanged: if (activeFocus) home.ensureVisible(currentItem)

                delegate: AppTile {
                    onActivated: {
                        if (root.pinnedModel.trigger(index, "", null))
                            menu.launched();
                    }
                    onContextMenuRequested: (x, y) => home.pinnedMenu(this, x, y)
                }

                function launchCurrent() {
                    if (currentIndex >= 0 && root.pinnedModel.trigger(currentIndex, "", null))
                        menu.launched();
                }

                Keys.onPressed: event => {
                    const row = Math.floor(currentIndex / home.columns);
                    const lastRow = Math.floor((count - 1) / home.columns);
                    switch (event.key) {
                    case Qt.Key_Up:
                        if (row === 0) {
                            menu.focusSearch();
                            event.accepted = true;
                        }
                        return;
                    case Qt.Key_Down:
                        if (row === lastRow) {
                            if (!home.focusBlock(0))
                                home.focusAfterBlocks();
                            event.accepted = true;
                        } else if (currentIndex + home.columns >= count) {
                            // short last row: go to its last tile
                            currentIndex = count - 1;
                            event.accepted = true;
                        }
                        return;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        launchCurrent();
                        event.accepted = true;
                        return;
                    case Qt.Key_Menu:
                        if (currentItem)
                            home.pinnedMenu(currentItem, currentItem.width / 2, currentItem.height / 2);
                        event.accepted = true;
                        return;
                    case Qt.Key_Escape:
                        menu.focusSearch();
                        event.accepted = true;
                        return;
                    case Qt.Key_Tab:
                        if (!home.focusBlock(0))
                            home.focusAfterBlocks();
                        event.accepted = true;
                        return;
                    case Qt.Key_Backtab:
                        menu.focusSearch();
                        event.accepted = true;
                        return;
                    }
                    // Ctrl+Shift+Left/Right moves the current app
                    if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier)
                        && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
                        const to = currentIndex + (event.key === Qt.Key_Left ? -1 : 1);
                        if (to >= 0 && to < count) {
                            root.pinnedModel.moveRow(currentIndex, to);
                            currentIndex = to;
                        }
                        event.accepted = true;
                        return;
                    }
                    if (menu.typeToSearch(event))
                        event.accepted = true;
                }
            }

            PlasmaComponents3.Label {
                visible: pinnedGrid.count === 0
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                opacity: 0.65
                text: i18n("Right-click an app in “All apps” or in the search results to pin it here.")
            }

            // ── categories ───────────────────────────────────────────────
            SectionHeader {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit
                Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                Layout.rightMargin: Kirigami.Units.largeSpacing
                title: i18n("Categories")
            }
            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                columns: home.blockColumns
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.largeSpacing
                uniformCellWidths: true
                Repeater {
                    id: blockRepeater
                    model: root.rootModel
                    delegate: CategoryBlock {
                        id: categoryBlock
                        required property int index
                        required property var model
                        // row 0 is "All applications", then a nameless separator
                        readonly property bool isCategory: index > 0 && !!model.display
                        visible: isCategory
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        title: model.display || ""
                        apps: isCategory ? root.rootModel.modelForRow(index) : null
                        onOpened: {
                            menu.showCategory(index);
                            menu.page = "all";
                            menu.focusSearch();
                        }
                        Keys.onPressed: event => home.blockKey(categoryBlock, event)
                    }
                }
            }

            // ── recommended: recently used files ─────────────────────────
            SectionHeader {
                visible: home.showRecommended
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit
                Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.preferredHeight: pinnedHeader.height
                title: i18n("Recommended")
            }

            GridView {
                id: recentGrid
                visible: home.showRecommended && count > 0
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                readonly property int shown: Math.min(count, home.maxRecommended)
                Layout.preferredHeight: Math.ceil(shown / 2) * cellHeight
                interactive: false
                keyNavigationEnabled: true
                highlightFollowsCurrentItem: false
                cellWidth: Math.floor(width / 2)
                cellHeight: Kirigami.Units.gridUnit * 3
                model: home.showRecommended ? root.recentModel : null
                Accessible.role: Accessible.List
                Accessible.name: i18n("Recommended")

                onCurrentItemChanged: if (activeFocus) home.ensureVisible(currentItem)
                onActiveFocusChanged: if (activeFocus) home.ensureVisible(currentItem)

                delegate: ItemRow {
                    id: recentRow
                    required property int index
                    required property var model
                    readonly property var actionList: model.actionList || []
                    visible: index < home.maxRecommended
                    width: GridView.view.cellWidth - Kirigami.Units.smallSpacing
                    height: GridView.view.cellHeight - 2
                    iconSize: Kirigami.Units.iconSizes.medium
                    title: model.display || ""
                    subtitle: home.recentSubtitle(model.description, model.url)
                    iconSource: model.decoration
                    current: GridView.isCurrentItem && GridView.view.activeFocus
                    onActivated: {
                        if (root.recentModel.trigger(index, "", null))
                            menu.launched();
                    }
                    onContextMenuRequested: (x, y) => menu.showContextMenu(recentRow, x, y, [], actionList, root.recentModel, index)
                }

                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Up:
                        if (currentIndex < 2) {
                            if (home.focusBlock(home.blocks().length - 1)) {
                                // the categories are above
                            } else if (pinnedGrid.count > 0) {
                                pinnedGrid.currentIndex = Math.min(pinnedGrid.count - 1,
                                    Math.floor((pinnedGrid.count - 1) / home.columns) * home.columns + (currentIndex % 2) * 3);
                                pinnedGrid.forceActiveFocus();
                            } else {
                                menu.focusSearch();
                            }
                            event.accepted = true;
                        }
                        return;
                    case Qt.Key_Down:
                        if (currentIndex + 2 >= shown) {
                            footer.focusFirst();
                            event.accepted = true;
                        }
                        return;
                    case Qt.Key_Right:
                        if (currentIndex + 1 >= shown)
                            event.accepted = true;
                        return;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        if (root.recentModel.trigger(currentIndex, "", null))
                            menu.launched();
                        event.accepted = true;
                        return;
                    case Qt.Key_Menu:
                        if (currentItem)
                            menu.showContextMenu(currentItem, currentItem.width / 2, currentItem.height / 2, [],
                                                 currentItem.actionList, root.recentModel, currentIndex);
                        event.accepted = true;
                        return;
                    case Qt.Key_Escape:
                        menu.focusSearch();
                        event.accepted = true;
                        return;
                    case Qt.Key_Tab:
                        footer.focusFirst();
                        event.accepted = true;
                        return;
                    case Qt.Key_Backtab:
                        if (!home.focusBlock(0))
                            pinnedGrid.forceActiveFocus();
                        event.accepted = true;
                        return;
                    }
                    if (menu.typeToSearch(event))
                        event.accepted = true;
                }
            }

            PlasmaComponents3.Label {
                visible: home.showRecommended && recentGrid.count === 0
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                opacity: 0.65
                text: i18n("Files you open will show up here.")
            }
        }
    }

    // Second line under a recent file: the folder it is in (~ for home)
    function recentSubtitle(description, url) {
        let u = String(url || "");
        if (u.startsWith("file://")) {
            let path = decodeURIComponent(u.substring(7));
            path = path.substring(0, path.lastIndexOf("/")) || "/";
            const homeDir = String(StandardPaths.writableLocation(StandardPaths.HomeLocation)).replace("file://", "");
            if (homeDir && (path === homeDir || path.startsWith(homeDir + "/")))
                path = "~" + path.substring(homeDir.length);
            return path;
        }
        return String(description || "");
    }

    function pinnedMenu(tile, x, y) {
        const id = tile.favoriteId;
        const own = [{ text: i18n("Unpin from Start"), icon: "window-unpin", run: () => root.unpin(id) }];
        if (tile.index > 0)
            own.push({ text: i18n("Move to front"), icon: "go-first-symbolic",
                       run: () => root.pinnedModel.moveRow(tile.index, 0) });
        menu.showContextMenu(tile, x, y, own, tile.actionList, root.pinnedModel, tile.index);
    }
}
