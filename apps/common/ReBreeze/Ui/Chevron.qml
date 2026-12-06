/*
    A small chevron, drawn here so it is a chevron in every icon theme
    (go-down or arrow-right are arrows in some). Used for everything that
    opens, leads on or sorts: expanders, drop-down buttons, cards that open
    a page, breadcrumbs, sort order.

        Chevron { direction: "right" }              // leads on
        Chevron { open: expander.expanded }         // ˅ turns to ˄
        Chevron { direction: "right"; open: menu.opened }   // › turns to ˅

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

Item {
    id: chevron

    // where it points while closed: "down", "right", "up" or "left"
    property string direction: "down"
    // open: down turns up, right turns down (a quarter or half turn)
    property bool open: false
    property color color: Style.subText
    // the size of the icon box the chevron is drawn in
    property real size: Kirigami.Units.iconSizes.small

    readonly property real baseAngle: ({ down: 0, left: 90, up: 180, right: -90 })[direction] ?? 0

    implicitWidth: size
    implicitHeight: size
    rotation: baseAngle + (open ? (direction === "right" ? 90 : direction === "left" ? -90 : 180) : 0)
    Behavior on rotation { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }

    Shape {
        // the stroke sits in the middle 60 % of the box, like an icon
        anchors.centerIn: parent
        width: chevron.size * 0.62
        height: width
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: chevron.color
            strokeWidth: Math.max(1.25, chevron.size / 12)
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 0; startY: chevron.size * 0.62 * 0.3
            PathLine { x: chevron.size * 0.62 * 0.5; y: chevron.size * 0.62 * 0.72 }
            PathLine { x: chevron.size * 0.62; y: chevron.size * 0.62 * 0.3 }
        }
    }
}
