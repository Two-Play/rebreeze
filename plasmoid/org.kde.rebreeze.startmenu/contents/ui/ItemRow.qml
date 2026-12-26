/*
    A row with icon, title and an optional second line: used for
    "Recommended", the list of all apps and search results. The current row
    (keyboard) gets a soft fill and a small accent pill on the left, like the
    navigation of the ReBreeze apps.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: row

    property string title
    property string subtitle
    property var iconSource
    property int iconSize: Kirigami.Units.iconSizes.smallMedium
    property bool current
    property bool showCurrent: current
    // reached with the keyboard: a ring, as on every button of the panel
    property bool ring: false

    signal activated()
    signal contextMenuRequested(real x, real y)

    implicitHeight: Math.max(iconSize, content.implicitHeight) + Kirigami.Units.smallSpacing * 2 + 6
    Accessible.role: Accessible.ListItem
    Accessible.name: title + (subtitle ? ", " + subtitle : "")

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius + 2
        color: area.pressed ? root.pressFill
             : area.containsMouse ? root.hoverFill
             : row.showCurrent ? root.currentFill
             : "transparent"
    }
    Rectangle {
        visible: row.showCurrent
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: 3
        height: Math.round(parent.height * 0.4)
        radius: 1.5
        color: root.accent
    }

    Rectangle {
        visible: row.ring
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius + 2
        color: "transparent"
        border.width: 2
        border.color: Kirigami.Theme.focusColor
    }

    RowLayout {
        id: content
        anchors {
            left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
            leftMargin: Kirigami.Units.largeSpacing; rightMargin: Kirigami.Units.largeSpacing
        }
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            Layout.preferredWidth: row.iconSize
            Layout.preferredHeight: row.iconSize
            source: row.iconSource
            animated: false
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: row.title
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: row.subtitle
                elide: Text.ElideMiddle
                maximumLineCount: 1
                font: Kirigami.Theme.smallFont
                opacity: 0.65
                textFormat: Text.PlainText
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                row.contextMenuRequested(mouse.x, mouse.y);
            else
                row.activated();
        }
    }
}
