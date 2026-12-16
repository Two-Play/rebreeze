/*
    A timer in a small window of its own, above all others: a ring, the
    time left and the name, pause or start, and close. Dragging anywhere
    moves it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: mini

    required property string timerId
    signal closeRequested()

    // the row of the timer, live
    property var info: Timers.get(timerId)
    Connections {
        target: Timers
        function onDataChanged() { mini.info = Timers.get(mini.timerId); }
        function onStateChanged() { mini.info = Timers.get(mini.timerId); }
    }
    readonly property bool ringing: info.timerState === 3
    readonly property bool running: info.timerState === 1

    // the window is found by its title to keep it above the others
    title: i18nc("the title of a timer's small window", "%1 (timer)", info.name || "")
    width: Kirigami.Units.gridUnit * 14
    height: Kirigami.Units.gridUnit * 4.6
    minimumWidth: width
    maximumWidth: width
    minimumHeight: height
    maximumHeight: height
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    visible: true
    color: "transparent"

    onVisibleChanged: if (visible) Qt.callLater(() => System.keepAbove(mini, true))
    Component.onCompleted: Qt.callLater(() => System.keepAbove(mini, true))
    onClosing: mini.closeRequested()

    Rectangle {
        anchors.fill: parent
        radius: Style.radiusLarge
        color: mini.ringing ? Qt.tint(Style.window, Style.alpha(Style.accent, 0.25)) : Style.window
        border.color: mini.ringing ? Style.accent : Style.cardBorder

        DragHandler {
            target: null
            onActiveChanged: if (active) mini.startSystemMove()
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing
            ProgressRing {
                value: mini.ringing ? 1 : (mini.info.progress || 0)
                color: mini.ringing ? Style.negative : Style.accent
                thickness: 4
                Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                QQC2.Label {
                    objectName: "miniTime"
                    text: mini.ringing ? i18n("Time is up") : (mini.info.remainingText || "")
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.6
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: mini.info.name || ""
                    color: Style.subText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            QQC2.ToolButton {
                icon.name: mini.running ? "media-playback-pause" : mini.ringing ? "media-playback-stop" : "media-playback-start"
                display: QQC2.AbstractButton.IconOnly
                text: mini.running ? i18n("Pause") : mini.ringing ? i18n("Stop") : i18n("Start")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                onClicked: {
                    if (mini.running) Timers.pause(mini.timerId);
                    else if (mini.ringing) Timers.reset(mini.timerId);
                    else Timers.start(mini.timerId);
                }
            }
            QQC2.ToolButton {
                icon.name: "window-close-symbolic"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Close the small window")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                onClicked: mini.closeRequested()
            }
        }
    }
}
