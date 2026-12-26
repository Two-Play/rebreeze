/*
    One alarm: the time large, the name, the repeat days and when it rings
    next ("Rings in 7 h 12 min"), the switch on the right. Faded while
    off; a click edits it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

QQC2.AbstractButton {
    id: card

    required property string alarmId
    required property int hour
    required property int minute
    required property string name
    required property string daysText
    required property bool active
    required property bool snoozed
    required property var next
    signal editRequested(string id)

    objectName: "alarm-" + alarmId
    hoverEnabled: true
    padding: Kirigami.Units.gridUnit
    Accessible.name: Config.timeOfDay(hour, minute) + " " + name
    onClicked: editRequested(alarmId)

    // "Rings in 7 h 12 min", once a minute (the clock's tick)
    readonly property string when: {
        Clock.nowMs; Config.use24;
        if (!active && !snoozed) return i18n("Off");
        if (snoozed) return i18n("Snoozed until %1", Config.timeText(next));
        return i18n("Rings in %1", Config.until(next));
    }

    // ringing now: stop or snooze right here (the ring window does the same)
    readonly property var ringEntry: Alarms.ringing.find(r => r.alarmId === card.alarmId)
    readonly property bool ringing: ringEntry !== undefined

    background: CardBackground {
        control: card
    }

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        opacity: card.active || card.snoozed ? 1 : 0.55
        Behavior on opacity { NumberAnimation { duration: Style.fast } }

        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            QQC2.Label {
                objectName: "time"
                text: Config.use24, Config.timeOfDay(card.hour, card.minute)
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2.3
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            QQC2.Label {
                text: card.name !== "" ? card.name + " · " + card.daysText : card.daysText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    source: card.snoozed ? "chronometer-pause" : "alarm-symbolic"
                    isMask: true
                    color: Style.subText
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    objectName: "when"
                    text: card.when
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
        QQC2.Button {
            objectName: "snoozeNow"
            visible: card.ringing && card.ringEntry.snooze > 0
            flat: true
            text: i18n("Snooze")
            onClicked: Alarms.snooze(card.alarmId)
        }
        QQC2.Button {
            objectName: "stopRinging"
            visible: card.ringing
            text: i18n("Stop")
            onClicked: Alarms.dismiss(card.alarmId)
        }
        QQC2.Button {
            objectName: "cancelSnooze"
            visible: card.snoozed && !card.ringing
            flat: true
            text: i18n("Cancel snooze")
            onClicked: Alarms.dismiss(card.alarmId)
        }
        QQC2.Switch {
            objectName: "switch"
            checked: card.active
            Accessible.name: i18n("Alarm on")
            onToggled: Alarms.setEnabled(card.alarmId, checked)
        }
    }
}
