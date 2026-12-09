/*
    The cover of a song or album, the frame of a video, or – when there is
    none – a calm symbol on a soft accent surface. Rounded corners.

    CoverArt { source: item.cover; video: item.video }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: art

    property string source
    property bool video: false
    property real radius: Style.radius
    // a round picture (artists)
    property bool round: false
    property string fallbackIcon: video ? "video-x-generic-symbolic" : "media-album-cover"
    readonly property bool loaded: picture.status === Image.Ready
    property int fillMode: Image.PreserveAspectCrop
    // loaded in steps of 64 pixels: resizing the window does not reload it every pixel
    readonly property int pixels: Math.max(64, Math.ceil(width * Screen.devicePixelRatio / 64) * 64)

    implicitWidth: Kirigami.Units.gridUnit * 3
    implicitHeight: implicitWidth

    Rectangle {
        id: ground
        anchors.fill: parent
        radius: art.round ? width / 2 : art.radius
        color: Style.accentSoft
        visible: !art.loaded
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.round(Math.min(parent.width, parent.height) * 0.42)
            height: width
            source: art.fallbackIcon
            fallback: art.video ? "video-x-generic" : "audio-x-generic"
            isMask: true
            color: Style.accent
            opacity: 0.85
        }
    }

    Image {
        id: picture
        anchors.fill: parent
        source: art.source
        sourceSize.width: art.pixels
        sourceSize.height: art.video ? Math.round(art.pixels * 9 / 16) : art.pixels
        fillMode: art.fillMode
        asynchronous: true
        cache: true
        visible: false
        smooth: true
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: art.round ? width / 2 : art.radius
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: picture
        visible: art.loaded
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
    // a thin edge, so light covers stand out on light surfaces
    Rectangle {
        anchors.fill: parent
        radius: art.round ? width / 2 : art.radius
        color: "transparent"
        border.color: Style.cardBorder
        visible: art.loaded
    }
}
