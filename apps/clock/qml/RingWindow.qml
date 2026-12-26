/*
    The window of a ringing alarm: over everything, the size of the
    screen, with the time, the alarm's name and two large buttons, Snooze
    and Dismiss. More alarms ringing at once are listed below, each with
    its own buttons. It closes when none rings any more.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: ring

    title: i18n("Alarm")
    width: Kirigami.Units.gridUnit * 40
    height: Kirigami.Units.gridUnit * 28
    visible: false
    flags: Qt.Window | Qt.WindowStaysOnTopHint
    color: Style.window

    readonly property var alarm: Alarms.ringing.length > 0 ? Alarms.ringing[0] : null
    readonly property var others: Alarms.ringing.slice(1)

    // closing the window answers nothing: the alarms snooze if they can
    onClosing: close => {
        // every ringing alarm, not only the first
        for (const a of Alarms.ringing.slice()) {
            if (a.snooze > 0) Alarms.snooze(a.alarmId);
            else Alarms.dismiss(a.alarmId);
        }
    }

    // the window takes the focus: typing meant for another window must not answer the alarm
    property bool keysReady: false
    onVisibleChanged: {
        keysReady = false;
        if (visible) keysDelay.restart();
    }
    Timer { id: keysDelay; interval: 1500; onTriggered: ring.keysReady = true }
    Shortcut {
        sequences: ["Space", "S"]
        enabled: ring.keysReady && ring.alarm !== null && ring.alarm.snooze > 0
        onActivated: Alarms.snooze(ring.alarm.alarmId)
    }
    Shortcut {
        sequences: ["Escape", "D"]
        enabled: ring.keysReady && ring.alarm !== null
        onActivated: Alarms.dismiss(ring.alarm.alarmId)
    }

    // a soft wash of the accent colour, slowly breathing
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Style.alpha(Style.accent, Style.dark ? 0.28 : 0.2) }
            GradientStop { position: 1; color: "transparent" }
        }
        SequentialAnimation on opacity {
            running: ring.visible
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.55; duration: 1400; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.55; to: 1; duration: 1400; easing.type: Easing.InOutSine }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, Kirigami.Units.gridUnit * 34)
        spacing: Kirigami.Units.largeSpacing

        // the bell, swinging
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: Kirigami.Units.gridUnit * 5
            implicitHeight: implicitWidth
            radius: width / 2
            color: Style.accentSoft
            Kirigami.Icon {
                id: bell
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.large
                height: width
                source: "alarm-symbolic"
                isMask: true
                color: Style.accent
                SequentialAnimation on rotation {
                    running: ring.visible
                    loops: Animation.Infinite
                    NumberAnimation { from: -14; to: 14; duration: 160 }
                    NumberAnimation { from: 14; to: -14; duration: 160 }
                    NumberAnimation { from: -14; to: 14; duration: 160 }
                    NumberAnimation { from: 14; to: 0; duration: 160 }
                    PauseAnimation { duration: 900 }
                }
            }
        }
        QQC2.Label {
            objectName: "ringTime"
            Layout.alignment: Qt.AlignHCenter
            text: ring.alarm ? Config.timeText(Clock.nowMs) : ""
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 6
            font.weight: Font.Light
            font.features: { "tnum": 1 }
        }
        QQC2.Label {
            objectName: "ringName"
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: ring.alarm ? (ring.alarm.name !== "" ? ring.alarm.name : i18n("Alarm")) : ""
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.8
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        QQC2.Label {
            Layout.alignment: Qt.AlignHCenter
            visible: ring.alarm !== null && ring.alarm.late
            text: ring.alarm ? i18n("Set for %1; the computer was asleep", ring.alarm.timeText) : ""
            color: Style.subText
        }
        Item { implicitHeight: Kirigami.Units.gridUnit }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.gridUnit
            QQC2.Button {
                objectName: "snoozeButton"
                visible: ring.alarm !== null && ring.alarm.snooze > 0
                text: ring.alarm ? i18np("Snooze 1 min", "Snooze %1 min", ring.alarm.snooze) : ""
                icon.name: "chronometer-pause"
                implicitWidth: Kirigami.Units.gridUnit * 11
                implicitHeight: Kirigami.Units.gridUnit * 2.6
                onClicked: Alarms.snooze(ring.alarm.alarmId)
            }
            AccentButton {
                objectName: "dismissButton"
                text: i18n("Dismiss")
                icon.name: "dialog-ok"
                implicitWidth: Kirigami.Units.gridUnit * 11
                implicitHeight: Kirigami.Units.gridUnit * 2.6
                onClicked: Alarms.dismiss(ring.alarm.alarmId)
            }
        }

        // more ringing at the same time
        Repeater {
            model: ring.others
            delegate: Card {
                required property var modelData
                Layout.fillWidth: true
                padding: Kirigami.Units.largeSpacing
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: modelData.timeText
                        font.weight: Font.DemiBold
                    }
                    QQC2.Label {
                        text: modelData.name !== "" ? modelData.name : i18n("Alarm")
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Button {
                        visible: modelData.snooze > 0
                        text: i18n("Snooze")
                        onClicked: Alarms.snooze(modelData.alarmId)
                    }
                    QQC2.Button {
                        text: i18n("Dismiss")
                        onClicked: Alarms.dismiss(modelData.alarmId)
                    }
                }
            }
        }
    }
}
