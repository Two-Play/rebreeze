/*
    Round icon button: hover and press surface, a clear focus ring for the
    keyboard, a label that fades in on hover or focus, a name for screen
    readers.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Item {
    id: button

    property string icon
    property string label
    property bool labelAbove: true
    property real size: 44
    property color accent: "#60cdff"
    property bool checked: false
    signal clicked()

    width: size
    height: size
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.focusable: true
    Accessible.onPressAction: if (enabled) button.clicked()

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "#ffffff"
        opacity: mouse.pressed ? 0.22 : (mouse.containsMouse || button.activeFocus || button.checked) ? 0.14 : 0.0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    // focus ring: accent on a dark outline, visible on any wallpaper
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: width / 2
        color: "transparent"
        visible: button.activeFocus
        border.width: 2
        border.color: button.accent
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: "#99000000"
        }
    }

    Image {
        anchors.centerIn: parent
        width: Math.round(button.size * 0.46)
        height: width
        sourceSize: Qt.size(width * 2, height * 2)
        source: button.icon !== "" ? "../icons/" + button.icon + ".svg" : ""
        opacity: !button.enabled ? 0.4 : (mouse.containsMouse || button.activeFocus ? 1.0 : 0.82)
        scale: mouse.pressed ? 0.88 : 1.0
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    Rectangle {
        id: tip
        visible: opacity > 0 && button.label !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        // keep the label inside the screen at the edges
        anchors.horizontalCenterOffset: {
            const scene = button.mapToItem(null, button.width / 2, 0).x;
            const w = button.Window.width || 0;
            if (w <= 0) return 0;
            const left = scene - width / 2, right = scene + width / 2;
            return left < 8 ? 8 - left : (right > w - 8 ? w - 8 - right : 0);
        }
        y: button.labelAbove ? -height - 10 : parent.height + 10
        width: tipText.implicitWidth + 20
        height: tipText.implicitHeight + 10
        radius: 6
        color: "#e61c1d21"
        border.width: 1
        border.color: "#26ffffff"
        opacity: mouse.containsMouse || button.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Text {
            id: tipText
            anchors.centerIn: parent
            text: button.label
            textFormat: Text.PlainText
            color: "#f4f4f5"
            font.pixelSize: 12
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { button.forceActiveFocus(Qt.MouseFocusReason); button.clicked(); }
    }
    Keys.onReturnPressed: button.clicked()
    Keys.onEnterPressed: button.clicked()
    Keys.onSpacePressed: button.clicked()
}
