/*
    ReBreeze – start screen after signing in (KSplash).

    Like the Windows 11 welcome: on black (the sign-in screen fades to
    black, so the change is seamless) a ring of five dots that race
    around one after the other in the accent colour, "Welcome" below.
    Everything fades in at the start and out when Plasma is ready.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    color: "black"

    property int stage
    readonly property color accent: Kirigami.Theme.highlightColor
    // no animations at all when the user turned them off
    readonly property bool animate: Kirigami.Units.longDuration > 1

    onStageChanged: {
        if (stage === 2) fadeIn.start();
        else if (stage === 5) fadeOut.start();
    }

    Column {
        id: content
        anchors.centerIn: parent
        spacing: Kirigami.Units.gridUnit * 1.6
        opacity: 0

        // ---- the ring of dots -------------------------------------------
        Item {
            id: ring
            readonly property real size: Kirigami.Units.gridUnit * 3.2
            readonly property real dot: Math.max(5, size / 8)
            // one cycle: the dots start one after the other, run two
            // rounds (slow at the top, fast at the bottom) and leave again
            readonly property int gap: 110
            readonly property int run: 2200
            readonly property int rest: 250
            width: size
            height: size
            anchors.horizontalCenter: parent.horizontalCenter

            Repeater {
                model: 5
                delegate: Item {
                    id: arm
                    required property int index
                    anchors.fill: parent
                    Rectangle {
                        id: dot
                        x: (ring.width - width) / 2
                        y: 0
                        width: ring.dot
                        height: width
                        radius: width / 2
                        color: root.accent
                        opacity: root.animate ? 0 : 1
                    }
                    SequentialAnimation on rotation {
                        running: root.animate
                        loops: Animation.Infinite
                        PauseAnimation { duration: arm.index * ring.gap }
                        NumberAnimation { from: 0; to: 360; duration: ring.run / 2; easing.type: Easing.InOutCubic }
                        NumberAnimation { from: 360; to: 720; duration: ring.run / 2; easing.type: Easing.InOutCubic }
                        PauseAnimation { duration: (4 - arm.index) * ring.gap + ring.rest }
                    }
                    SequentialAnimation {
                        running: root.animate
                        loops: Animation.Infinite
                        PauseAnimation { duration: arm.index * ring.gap }
                        NumberAnimation { target: dot; property: "opacity"; from: 0; to: 1; duration: 150 }
                        PauseAnimation { duration: ring.run - 300 }
                        NumberAnimation { target: dot; property: "opacity"; from: 1; to: 0; duration: 150 }
                        PauseAnimation { duration: (4 - arm.index) * ring.gap + ring.rest }
                    }
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.locale().name.startsWith("de") ? "Willkommen" : "Welcome"
            color: "#f2f2f2"
            font.family: "Inter"
            font.pixelSize: Kirigami.Units.gridUnit * 1.6
            font.weight: Font.Light
            Accessible.name: text
            Accessible.role: Accessible.StaticText
        }
    }

    OpacityAnimator {
        id: fadeIn
        target: content
        from: 0
        to: 1
        duration: root.animate ? 500 : 0
        easing.type: Easing.OutCubic
    }
    OpacityAnimator {
        id: fadeOut
        target: content
        from: 1
        to: 0
        duration: root.animate ? 400 : 0
        easing.type: Easing.InCubic
    }
}
