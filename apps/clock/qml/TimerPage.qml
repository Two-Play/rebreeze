/*
    The timers: quick lengths on top (a click starts a timer of that
    length), below a card for each timer, all running at the same time.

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
    objectName: "timerPage"

    signal miniRequested(string id)
    readonly property alias dialog: dialog
    readonly property alias cards: cards
    maximumWidth: Kirigami.Units.gridUnit * 60

    // the quick lengths, in minutes
    readonly property var presets: [1, 3, 5, 10, 15, 30, 60]

    PageTitle {
        title: i18n("Timer")
        subtitle: Timers.runningCount > 0 ? i18np("1 timer running", "%1 timers running", Timers.runningCount) : ""
        AccentButton {
            objectName: "addTimer"
            text: i18n("Add timer")
            icon.name: "list-add"
            onClicked: dialog.openNew()
        }
    }

    Flow {
        objectName: "presets"
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: page.presets
            delegate: QQC2.Button {
                required property int modelData
                objectName: "preset-" + modelData
                text: modelData >= 60 ? i18nc("a timer's length in hours", "%1 h", modelData / 60) : i18nc("a timer's length in minutes", "%1 min", modelData)
                icon.name: "chronometer-start"
                QQC2.ToolTip.text: i18n("Start a timer of %1", text)
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: Timers.add("", modelData * 60000, true)
            }
        }
    }

    GridLayout {
        id: grid
        objectName: "timerGrid"
        visible: Timers.count > 0
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        columns: Math.max(1, Math.floor((page.columnWidth + columnSpacing) / (Kirigami.Units.gridUnit * 15 + columnSpacing)))
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2
        Repeater {
            id: cards
            model: Timers
            delegate: TimerCard {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                onEditRequested: id => dialog.openEdit(id)
                onMiniRequested: id => page.miniRequested(id)
            }
        }
    }

    EmptyState {
        visible: Timers.count === 0
        iconName: "player-time"
        title: i18n("No timers")
        text: i18n("Start one of the lengths above, or add a timer with a name and a length of your own.")
    }

    Item { implicitHeight: Kirigami.Units.gridUnit }

    TimerDialog {
        id: dialog
    }
}
