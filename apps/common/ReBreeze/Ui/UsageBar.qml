/*
    How full something is (drive, memory, processor): a thin bar on a
    quiet track, red from warnAt on. Grows in when shown and glides to
    every new value.

    UsageBar { value: 0.42 }    // 0 … 1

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

    // the shown value: starts at 0 and follows value smoothly
    property real shown: 0
    Behavior on shown { NumberAnimation { duration: bar.duration; easing.type: bar.easing } }
    Component.onCompleted: shown = Qt.binding(() => Math.max(0, Math.min(1, bar.value)))

    Layout.fillWidth: true
    implicitHeight: 4
    radius: height / 2
    color: Style.track

    Rectangle {
        width: parent.width * bar.shown
        height: parent.height
        radius: height / 2
        color: bar.warn ? Style.negative : Style.accent
        Behavior on color { ColorAnimation { duration: Style.animDuration } }
    }
}
