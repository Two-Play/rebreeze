/*
    Navigation: account, search and the top-level categories.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

ColumnLayout {
    id: side

    property string current: ""
    property alias searchField: search
    signal categoryClicked(string id)
    signal searchChanged(string text)

    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.margins: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Rectangle {
            implicitWidth: Kirigami.Units.gridUnit * 2.4
            implicitHeight: implicitWidth
            radius: width / 2
            color: Qt.rgba(Style.accent.r, Style.accent.g, Style.accent.b, 0.22)
            QQC2.Label {
                anchors.centerIn: parent
                text: Desktop.userName.charAt(0).toUpperCase()
                color: Style.accent
                font.pixelSize: parent.height * 0.42
                font.weight: Font.DemiBold
            }
        }
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            QQC2.Label {
                text: Desktop.userName
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: i18n("Local account")
                color: Style.subText
                font: Kirigami.Theme.smallFont
            }
        }
    }

    // own search field: the magnifier is drawn in the text colour, so it
    // shows on light and dark schemes alike
    QQC2.TextField {
        id: search
        placeholderText: i18n("Find a setting")
        leftPadding: Kirigami.Units.gridUnit * 1.8
        Accessible.name: placeholderText
        Kirigami.Icon {
            anchors.left: parent.left
            anchors.leftMargin: Kirigami.Units.smallSpacing * 2
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.iconSizes.small
            height: width
            source: "search"
            isMask: true
            color: Style.subText
        }
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        onTextChanged: side.searchChanged(text)
        Keys.onEscapePressed: text = ""
    }

    Repeater {
        model: Nav.areas
        delegate: QQC2.AbstractButton {
            id: nav
            required property var modelData
            readonly property bool selected: side.current === modelData.id

            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing * 2
            Layout.rightMargin: Kirigami.Units.smallSpacing * 2
            implicitHeight: Kirigami.Units.gridUnit * 2.1
            hoverEnabled: true
            activeFocusOnTab: true
            Accessible.name: modelData.name
            onClicked: side.categoryClicked(modelData.id)

            background: Rectangle {
                radius: Style.radius
                color: nav.selected ? Style.navSelected : (nav.hovered ? Style.navHover : "transparent")
                border.width: nav.visualFocus ? 2 : 0
                border.color: Style.accent
                Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }

                // accent pill like in the taskbar
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    radius: 1.5
                    height: nav.selected ? parent.height * 0.45 : 0
                    opacity: nav.selected ? 1 : 0
                    color: Style.accent
                    Behavior on height { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2 } }
                }
            }
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: nav.modelData.icon
                    isMask: true
                    color: nav.selected ? Style.accent : Style.text
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: nav.modelData.name
                    elide: Text.ElideRight
                    color: Style.text
                    Layout.fillWidth: true
                }
            }
        }
    }

    Item { Layout.fillHeight: true }
}
