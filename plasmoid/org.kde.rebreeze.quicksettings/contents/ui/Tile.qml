/*
    Quick settings tile like in Windows 11: a rounded button (accent when on),
    optionally split with a chevron for details, and the name below it.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

ColumnLayout {
    id: tile

    property string iconName
    property string text
    property bool checked
    property bool hasDetails
    signal toggled()
    signal detailsRequested()

    spacing: Kirigami.Units.smallSpacing
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.checked: checked

    readonly property color accent: root.accent
    readonly property color onAccent: root.onAccent
    readonly property color neutral: Qt.alpha(Kirigami.Theme.textColor, 0.07)
    readonly property color border: Qt.alpha(Kirigami.Theme.textColor, checked ? 0 : 0.10)

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.6

        Rectangle {
            id: body
            anchors.fill: parent
            radius: Kirigami.Units.cornerRadius + 2
            color: tile.checked ? tile.accent : tile.neutral
            border.color: tile.border
            border.width: 1
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }

        // left part (or all): switch on/off
        Rectangle {
            id: main
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: tile.hasDetails ? parent.width - chevron.width : parent.width
            radius: body.radius
            color: mainArea.pressed ? Qt.alpha(tile.checked ? "black" : Kirigami.Theme.textColor, 0.10)
                 : mainArea.containsMouse ? Qt.alpha(tile.checked ? "white" : Kirigami.Theme.textColor, tile.checked ? 0.14 : 0.06)
                 : "transparent"
            // square off the corners towards the chevron
            Rectangle {
                visible: tile.hasDetails
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: parent.radius
                color: parent.color
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.smallMedium
                height: width
                source: tile.iconName
                color: tile.checked ? tile.onAccent : Kirigami.Theme.textColor
                isMask: true
            }
            MouseArea {
                id: mainArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.toggled()
            }
        }

        Rectangle {
            id: chevron
            visible: tile.hasDetails
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: Kirigami.Units.gridUnit * 1.6
            radius: body.radius
            color: chevronArea.pressed ? Qt.alpha(tile.checked ? "black" : Kirigami.Theme.textColor, 0.10)
                 : chevronArea.containsMouse ? Qt.alpha(tile.checked ? "white" : Kirigami.Theme.textColor, tile.checked ? 0.14 : 0.06)
                 : "transparent"
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: parent.radius
                color: parent.color
            }
            // divider
            Rectangle {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: 1
                height: parent.height * 0.5
                color: Qt.alpha(tile.checked ? tile.onAccent : Kirigami.Theme.textColor, 0.25)
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.small
                height: width
                source: "go-next-symbolic"
                color: tile.checked ? tile.onAccent : Kirigami.Theme.textColor
                isMask: true
            }
            MouseArea {
                id: chevronArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.detailsRequested()
            }
            Accessible.role: Accessible.Button
            Accessible.name: i18n("More options for %1", tile.text)
        }
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        // a long name (e.g. of the network) must not widen the grid cell
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        text: tile.text
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        maximumLineCount: 1
        font: Kirigami.Theme.smallFont
    }
}
