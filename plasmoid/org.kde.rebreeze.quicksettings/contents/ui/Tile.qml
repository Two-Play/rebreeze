/*
    Quick settings tile: a rounded button (accent when on),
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

    // keyboard: Tab reaches the switch, and the arrow ("more") when there is one;
    // Space/Enter/Return activate (the screen reader gets the same through Accessible)
    readonly property alias mainItem: main
    readonly property alias chevronItem: chevron
    function activateMain() { tile.toggled(); }
    function activateDetails() { if (tile.hasDetails) tile.detailsRequested(); }

    readonly property color accent: root.accent
    readonly property color onAccent: root.onAccent
    readonly property color neutral: Qt.alpha(Kirigami.Theme.textColor, 0.07)
    readonly property color border: Qt.alpha(Kirigami.Theme.textColor, checked ? 0 : 0.10)
    // One answer to the pointer for the whole tile: it gets a little lighter
    // wherever the pointer is on it (not one half lighter than the other),
    // and only the half that is pressed gets darker. All of it fades (as in
    // the panel: PanelHighlight.qml); nothing changes its size or place.
    readonly property bool hovered: mainArea.containsMouse || chevronArea.containsMouse
    readonly property int fade: 156
    function partColor(pressed) {
        return Qt.alpha(tile.checked ? "black" : Kirigami.Theme.textColor, pressed ? (tile.checked ? 0.16 : 0.10) : 0);
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.6

        Rectangle {
            id: body
            anchors.fill: parent
            radius: 6
            color: tile.checked ? tile.accent : tile.neutral
            border.color: tile.border
            border.width: 1
            Behavior on color { ColorAnimation { duration: tile.fade } }
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: tile.checked ? "white" : Kirigami.Theme.textColor
                opacity: tile.hovered ? (tile.checked ? 0.14 : 0.06) : 0
                Behavior on opacity { NumberAnimation { duration: tile.fade; easing.type: Easing.OutCubic } }
            }
        }

        // left part (or all): switch on/off
        Rectangle {
            id: main
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: tile.hasDetails ? parent.width - chevron.width : parent.width
            // square towards the chevron (one shape: a second, see-through
            // rectangle on top showed as a bright stripe)
            radius: body.radius
            topRightRadius: tile.hasDetails ? 0 : radius
            bottomRightRadius: topRightRadius
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.name: tile.text
            Accessible.checked: tile.checked
            Accessible.focusable: true
            Accessible.onToggleAction: tile.activateMain()
            Accessible.onPressAction: tile.activateMain()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    tile.activateMain();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right && tile.hasDetails && !event.modifiers) {
                    chevron.forceActiveFocus(Qt.TabFocusReason);
                    event.accepted = true;
                }
            }
            FocusRing { visible: main.activeFocus }
            color: tile.partColor(mainArea.pressed)
            Behavior on color { ColorAnimation { duration: tile.fade } }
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
            topLeftRadius: 0
            bottomLeftRadius: 0
            color: tile.partColor(chevronArea.pressed)
            Behavior on color { ColorAnimation { duration: tile.fade } }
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
            activeFocusOnTab: tile.hasDetails
            Accessible.role: Accessible.Button
            Accessible.name: i18n("More options for %1", tile.text)
            Accessible.focusable: true
            Accessible.onPressAction: tile.activateDetails()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    tile.activateDetails();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left && !event.modifiers) {
                    main.forceActiveFocus(Qt.TabFocusReason);
                    event.accepted = true;
                }
            }
            FocusRing { visible: chevron.activeFocus }
        }
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        // a long name (e.g. of the network) must not widen the grid cell
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        text: tile.text
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        maximumLineCount: 1
        font: Kirigami.Theme.smallFont
    }
}
