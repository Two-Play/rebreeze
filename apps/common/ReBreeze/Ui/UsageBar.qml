/*
    How full something is (drive, memory, processor): a thin bar on a
    quiet track, red from warnAt on. Grows in when shown and glides to
    every new value.

    UsageBar { value: 0.42 }    // 0 … 1
    UsageBar { indeterminate: true }    // busy, how far is not known

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar

    property real value: 0
    property real warnAt: 0.9
    property bool warn: value >= warnAt
    // how long it takes to reach a new value
    property int duration: Style.animDuration * 2
    property int easing: Easing.OutCubic
    // something is going on, but not how far: a piece glides across
    property bool indeterminate: false

    // the shown value: starts at 0 and follows value smoothly
    property real shown: 0
    Behavior on shown { NumberAnimation { duration: bar.duration; easing.type: bar.easing } }
    Component.onCompleted: shown = Qt.binding(() => Math.max(0, Math.min(1, bar.value)))

    Layout.fillWidth: true
    implicitHeight: 4
    radius: height / 2
    color: Style.track

    clip: true

    Accessible.role: Accessible.ProgressBar
    Accessible.description: bar.indeterminate ? "" : Math.round(Math.max(0, Math.min(1, bar.value)) * 100) + " %"

    Rectangle {
        visible: !bar.indeterminate
        width: parent.width * bar.shown
        height: parent.height
        radius: height / 2
        color: bar.warn ? Style.negative : Style.accent
        Behavior on color { ColorAnimation { duration: Style.animDuration } }
    }
    Rectangle {
        id: glider
        visible: bar.indeterminate
        width: parent.width * 0.3
        height: parent.height
        radius: height / 2
        color: Style.accent
        NumberAnimation on x {
            // with animations off (animDuration 0) it stands still
            running: bar.indeterminate && bar.visible && Style.animDuration > 0
            loops: Animation.Infinite
            from: -glider.width
            to: bar.width
            duration: 1300
            easing.type: Easing.InOutSine
        }
    }
}
