/*
    Runde Symbol-Schaltfläche mit Hover-Fläche und optionaler Beschriftung,
    die beim Hover darunter bzw. darüber einblendet.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Item {
    id: button

    property string icon
    property string label
    property bool labelAbove: true
    property real size: 44
    property string fontFamily: "Inter"
    property bool active: false
    signal clicked()

    width: size
    height: size
    activeFocusOnTab: true

    Rectangle {
        id: face
        anchors.fill: parent
        radius: width / 2
        color: "#ffffff"
        opacity: mouse.pressed ? 0.18 : (mouse.containsMouse || button.activeFocus || button.active) ? 0.11 : 0.0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        border.width: button.activeFocus ? 1 : 0
        border.color: "#ffffff"
    }

    Image {
        anchors.centerIn: parent
        width: button.size * 0.46
        height: width
        sourceSize: Qt.size(width * 2, height * 2)
        source: "../icons/" + button.icon + ".svg"
        opacity: mouse.containsMouse || button.activeFocus ? 1.0 : 0.78
        scale: mouse.pressed ? 0.88 : 1.0
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    Text {
        id: tip
        text: button.label
        visible: text !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: button.labelAbove ? -height - 8 : parent.height + 8
        color: "#e4e4e7"
        font.family: button.fontFamily
        font.pixelSize: 12
        opacity: mouse.containsMouse || button.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
    Keys.onReturnPressed: button.clicked()
    Keys.onEnterPressed: button.clicked()
    Keys.onSpacePressed: button.clicked()
}
