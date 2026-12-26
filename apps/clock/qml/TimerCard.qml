/*
    One timer: its name, a large ring with the time left in the middle and
    when it ends, and its buttons: start or pause, reset, a minute more,
    the small window, and a menu to change or remove it. A timer that has
    run out pulses red until it is stopped.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Rectangle {
    id: card

    required property string timerId
    required property string name
    required property int timerState
    required property real progress
    required property string remainingText
    required property var endsAt
    required property var duration
    signal editRequested(string id)
    signal miniRequested(string id)

    readonly property bool running: timerState === 1
    readonly property bool paused: timerState === 2
    readonly property bool ringing: timerState === 3

    objectName: "timer-" + timerId
    implicitHeight: column.implicitHeight + Kirigami.Units.gridUnit * 2
    radius: Style.radiusLarge
    color: ringing ? Style.alpha(Style.negative, Style.dark ? 0.14 : 0.08) : Style.card
    border.color: ringing ? Style.alpha(Style.negative, 0.5) : Style.cardBorder
    Behavior on color { ColorAnimation { duration: Style.fast } }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                objectName: "name"
                text: card.name
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.ToolButton {
                objectName: "menuButton"
                icon.name: "overflow-menu"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("More")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: menu.popup(this, 0, height, [
                    { id: "edit", text: i18n("Change name and length…"), icon: "document-edit" },
                    { id: "mini", text: i18n("Show in a small window"), icon: "window-pin" },
                    { separator: true },
                    { id: "remove", text: i18n("Remove timer"), icon: "edit-delete" }])
            }
        }

        ProgressRing {
            id: ring
            objectName: "ring"
            value: card.ringing ? 1 : card.progress
            color: card.ringing ? Style.negative : card.paused ? Style.subText : Style.accent
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
            Layout.preferredHeight: Kirigami.Units.gridUnit * 10
            SequentialAnimation on opacity {
                running: card.ringing
                loops: Animation.Infinite
                onStopped: ring.opacity = 1
                NumberAnimation { to: 0.35; duration: 500; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0
                QQC2.Label {
                    objectName: "remaining"
                    Layout.alignment: Qt.AlignHCenter
                    text: card.ringing ? i18n("Time is up") : card.remainingText
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * (card.ringing ? 1.5 : card.remainingText.length > 5 ? 2.2 : 2.8)
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: Config.use24, card.running ? i18n("Ends at %1", Config.timeText(card.endsAt))
                        : card.paused ? i18n("Paused")
                        : card.ringing ? "" : Timers.durationText(card.duration)
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    visible: text !== ""
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing
            QQC2.ToolButton {
                objectName: "resetButton"
                icon.name: "chronometer-reset"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Reset")
                enabled: card.timerState !== 0
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: Timers.reset(card.timerId)
            }
            // the main button, round and filled
            QQC2.AbstractButton {
                id: main
                objectName: "startButton"
                text: card.running ? i18n("Pause") : card.ringing ? i18n("Stop") : card.paused ? i18n("Resume") : i18n("Start")
                hoverEnabled: true
                implicitWidth: Kirigami.Units.gridUnit * 2.6
                implicitHeight: implicitWidth
                Accessible.name: text
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: {
                    if (card.running) Timers.pause(card.timerId);
                    else if (card.ringing) Timers.reset(card.timerId);
                    else Timers.start(card.timerId);
                }
                background: Rectangle {
                    radius: width / 2
                    color: main.down ? Qt.darker(Style.accent, 1.15) : main.hovered ? Qt.lighter(Style.accent, 1.08) : Style.accent
                }
                contentItem: Item {
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.small
                        height: width
                        source: card.running ? "media-playback-pause" : card.ringing ? "media-playback-stop" : "media-playback-start"
                        isMask: true
                        color: Style.accentText
                    }
                }
            }
            QQC2.Button {
                objectName: "plusMinute"
                text: i18nc("one minute more on a timer", "+1 min")
                onClicked: Timers.addMinute(card.timerId)
            }
            QQC2.ToolButton {
                objectName: "miniButton"
                icon.name: "window-pin"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Show in a small window, always on top")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: card.miniRequested(card.timerId)
            }
        }
    }

    Native.NativeMenu {
        id: menu
        onTriggered: key => {
            if (key === "edit") card.editRequested(card.timerId);
            else if (key === "mini") card.miniRequested(card.timerId);
            else if (key === "remove") Timers.remove(card.timerId);
        }
    }
}
