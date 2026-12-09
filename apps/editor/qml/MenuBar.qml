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
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Rectangle {
    id: bar

    // name => [entries] for the NativeMenu
    property var entries: name => []
    property bool sidePanelOpen: false
    signal triggered(string id)

    readonly property alias menu: menu
    // the name of the open menu, for the tests
    property string openName: ""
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
                readonly property string name: modelData.name
                objectName: "menu-" + name
                text: modelData.text
                flat: true
                checked: menu.opened && bar.openName === name
                implicitHeight: bar.height - 4
                onClicked: bar.openMenu(name)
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
