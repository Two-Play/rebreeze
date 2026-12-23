/*
    Navigation: account, search and the top-level categories.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: side

    property string current: ""
    property alias searchField: search
    signal categoryClicked(string id)
    signal searchChanged(string text)
    signal searchAccepted()
    signal moduleRequested(string id)

    spacing: Kirigami.Units.smallSpacing

    SidebarHeader {
        title: Desktop.userName
        subtitle: i18n("Local account")
        initial: Desktop.userName.charAt(0)
        // the name at the top opens the account page
        TapHandler { onTapped: side.moduleRequested("@account") }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    SearchField {
        id: search
        placeholderText: i18n("Find a setting")
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        onTextChanged: side.searchChanged(text)
        onAccepted: side.searchAccepted()
    }

    Repeater {
        model: Nav.areas
        delegate: NavItem {
            required property var modelData
            text: modelData.name
            iconName: modelData.icon
            selected: side.current === modelData.id
            onClicked: side.categoryClicked(modelData.id)
        }
    }

    Item { Layout.fillHeight: true }
}
