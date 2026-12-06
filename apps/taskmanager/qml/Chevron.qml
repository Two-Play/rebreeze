/*
    A small chevron (˅), drawn here so it is a chevron in every icon theme
    (go-down is an arrow in some). Turns up when open.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: chevron

    property bool open: false
    property color color: Style.subText

    implicitWidth: Kirigami.Units.iconSizes.small * 0.75
    implicitHeight: implicitWidth
    rotation: open ? 180 : 0
    Behavior on rotation { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: chevron.color
            strokeWidth: Math.max(1.25, chevron.width / 8)
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: chevron.width * 0.15; startY: chevron.height * 0.35
            PathLine { x: chevron.width * 0.5; y: chevron.height * 0.68 }
            PathLine { x: chevron.width * 0.85; y: chevron.height * 0.35 }
        }
    }
}
