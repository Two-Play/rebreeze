/*
    A circular progress: a soft track and an arc of the accent colour
    that shrinks clockwise from the top as the time runs out. Its children
    sit in the middle.

    ProgressRing { value: 0.75; Label { anchors.centerIn: parent; … } }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Shapes
import ReBreeze.Ui

Item {
    id: ring

    // 0 … 1, what is left
    property real value: 1
    property real thickness: Math.max(4, width * 0.045)
    property color color: Style.accent
    property color trackColor: Style.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)
    // glides between the updates
    property bool animated: true
    property real shown: value
    Behavior on shown {
        enabled: ring.animated
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    implicitWidth: 200
    implicitHeight: 200

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.trackColor
            strokeWidth: ring.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: (Math.min(ring.width, ring.height) - ring.thickness) / 2
                radiusY: radiusX
                startAngle: 0
                sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.shown > 0.0005 ? ring.color : "transparent"
            strokeWidth: ring.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: (Math.min(ring.width, ring.height) - ring.thickness) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: 360 * Math.max(0, Math.min(1, ring.shown))
            }
        }
    }
}
