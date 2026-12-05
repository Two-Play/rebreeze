/*
    Background: either a blurred, darkened image or a generated anthracite gradient
    with a slowly drifting colour sheen
    (three soft light spots in the accent colour, barely perceptibly moving).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

Item {
    id: bg

    property color accent: "#8fb4ff"
    property string image: ""
    property real blur: 0.7
    property real dim: 0.45
    // 1 = sharp image (lock view), 0 = blurred (sign-in)
    property real reveal: 0

    readonly property bool hasImage: image !== "" && picture.status === Image.Ready

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#141518" }
            GradientStop { position: 1.0; color: "#0b0c0e" }
        }
    }

    // ---- Colour sheen ------------------------------------------------------
    Item {
        id: glow
        anchors.fill: parent
        visible: !bg.hasImage

        component Blob: Shape {
            id: blob
            property color tint
            property real cx
            property real cy
            property real radius
            property real strength: 0.22
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: blob.cx; centerY: blob.cy; centerRadius: blob.radius
                    focalX: blob.cx; focalY: blob.cy
                    GradientStop { position: 0.0; color: Qt.rgba(blob.tint.r, blob.tint.g, blob.tint.b, blob.strength) }
                    GradientStop { position: 0.45; color: Qt.rgba(blob.tint.r, blob.tint.g, blob.tint.b, blob.strength * 0.35) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                startX: 0; startY: 0
                PathLine { x: glow.width; y: 0 }
                PathLine { x: glow.width; y: glow.height }
                PathLine { x: 0; y: glow.height }
                PathLine { x: 0; y: 0 }
            }
        }

        // Drift: each spot slowly sways along its own path
        property real t: 0
        NumberAnimation on t { from: 0; to: Math.PI * 2; duration: 90000; loops: Animation.Infinite }

        Blob {
            tint: bg.accent
            cx: glow.width * (0.22 + 0.06 * Math.sin(glow.t))
            cy: glow.height * (0.78 + 0.05 * Math.cos(glow.t * 2))
            radius: Math.max(glow.width, glow.height) * 0.55
            strength: 0.20
        }
        Blob {
            tint: Qt.tint(bg.accent, "#40ffffff")
            cx: glow.width * (0.82 + 0.05 * Math.cos(glow.t))
            cy: glow.height * (0.18 + 0.06 * Math.sin(glow.t * 2))
            radius: Math.max(glow.width, glow.height) * 0.45
            strength: 0.12
        }
        Blob {
            tint: Qt.darker(bg.accent, 1.8)
            cx: glow.width * (0.55 + 0.08 * Math.sin(glow.t * 3))
            cy: glow.height * (0.55 + 0.04 * Math.cos(glow.t))
            radius: Math.max(glow.width, glow.height) * 0.6
            strength: 0.16
        }
    }

    // ---- Image ---------------------------------------------------------------
    // Strong, soft blur as on macOS/Windows: the image is loaded small
    // (the details are not needed anyway), then blurred over a large area
    // and slightly more saturated.
    Image {
        id: picture
        anchors.fill: parent
        source: bg.image !== "" ? "file://" + bg.image : ""
        sourceSize.width: 720
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: picture
        visible: bg.hasImage
        blurEnabled: bg.blur > 0
        blur: bg.blur
        blurMax: 64
        blurMultiplier: 1.6
        saturation: 0.25
        autoPaddingEnabled: false
    }
    // Sharp image for the lock view, fades into the blurred one
    Image {
        id: sharp
        anchors.fill: parent
        source: bg.image !== "" ? "file://" + bg.image : ""
        sourceSize.width: Math.min(3840, bg.width)
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        visible: bg.hasImage && opacity > 0
        opacity: status === Image.Ready ? bg.reveal : 0
        // a little zoom while unlocking, like Windows
        scale: 1 + 0.03 * (1 - bg.reveal)
    }
    Rectangle {
        anchors.fill: parent
        visible: bg.hasImage
        color: "#0b0c0e"
        opacity: bg.dim * (1 - bg.reveal) + 0.12 * bg.reveal
    }

    // subtle vignette, keeps the edges calm
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: bg.width / 2; centerY: bg.height / 2
                centerRadius: Math.max(bg.width, bg.height) * 0.75
                focalX: centerX; focalY: centerY
                GradientStop { position: 0.55; color: "transparent" }
                GradientStop { position: 1.0; color: "#99000000" }
            }
            startX: 0; startY: 0
            PathLine { x: bg.width; y: 0 }
            PathLine { x: bg.width; y: bg.height }
            PathLine { x: 0; y: bg.height }
            PathLine { x: 0; y: 0 }
        }
    }
}
