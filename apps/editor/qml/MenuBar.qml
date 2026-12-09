/*
    The row of menus under the tabs: File, Edit, Search, View, Encoding and
    Language as flat buttons that open the shared menus, and on the right
    the side panel, find in files and the settings.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Editor
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Rectangle {
    id: bar

    // name => [entries] for the NativeMenu
    property var entries: name => []
    property bool sidePanelOpen: false
    signal triggered(string id)

    readonly property alias menu: menu
    // the name of the open menu ("" when none is open)
    property string openName: ""
    property bool wasOpened: false
    // tests: the nested test compositor closes popups at once; keep the
    // name as if the menu stayed open
    property bool holdOpen: false
    onOpenNameChanged: App.trackMenuBar(openName !== "")
    function closeMenu() {
        menu.close();
        openName = "";
    }
    function openMenu(name) {
        for (let i = 0; i < buttons.count; ++i) {
            const b = buttons.itemAt(i);
            if (b.name === name) {
                openName = name;
                menu.toggle(b, 0, b.height, entries(name));
                return;
            }
        }
    }
    // with a menu open, another one by pointing at its name or with the
    // Left and Right keys: the open one closes, the other opens
    function switchTo(index) {
        const b = buttons.itemAt((index + buttons.count) % buttons.count);
        if (!b || openName === "" || b.name === openName) return;
        openName = b.name;
        // not inside the event of the menu that closes now
        Qt.callLater(() => { if (bar.openName === b.name) menu.popup(b, 0, b.height, bar.entries(b.name)); });
    }
    function buttonAt(globalX, globalY) {
        for (let i = 0; i < buttons.count; ++i) {
            const b = buttons.itemAt(i);
            const p = b.mapFromGlobal(globalX, globalY);
            if (p.x >= 0 && p.y >= 0 && p.x < b.width && p.y < b.height) return i;
        }
        return -1;
    }
    function indexOf(name) {
        for (let i = 0; i < buttons.count; ++i)
            if (buttons.itemAt(i).name === name) return i;
        return -1;
    }
    Connections {
        target: menu
        // a switch closes the old menu before the new one opens: only a
        // menu that stays closed ends it
        function onOpenedChanged() {
            if (menu.opened) bar.wasOpened = true;
            else if (bar.wasOpened) Qt.callLater(() => {
                if (menu.opened || bar.holdOpen) return;
                bar.wasOpened = false;
                bar.openName = "";
            });
        }
    }
    Connections {
        target: App
        enabled: bar.openName !== ""
        function onMenuPointerMoved(p) {
            const i = bar.buttonAt(p.x, p.y);
            if (i >= 0) bar.switchTo(i);
        }
        function onMenuStepRequested(step) { bar.switchTo(bar.indexOf(bar.openName) + step); }
    }

    implicitHeight: Kirigami.Units.gridUnit * 1.9
    color: "transparent"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing * 2
        anchors.rightMargin: Kirigami.Units.smallSpacing * 2
        spacing: 0

        Repeater {
            id: buttons
            model: [
                { name: "file", text: i18n("File") },
                { name: "edit", text: i18n("Edit") },
                { name: "search", text: i18n("Search") },
                { name: "view", text: i18n("View") },
                { name: "encoding", text: i18n("Encoding") },
                { name: "language", text: i18n("Language") }
            ]
            QQC2.ToolButton {
                required property var modelData
                required property int index
                readonly property string name: modelData.name
                objectName: "menu-" + name
                text: modelData.text
                flat: true
                checked: menu.opened && bar.openName === name
                implicitHeight: bar.height - 4
                onClicked: bar.openMenu(name)
                // where the pointer reaches the window despite the open menu
                onHoveredChanged: if (hovered) bar.switchTo(index)
            }
        }
        Item { Layout.fillWidth: true }

        component Tool: QQC2.ToolButton {
            property string tip
            display: QQC2.AbstractButton.IconOnly
            implicitHeight: bar.height - 4
            implicitWidth: implicitHeight + 4
            Accessible.name: tip
            QQC2.ToolTip.text: tip
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        Tool {
            objectName: "sidePanelButton"
            icon.name: "view-left-new"
            checkable: true
            checked: bar.sidePanelOpen
            tip: i18n("Side panel: folder and documents (F9)")
            onClicked: bar.triggered("sidePanel")
        }
        Tool {
            icon.name: "folder-saved-search"
            tip: i18n("Find in files (Ctrl+Shift+F)")
            onClicked: bar.triggered("findInFiles")
        }
        Tool {
            icon.name: "configure"
            tip: i18n("Settings (Ctrl+,)")
            onClicked: bar.triggered("settings")
        }
    }

    Native.NativeMenu {
        id: menu
        onTriggered: id => bar.triggered(id)
    }
}
