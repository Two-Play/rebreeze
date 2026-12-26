/*
    The microphone's level as a row of short segments: green, then
    yellow from −12 dB, red from −3 dB.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: meter

    // 0 … 1 for −60 … 0 dB
    property real level: 0
    readonly property int segments: 30
    implicitHeight: Kirigami.Units.smallSpacing * 1.5
    implicitWidth: Kirigami.Units.gridUnit * 16
    Accessible.role: Accessible.ProgressBar
    Accessible.name: i18n("Input level")

    // falls back slowly, so short peaks stay readable
    property real shown: 0
    onLevelChanged: if (level > shown) shown = level
    Timer {
        interval: 50
        repeat: true
        running: meter.shown > 0
        onTriggered: meter.shown = Math.max(meter.level, meter.shown - 0.03)
    }

    Row {
        anchors.fill: parent
        spacing: 2
        Repeater {
            model: meter.segments
            Rectangle {
                required property int index
                readonly property real at: (index + 1) / meter.segments
                width: (meter.width - (meter.segments - 1) * 2) / meter.segments
                height: meter.height
                radius: height / 2
                color: at > 57 / 60 ? Style.negative : at > 48 / 60 ? Style.neutral : Style.positive
                opacity: at <= meter.shown ? 1 : 0.14
            }
        }
    }
}
