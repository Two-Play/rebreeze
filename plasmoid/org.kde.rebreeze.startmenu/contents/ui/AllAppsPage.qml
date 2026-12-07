/*
    All apps: an alphabetical list with a letter above each group. A click on
    a letter opens a letter grid to jump to another group (as in Windows 11).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: allApps

    function reset() {
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        picker.visible = false;
    }
    function enterFromTop() {
        if (list.count > 0) {
            list.forceActiveFocus();
            list.positionViewAtIndex(list.currentIndex, ListView.Contain);
        }
    }

    // Group letter of an app name: A–Z (accents folded), "#" for the rest
    function letterOf(name) {
        let c = String(name || "").charAt(0);
        try {
            c = c.normalize("NFD").charAt(0);
        } catch (e) {}
        c = c.toUpperCase();
        return c >= "A" && c <= "Z" ? c : (c.toLowerCase() !== c ? c : "#");
    }

    // first row of every letter, for the letter grid
    property var letterRows: ({})
    function updateLetters() {
        const rows = {};
        const model = root.appsModel;
        for (let i = 0; i < model.count; ++i) {
            const l = letterOf(model.labelForRow(i));
            if (rows[l] === undefined)
                rows[l] = i;
        }
        letterRows = rows;
    }
    Connections {
        target: root.appsModel
        function onCountChanged() { allApps.updateLetters(); }
        function onModelReset() { allApps.updateLetters(); }
    }
    Component.onCompleted: updateLetters()

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        SectionHeader {
            Layout.fillWidth: true
            Layout.leftMargin: menu.pad + Kirigami.Units.largeSpacing * 2
            Layout.rightMargin: menu.pad + Kirigami.Units.largeSpacing
            title: i18n("All apps")
            buttonText: i18n("Back")
            buttonIcon: "go-previous-symbolic"
            buttonIconFirst: true
            onButtonClicked: {
                menu.page = "home";
                menu.focusSearch();
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            leftMargin: menu.pad + Kirigami.Units.smallSpacing
            rightMargin: menu.pad + Kirigami.Units.smallSpacing
            bottomMargin: Kirigami.Units.largeSpacing
            clip: true
            model: root.appsModel
            keyNavigationEnabled: true
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: true
            Accessible.role: Accessible.List
            Accessible.name: i18n("All apps")

            PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}

            delegate: Column {
                id: entry
                required property int index
                required property var model
                readonly property string letter: allApps.letterOf(model.display)
                readonly property bool firstOfLetter: index === 0
                    || allApps.letterOf(root.appsModel.labelForRow(index - 1)) !== letter
                readonly property string favoriteId: model.favoriteId || ""
                readonly property var actionList: model.actionList || []
                width: ListView.view.width - ListView.view.leftMargin - ListView.view.rightMargin

                // letter header: click to jump
                Item {
                    visible: entry.firstOfLetter
                    width: parent.width
                    height: visible ? Kirigami.Units.gridUnit * 2.2 : 0
                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        anchors.leftMargin: Kirigami.Units.smallSpacing
                        width: Math.max(height, letterLabel.implicitWidth + Kirigami.Units.largeSpacing * 2)
                        height: Kirigami.Units.gridUnit * 1.6
                        radius: Kirigami.Units.cornerRadius + 1
                        color: letterArea.pressed ? root.pressFill : letterArea.containsMouse ? root.hoverFill : "transparent"
                        PlasmaComponents3.Label {
                            id: letterLabel
                            anchors.centerIn: parent
                            text: entry.letter
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: letterArea
                            anchors.fill: parent
                            hoverEnabled: true
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n("Jump to a letter")
                            onClicked: picker.visible = true
                        }
                    }
                }

                ItemRow {
                    id: appRow
                    width: parent.width
                    title: entry.model.display || ""
                    iconSource: entry.model.decoration
                    current: entry.ListView.isCurrentItem && entry.ListView.view.activeFocus
                    onActivated: {
                        if (root.appsModel.trigger(entry.index, "", null))
                            menu.launched();
                    }
                    onContextMenuRequested: (x, y) => allApps.showMenu(entry, appRow, x, y)
                }
            }

            onCurrentItemChanged: if (activeFocus && currentItem) positionViewAtIndex(currentIndex, ListView.Contain)

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Up:
                    if (currentIndex <= 0) {
                        menu.focusSearch();
                        event.accepted = true;
                    }
                    return;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (root.appsModel.trigger(currentIndex, "", null))
                        menu.launched();
                    event.accepted = true;
                    return;
                case Qt.Key_Menu:
                    if (currentItem)
                        allApps.showMenu(currentItem, currentItem, currentItem.width / 2, currentItem.height / 2);
                    event.accepted = true;
                    return;
                case Qt.Key_Escape:
                case Qt.Key_Backspace:
                    menu.page = "home";
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                case Qt.Key_Tab:
                    footer.focusFirst();
                    event.accepted = true;
                    return;
                case Qt.Key_Backtab:
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (menu.typeToSearch(event))
                    event.accepted = true;
            }
        }
    }

    function showMenu(entry, item, x, y) {
        menu.showContextMenu(item, x, y, menu.pinEntries(entry.favoriteId), entry.actionList,
                             root.appsModel, entry.index);
    }

    // ── letter grid ───────────────────────────────────────────────────────
    Rectangle {
        id: picker
        anchors.fill: parent
        visible: false
        color: root.darkTheme ? Qt.alpha("#101012", 0.92) : Qt.alpha("#f7f7f8", 0.94)
        onVisibleChanged: if (visible) pickerGrid.forceActiveFocus()

        MouseArea {
            anchors.fill: parent
            onClicked: picker.visible = false
        }

        Grid {
            id: pickerGrid
            anchors.centerIn: parent
            columns: 4
            spacing: Kirigami.Units.smallSpacing
            Keys.onEscapePressed: picker.visible = false

            Repeater {
                model: ["#", "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
                        "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z"]
                Rectangle {
                    required property string modelData
                    readonly property bool present: allApps.letterRows[modelData] !== undefined
                    width: Kirigami.Units.gridUnit * 3
                    height: Kirigami.Units.gridUnit * 2.4
                    radius: Kirigami.Units.cornerRadius + 2
                    color: !present ? "transparent"
                         : letterButton.pressed ? root.pressFill
                         : letterButton.containsMouse ? root.hoverFill : "transparent"
                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                        font.weight: Font.DemiBold
                        opacity: parent.present ? 1 : 0.3
                    }
                    MouseArea {
                        id: letterButton
                        anchors.fill: parent
                        hoverEnabled: parent.present
                        enabled: parent.present
                        Accessible.role: Accessible.Button
                        Accessible.name: parent.modelData
                        onClicked: {
                            const row = allApps.letterRows[parent.modelData];
                            picker.visible = false;
                            list.currentIndex = row;
                            list.positionViewAtIndex(row, ListView.Beginning);
                            list.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
}
