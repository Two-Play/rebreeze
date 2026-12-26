/*
    The alarms: a card for each, its time large, the name, the days it
    repeats on, when it rings next and a switch. A click on a card edits
    it, "Add alarm" makes a new one. Above the list a note when do not
    disturb is on (alarms ring all the same) or when alarms can only ring
    while the window is open.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "alarmsPage"

    readonly property alias dialog: dialog
    readonly property alias list: list

    PageTitle {
        title: i18n("Alarms")
        subtitle: Clock.nowMs, Alarms.nextAlarm > 0 ? i18n("Next alarm in %1", Config.until(Alarms.nextAlarm)) : i18n("No alarm is on")
        AccentButton {
            objectName: "addAlarm"
            text: i18n("Add alarm")
            icon.name: "list-add"
            onClicked: dialog.openNew()
        }
    }

    Notice {
        objectName: "dndNotice"
        visible: System.doNotDisturb
        Layout.fillWidth: true
        type: "info"
        title: i18n("Do not disturb is on")
        text: i18n("Alarms ring all the same. Timers only show a quiet notification.")
    }
    Notice {
        objectName: "backgroundNotice"
        visible: !System.background && !System.backgroundInstalled && Alarms.nextAlarm > 0
        Layout.fillWidth: true
        type: "warning"
        title: i18n("Alarms ring only while the clock is open")
        text: i18n("Install the clock's background part to hear them with the window closed (see Settings).")
    }

    // two columns in a wide window
    GridLayout {
        id: list
        objectName: "alarmList"
        visible: Alarms.count > 0
        columns: page.columnWidth > Kirigami.Units.gridUnit * 34 ? 2 : 1
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2
        Layout.fillWidth: true
        readonly property alias repeater: cards
        Repeater {
            id: cards
            model: Alarms
            delegate: AlarmCard {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                onEditRequested: id => dialog.openEdit(id)
            }
        }
    }

    EmptyState {
        visible: Alarms.count === 0
        iconName: "alarm-symbolic"
        title: i18n("No alarms")
        text: i18n("Add an alarm to wake up or to be reminded at a time of day.")
    }

    Item { implicitHeight: Kirigami.Units.gridUnit }

    AlarmDialog {
        id: dialog
    }
}
