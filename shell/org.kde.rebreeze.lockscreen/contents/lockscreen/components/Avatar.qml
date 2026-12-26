/*
    Round user picture. Without a picture: initials on a tinted surface.
    Optional accent ring that softly pulses while typing.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects

Item {
    id: avatar

    property string source
    property string name
    property color accent: "#8fb4ff"
    property string fontFamily: Qt.application.font.family
    property real ring: 0          // 0 = no ring, 1 = full ring
    property real pulse: 0         // brief flash (e.g. on key press)

    readonly property bool hasImage: source !== "" && img.status === Image.Ready

    // Glow behind the picture
    Rectangle {
        anchors.centerIn: parent
        width: parent.width + 18 + 10 * avatar.pulse
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: Qt.rgba(avatar.accent.r, avatar.accent.g, avatar.accent.b, 0.18 * avatar.ring + 0.25 * avatar.pulse)
    }
    Rectangle {
        anchors.centerIn: parent
        width: parent.width + 8
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: avatar.accent
        opacity: avatar.ring
    }

    Rectangle {
        id: fallback
        anchors.fill: parent
        radius: width / 2
        visible: !avatar.hasImage
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint("#2a2b30", Qt.rgba(avatar.accent.r, avatar.accent.g, avatar.accent.b, 0.35)) }
            GradientStop { position: 1; color: "#1c1d21" }
        }
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
        Text {
            anchors.centerIn: parent
            text: {
                const parts = avatar.name.trim().split(/\s+/).filter(p => p.length);
                return parts.slice(0, 2).map(p => p[0].toUpperCase()).join("");
            }
            color: "#f4f4f5"
            font.family: avatar.fontFamily
            font.pixelSize: avatar.width * 0.36
            font.weight: Font.Light
        }
    }

    Image {
        id: img
        anchors.fill: parent
        source: avatar.source !== "" ? avatar.source : ""
        sourceSize: Qt.size(width * 2, height * 2)
        fillMode: Image.PreserveAspectCrop
        visible: false
        asynchronous: true
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: width / 2
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        visible: avatar.hasImage
        maskEnabled: true
        maskSource: mask
    }
}
