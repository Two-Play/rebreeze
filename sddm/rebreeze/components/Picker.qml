/*
    Auswahl (Sitzung, Tastaturlayout): kleine Pille mit Symbol und aktuellem
    Eintrag; klappt eine Acryl-Liste nach oben auf.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Item {
    id: picker

    property string icon
    property var entries: []          // Liste von Texten
    property int currentIndex: 0
    property color accent: "#8fb4ff"
    property string fontFamily: "Inter"
    property bool open: false
    signal picked(int index)

    width: pill.width
    height: 36
    activeFocusOnTab: true
    visible: entries.length > 1

    Rectangle {
        id: pill
        height: parent.height
        width: row.implicitWidth + 28
        radius: height / 2
        color: Qt.rgba(1, 1, 1, area.containsMouse || picker.open || picker.activeFocus ? 0.11 : 0.05)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, picker.activeFocus ? 0.35 : 0.08)
        Behavior on color { ColorAnimation { duration: 160 } }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 16; height: 16
                sourceSize: Qt.size(32, 32)
                source: "../icons/" + picker.icon + ".svg"
                opacity: 0.8
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: picker.entries[picker.currentIndex] ?? ""
                color: "#e4e4e7"
                font.family: picker.fontFamily
                font.pixelSize: 13
            }
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 12; height: 12
                sourceSize: Qt.size(24, 24)
                source: "../icons/chevron.svg"
                opacity: 0.6
                rotation: picker.open ? 0 : 180
                Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: picker.open = !picker.open
        }
    }

    // ---- Liste -------------------------------------------------------------
    Rectangle {
        id: list
        z: 100
        width: Math.max(pill.width, column.implicitWidth + 12)
        height: column.implicitHeight + 12
        y: -height - 8 + (picker.open ? 0 : 12)
        radius: 14
        color: Qt.rgba(0.11, 0.115, 0.13, 0.94)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        opacity: picker.open ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        Column {
            id: column
            x: 6; y: 6
            Repeater {
                model: picker.entries
                delegate: Rectangle {
                    required property int index
                    required property string modelData
                    width: list.width - 12
                    height: 34
                    radius: 9
                    color: Qt.rgba(1, 1, 1, rowArea.containsMouse ? 0.08 : 0)
                    Rectangle {          // Akzent-Pille wie in der Taskleiste
                        visible: index === picker.currentIndex
                        width: 3; height: 14; radius: 1.5
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        color: picker.accent
                    }
                    Text {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData
                        color: index === picker.currentIndex ? "#ffffff" : "#c8c9ce"
                        font.family: picker.fontFamily
                        font.pixelSize: 13
                        rightPadding: 14
                    }
                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            picker.currentIndex = index;
                            picker.picked(index);
                            picker.open = false;
                        }
                    }
                }
            }
        }
    }

    Keys.onReturnPressed: open = !open
    Keys.onSpacePressed: open = !open
    Keys.onEscapePressed: open = false
    Keys.onUpPressed: { currentIndex = Math.max(0, currentIndex - 1); picked(currentIndex); }
    Keys.onDownPressed: { currentIndex = Math.min(entries.length - 1, currentIndex + 1); picked(currentIndex); }
    onActiveFocusChanged: if (!activeFocus) open = false
}
