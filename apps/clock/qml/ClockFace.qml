/*
    An analogue clock face: twelve marks, hour, minute and second hands.
    Light while the sun is up at the place, dark at night.

    ClockFace { hour: 14; minute: 5; second: 30; isDay: true }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Ui

Item {
    id: face

    property int hour: 0
    property int minute: 0
    property int second: 0
    property bool isDay: true
    property bool seconds: true

    readonly property color dial: isDay ? (Style.dark ? "#e8edf2" : "#ffffff") : (Style.dark ? "#1b2230" : "#26303f")
    readonly property color ink: isDay ? "#1f2328" : "#e8edf2"

    implicitWidth: 120
    implicitHeight: 120

    Rectangle {
        id: disc
        anchors.centerIn: parent
        width: Math.min(face.width, face.height)
        height: width
        radius: width / 2
        color: face.dial
        border.color: face.isDay ? Style.alpha("#000000", 0.12) : Style.alpha("#ffffff", 0.12)
        border.width: 1

        Repeater {
            model: 12
            delegate: Item {
                required property int index
                anchors.fill: parent
                rotation: index * 30
                Rectangle {
                    x: (parent.width - width) / 2
                    y: disc.width * 0.06
                    width: index % 3 === 0 ? 2.5 : 1.5
                    height: disc.width * (index % 3 === 0 ? 0.09 : 0.05)
                    radius: width / 2
                    color: Style.alpha(face.ink, index % 3 === 0 ? 0.8 : 0.45)
                }
            }
        }

        component Hand: Item {
            property real angle
            property real length
            property real thickness
            property color color
            anchors.fill: parent
            rotation: angle
            Rectangle {
                x: (parent.width - width) / 2
                y: parent.height / 2 - parent.height * parent.length / 2
                width: parent.thickness
                height: parent.height * parent.length / 2 + parent.thickness
                radius: width / 2
                color: parent.color
                antialiasing: true
            }
        }

        Hand {
            angle: (face.hour % 12) * 30 + face.minute * 0.5
            length: 0.5
            thickness: Math.max(3, disc.width * 0.04)
            color: face.ink
        }
        Hand {
            angle: face.minute * 6 + face.second * 0.1
            length: 0.75
            thickness: Math.max(2, disc.width * 0.025)
            color: face.ink
        }
        Hand {
            visible: face.seconds
            angle: face.second * 6
            length: 0.8
            thickness: 1.5
            color: Style.accent
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.max(5, disc.width * 0.06)
            height: width
            radius: width / 2
            color: Style.accent
        }
    }
}
