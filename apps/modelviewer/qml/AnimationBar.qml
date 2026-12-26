/*
    The animations of the model, floating at the bottom of the view: play
    and pause, which animation, the time line to jump to a moment, and how
    fast it plays.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Rectangle {
    id: bar
    objectName: "animationBar"
    // the ModelView
    property var view: null
    property var menu: null
    readonly property var speeds: [0.25, 0.5, 1, 1.5, 2]

    implicitWidth: row.implicitWidth + Kirigami.Units.smallSpacing * 4
    implicitHeight: row.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: Style.radiusLarge
    color: Style.raisedSolid
    border.color: Style.cardBorder

    function clock(s) {
        const m = Math.floor(s / 60);
        const rest = s - m * 60;
        return i18nc("minutes:seconds", "%1:%2", m, (rest < 10 ? "0" : "") + rest.toLocaleString(Qt.locale(), "f", 1));
    }
    function speedText(s) {
        return i18nc("playback speed", "%1×", s.toLocaleString(Qt.locale(), "f", s % 1 === 0 ? 0 : (s * 2) % 1 === 0 ? 1 : 2));
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        width: Math.max(implicitWidth, bar.width - Kirigami.Units.smallSpacing * 4)
        spacing: Kirigami.Units.smallSpacing

        BarButton {
            objectName: "playPause"
            icon.name: bar.view.playing ? "media-playback-pause" : "media-playback-start"
            text: bar.view.playing ? i18n("Pause") : i18n("Play")
            shortcut: i18nc("key", "Space")
            onClicked: bar.view.playing = !bar.view.playing
        }
        QQC2.ToolButton {
            id: pick
            objectName: "animationPicker"
            text: bar.view.animationName(bar.view.animationIndex)
            icon.name: "go-down-symbolic"
            LayoutMirroring.enabled: true
            enabled: bar.view.animationCount > 1
            Layout.maximumWidth: Kirigami.Units.gridUnit * 10
            QQC2.ToolTip.text: i18n("Animation")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            onClicked: {
                const entries = [];
                for (let i = 0; i < bar.view.animationCount; ++i)
                    entries.push({ id: "animation:" + i, text: bar.view.animationName(i), radio: "animation", checked: i === bar.view.animationIndex });
                bar.menu.toggle(pick, 0, -Kirigami.Units.smallSpacing, entries);
            }
        }
        QQC2.Label {
            objectName: "timeLabel"
            text: bar.clock(bar.view.time) + " / " + bar.clock(bar.view.duration)
            font.features: { "tnum": 1 }
            color: Style.subText
        }
        QQC2.Slider {
            id: timeline
            objectName: "timeline"
            Layout.fillWidth: true
            Layout.minimumWidth: Kirigami.Units.gridUnit * 8
            from: 0
            to: Math.max(0.001, bar.view.duration)
            value: bar.view.time
            onMoved: bar.view.seek(value)
            Accessible.name: i18n("Time")
        }
        QQC2.ToolButton {
            id: speed
            objectName: "speed"
            text: bar.speedText(bar.view.speed)
            font.features: { "tnum": 1 }
            QQC2.ToolTip.text: i18n("Speed")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            onClicked: {
                bar.menu.rightAligned = true;
                bar.menu.toggle(speed, speed.width, -Kirigami.Units.smallSpacing,
                                bar.speeds.map(s => ({ id: "speed:" + s, text: bar.speedText(s), radio: "speed", checked: s === bar.view.speed })));
                bar.menu.rightAligned = false;
            }
        }
    }
}
