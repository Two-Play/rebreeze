/*
    The tabs above the documents: the active tab in the colour of the text
    area, a + for a new document and a ⌄ beside it with the recent files
    and the settings. Tabs glide to their place and can be dragged to
    another position. As title bar (own frame) it moves the window and has
    the window buttons, like the Files and Terminal apps.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Editor
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Item {
    id: strip

    // the tabs (ListModel: kind, title, modified) and the pages made from it
    required property var model
    required property Repeater pages
    property int currentIndex: 0
    // the window, and whether this strip is its title bar (own frame)
    property var window: null
    property bool titleBar: false
    signal activated(int index)
    signal closeRequested(int index)
    signal newRequested()
    signal openRequested(string path)
    signal settingsRequested()
    signal moveRequested(int from, int to)
    signal tabMenuRequested(int index, Item item, real x, real y)

    implicitHeight: Kirigami.Units.gridUnit * 2.5

    readonly property real buttonsWidth: plus.width + more.width + Kirigami.Units.smallSpacing * 4
        + (titleBar ? windowButtons.width + Kirigami.Units.gridUnit * 3 : 0)
    readonly property real tabWidth: model.count === 0 ? 0
        : Math.max(Kirigami.Units.gridUnit * 7,
                   Math.min(Kirigami.Units.gridUnit * 13, (width - buttonsWidth - Kirigami.Units.smallSpacing * 4) / model.count))

    // free space: a double click opens a new tab, or as title bar maximizes;
    // dragging it moves the window
    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: {
            if (strip.titleBar && strip.window) strip.window.toggleMaximized();
            else strip.newRequested();
        }
    }
    DragHandler {
        enabled: strip.titleBar && strip.window !== null
        target: null
        onActiveChanged: if (active) strip.window.startSystemMove()
    }
    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: strip.newRequested()
    }

    // window buttons, as in the Files app: wide, flat,
    // close turns red
    Row {
        id: windowButtons
        objectName: "windowButtons"
        visible: strip.titleBar && strip.window !== null
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height - Kirigami.Units.smallSpacing * 1.5
        WindowButton {
            iconName: "window-minimize-symbolic"
            label: i18n("Minimize")
            onClicked: strip.window.showMinimized()
        }
        WindowButton {
            iconName: strip.window && strip.window.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
            label: strip.window && strip.window.maximized ? i18n("Restore") : i18n("Maximize")
            onClicked: strip.window.toggleMaximized()
        }
        WindowButton {
            iconName: "window-close-symbolic"
            label: i18n("Close window")
            danger: true
            onClicked: strip.window.close()
        }
    }
    component WindowButton: QQC2.AbstractButton {
        id: wb
        property string iconName
        property string label
        property bool danger: false
        width: Kirigami.Units.gridUnit * 2.6
        height: parent.height
        hoverEnabled: true
        Accessible.name: label
        QQC2.ToolTip.text: label
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        background: Rectangle {
            color: wb.danger && (wb.hovered || wb.down) ? (wb.down ? Qt.darker("#c42b1c", 1.15) : "#c42b1c")
                : wb.down ? Style.cardPressed : wb.hovered ? Style.navHover : "transparent"
            Behavior on color { ColorAnimation { duration: Style.fast } }
        }
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.small
                height: width
                source: wb.iconName
                color: wb.danger && wb.hovered ? "white" : Style.text
                isMask: true
            }
        }
    }

    // dragging a tab to another place
    property int dragIndex: -1
    property real dragX: 0
    property real grabOffset: 0

    // more tabs than fit: the row scrolls sideways (wheel), the current tab in view
    Flickable {
        id: scroller
        x: Kirigami.Units.smallSpacing * 3
        anchors.bottom: parent.bottom
        height: parent.height - Kirigami.Units.smallSpacing * 1.5
        width: Math.min(row.width, strip.width - x - strip.buttonsWidth - Kirigami.Units.smallSpacing * 2)
        contentWidth: row.width
        contentHeight: height
        interactive: false
        clip: contentWidth > width
        boundsBehavior: Flickable.StopAtBounds
        Behavior on contentX { NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }
        function showCurrent() {
            const left = strip.currentIndex * strip.tabWidth;
            if (left < contentX) contentX = left;
            else if (left + strip.tabWidth > contentX + width) contentX = left + strip.tabWidth - width;
            contentX = Math.max(0, Math.min(contentX, contentWidth - width));
        }
        onWidthChanged: Qt.callLater(showCurrent)
        onContentWidthChanged: Qt.callLater(showCurrent)
        Connections {
            target: strip
            function onCurrentIndexChanged() { Qt.callLater(scroller.showCurrent); }
        }
        WheelHandler {
            enabled: scroller.contentWidth > scroller.width
            onWheel: event => {
                const d = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                scroller.contentX = Math.max(0, Math.min(scroller.contentWidth - scroller.width, scroller.contentX - d / 2));
            }
        }

    Item {
        id: row
        height: scroller.height
        width: strip.model.count * strip.tabWidth

        Repeater {
            model: strip.model
            delegate: EditorTab {
                id: tabButton
                required property int index
                required property var model
                readonly property string kind: model.kind
                readonly property Item page: { strip.pages.count; return strip.pages.itemAt(index); }
                readonly property bool dragged: strip.dragIndex === index
                objectName: "tab-" + index
                title: model.title
                modified: model.modified
                toolTip: model.path
                current: index === strip.currentIndex
                iconName: kind === "settings" ? "configure" : (model.path !== "" ? App.iconFor(model.path) : "text-plain")
                surface: page && page.item ? page.item.surfaceColor : Style.raised
                width: strip.tabWidth
                height: row.height
                x: dragged ? strip.dragX : index * strip.tabWidth
                z: dragged ? 2 : current ? 1 : 0
                Behavior on x {
                    enabled: !tabButton.dragged
                    NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                onClicked: strip.activated(index)
                onCloseRequested: strip.closeRequested(index)
                onMenuRequested: (x, y) => strip.tabMenuRequested(index, tabButton, x, y)

                DragHandler {
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    onActiveChanged: {
                        if (active) {
                            const p = row.mapFromItem(null, centroid.scenePosition.x, 0);
                            strip.grabOffset = p.x - tabButton.index * strip.tabWidth;
                            strip.dragX = tabButton.index * strip.tabWidth;
                            strip.dragIndex = tabButton.index;
                            strip.activated(tabButton.index);
                        } else {
                            strip.dragIndex = -1;
                        }
                    }
                    onCentroidChanged: {
                        if (!active || strip.dragIndex < 0) return;
                        const p = row.mapFromItem(null, centroid.scenePosition.x, 0);
                        strip.dragX = Math.max(0, Math.min((strip.model.count - 1) * strip.tabWidth, p.x - strip.grabOffset));
                        const to = Math.round(strip.dragX / strip.tabWidth);
                        if (to !== strip.dragIndex) {
                            const from = strip.dragIndex;
                            strip.dragIndex = to;
                            strip.moveRequested(from, to);
                        }
                    }
                }

                // a new tab slides in
                property real shown: 1
                opacity: shown
                Component.onCompleted: if (strip.model.count > 1) appear.start()
                ParallelAnimation {
                    id: appear
                    NumberAnimation { target: tabButton; property: "shown"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: rise; property: "y"; from: Kirigami.Units.smallSpacing * 2; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                transform: Translate { id: rise }
            }
        }
    }
    }

    RowLayout {
        x: scroller.x + scroller.width + Kirigami.Units.smallSpacing * 2
        Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
        anchors.verticalCenter: scroller.verticalCenter
        anchors.verticalCenterOffset: -Kirigami.Units.smallSpacing / 2
        spacing: 0

        QQC2.ToolButton {
            id: plus
            objectName: "newTab"
            icon.name: "list-add"
            icon.width: Kirigami.Units.iconSizes.small
            icon.height: Kirigami.Units.iconSizes.small
            onClicked: strip.newRequested()
            Accessible.name: i18n("New document")
            QQC2.ToolTip.text: i18n("New document (Ctrl+N)")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        QQC2.ToolButton {
            id: more
            objectName: "moreMenu"
            implicitWidth: Kirigami.Units.gridUnit * 1.6
            contentItem: Item {
                Chevron {
                    anchors.centerIn: parent
                    color: Style.text
                    open: moreMenu.opened
                }
            }
            onClicked: strip.openMoreMenu()
            Accessible.name: i18n("Recent files and settings")
            QQC2.ToolTip.text: Accessible.name
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    // the recent files, then the settings
    readonly property alias moreMenu: moreMenu
    function openMoreMenu() {
        const entries = Config.recentFiles.filter(p => App.exists(p)).slice(0, 10)
            .map(p => ({ id: "open:" + p, icon: App.iconFor(p), text: App.fileName(p) + "  —  " + App.folderOf(p) }));
        if (entries.length === 0) entries.push({ text: i18n("No recent files"), enabled: false });
        entries.push({ separator: true });
        entries.push({ id: "settings", text: i18n("Settings"), icon: "configure", shortcut: "Ctrl+," });
        moreMenu.toggle(more, 0, more.height, entries);
    }
    Native.NativeMenu {
        id: moreMenu
        onTriggered: id => {
            if (id === "settings") strip.settingsRequested();
            else if (id.startsWith("open:")) strip.openRequested(id.substring(5));
        }
    }
}
