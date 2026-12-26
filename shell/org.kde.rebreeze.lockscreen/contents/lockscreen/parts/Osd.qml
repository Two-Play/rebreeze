/*
    Volume and brightness display on the lock screen. The greeter finds it
    by its object name and sets the properties below.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Rectangle {
    id: osd

    property int timeout: 1800
    property var osdValue: 0
    property int osdMaxValue: 100
    property string osdAdditionalText
    property string icon
    property bool showingProgress: false

    objectName: "onScreenDisplay"
    visible: false
    width: Math.max(220, label.implicitWidth + 48)
    height: 52
    radius: height / 2
    color: "#e61c1d21"
    border.width: 1
    border.color: "#26ffffff"

    function show() {
        opacity = 1;
        visible = true;
        hide.restart();
    }

    Rectangle {
        visible: osd.showingProgress
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: label.left
        anchors.leftMargin: 22
        anchors.rightMargin: 14
        height: 4
        radius: 2
        color: "#33ffffff"
        Rectangle {
            height: parent.height
            radius: 2
            color: "#f4f4f5"
            width: parent.width * Math.max(0, Math.min(1, Number(osd.osdValue) / Math.max(1, Math.min(osd.osdMaxValue, 100))))
        }
    }
    Text {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: osd.showingProgress ? parent.right : undefined
        anchors.rightMargin: 22
        anchors.horizontalCenter: osd.showingProgress ? undefined : parent.horizontalCenter
        text: osd.showingProgress ? i18nd("rebreeze-lockscreen", "%1 %", Math.round(Number(osd.osdValue)))
                                  : String(osd.osdValue)
        textFormat: Text.PlainText
        color: "#f4f4f5"
        font.pixelSize: 14
    }

    SequentialAnimation {
        id: hide
        PauseAnimation { duration: osd.timeout }
        NumberAnimation { target: osd; property: "opacity"; to: 0; duration: 160 }
        ScriptAction { script: { osd.visible = false; osd.opacity = 1; } }
    }
}
