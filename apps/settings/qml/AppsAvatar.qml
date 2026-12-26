/*
    A round user picture, or the first letter of the name on the accent
    colour when there is none.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import ReBreeze.Ui

Item {
    id: root
    property string source
    property string name
    property real size: 48
    implicitWidth: size
    implicitHeight: size

    Image {
        id: picture
        anchors.fill: parent
        source: root.source !== "" ? Nav.fileUrl(root.source) : ""
        sourceSize.width: 256
        fillMode: Image.PreserveAspectCrop
        cache: false
        visible: false
    }
    Rectangle { id: round; anchors.fill: parent; radius: width / 2; layer.enabled: true; visible: false }
    MultiEffect {
        anchors.fill: parent
        source: picture
        maskEnabled: true
        maskSource: round
        visible: picture.status === Image.Ready
    }
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        visible: picture.status !== Image.Ready
        color: Style.accentSoft
        QQC2.Label {
            anchors.centerIn: parent
            text: root.name.charAt(0).toUpperCase()
            color: Style.accent
            font.pixelSize: parent.height * 0.42
            font.weight: Font.DemiBold
        }
    }
}
