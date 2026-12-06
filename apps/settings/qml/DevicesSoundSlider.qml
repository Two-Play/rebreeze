/*
    Volume slider of the sound page: the percentage beside it and the
    live level of the device or app drawn under the groove. Goes up to
    150 % when "Allow louder than 100 %" is on (like KDE's module), and
    plays the volume feedback sound when the user lets go of it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.volume
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: ls
    property var target            // a Sink, Source or stream object (level meter)
    property real volume
    property bool muted
    property bool writable: true
    property bool louder: false    // allow up to 150 %
    property bool meter: true
    property int step: 5           // percent per key/wheel step
    // a sink index to play the feedback sound on, -1 for none
    property int feedbackSink: -1
    property string label: i18n("Volume")
    signal moved(real value)
    spacing: 3
    Layout.preferredWidth: Kirigami.Units.gridUnit * 13

    function percent(v) { return Math.round(v / PulseAudio.NormalVolume * 100); }

    VolumeFeedback { id: feedback }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.Slider {
            WheelGuard {}
            id: slider
            Layout.fillWidth: true
            from: PulseAudio.MinimalVolume
            to: ls.louder || ls.volume > PulseAudio.NormalVolume ? PulseAudio.MaximalVolume : PulseAudio.NormalVolume
            stepSize: PulseAudio.NormalVolume / 100 * ls.step
            value: ls.volume
            enabled: ls.writable
            opacity: ls.muted ? 0.5 : 1
            // snap to whole percents, so the label and PipeWire agree
            onMoved: ls.moved(Math.round(value / PulseAudio.NormalVolume * 100) * PulseAudio.NormalVolume / 100)
            onPressedChanged: if (!pressed && ls.feedbackSink >= 0 && feedback.valid) feedback.play(ls.feedbackSink)
            Accessible.name: ls.label
        }
        QQC2.Label {
            text: i18nc("volume percentage", "%1 %", ls.percent(slider.value))
            color: Style.subText
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.4
        }
    }
    VolumeMonitor {
        id: monitor
        target: ls.meter && ls.visible && !ls.muted ? ls.target : null
    }
    Rectangle {
        visible: ls.meter && monitor.available
        Layout.fillWidth: true
        Layout.rightMargin: Kirigami.Units.gridUnit * 2.4 + Kirigami.Units.smallSpacing
        implicitHeight: 3
        radius: 1.5
        color: Style.cardBorder
        Rectangle {
            height: parent.height
            radius: parent.radius
            width: parent.width * Math.min(1, monitor.volume)
            color: Style.accent
            Behavior on width { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        }
    }
}
