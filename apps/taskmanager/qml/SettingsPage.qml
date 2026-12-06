/*
    Settings of the task manager: always on top, the memory warning, the
    update speed, the shortcut and the colours of the performance graphs.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

QQC2.ScrollView {
    id: page

    contentWidth: availableWidth
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    readonly property GraphColors colors: GraphColors {}

    ColumnLayout {
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        PageTitle { title: i18n("Settings") }

        SectionLabel { text: i18n("Window"); first: true }
        SwitchCard {
            objectName: "alwaysOnTop"
            iconName: "window-pin"
            title: i18n("Always on top")
            subtitle: i18n("The task manager stays in front of all other windows (Ctrl+T)")
            isOn: System.alwaysOnTop
            onSwitched: on => System.alwaysOnTop = on
        }
        SettingCard {
            iconName: "input-keyboard"
            title: i18n("Open with a shortcut")
            subtitle: System.shortcut !== "" ? i18n("Currently: %1 – also brings an open task manager to the front", System.shortcut)
                                             : i18n("No shortcut set")
            chevron: false
            QQC2.Button {
                text: i18n("Use Ctrl+Shift+Esc")
                visible: !System.defaultShortcut
                onClicked: System.registerShortcut()
            }
        }
        SettingCard {
            iconName: "configure-shortcuts"
            title: i18n("All shortcuts")
            subtitle: i18n("Change the shortcut in the settings")
            onClicked: System.openSettings("@shortcuts")
        }

        SectionLabel { text: i18n("Memory warning") }
        SwitchCard {
            objectName: "warnEnabled"
            iconName: "notification-active"
            title: i18n("Warn when the memory is almost full")
            subtitle: System.warnEnabled
                ? (System.watcherRunning ? i18n("A notification appears, also when the task manager is closed")
                                         : i18n("The watcher is not running yet"))
                : i18n("Off")
            isOn: System.warnEnabled
            onSwitched: on => System.warnEnabled = on
        }
        ComboCard {
            iconName: "office-chart-pie"
            title: i18n("Warn from")
            subtitle: i18n("Share of the memory in use")
            enabled: System.warnEnabled
            model: [75, 80, 85, 90, 95].map(v => ({ text: i18nc("percent", "%1 %", v), value: v }))
            value: System.warnThreshold
            onActivated: v => System.warnThreshold = v
        }
        SectionLabel { text: i18n("Apps that do not start") }
        SwitchCard {
            objectName: "launchWatchEnabled"
            iconName: "dialog-error"
            title: i18n("Tell me when an app could not be started")
            subtitle: System.launchWatchEnabled
                ? (System.watcherRunning ? i18n("For example when the program of a start menu entry is missing")
                                         : i18n("The watcher is not running yet"))
                : i18n("Off")
            isOn: System.launchWatchEnabled
            onSwitched: on => System.launchWatchEnabled = on
        }
        SettingCard {
            visible: (System.warnEnabled || System.launchWatchEnabled) && !System.watcherRunning
            iconName: "media-playback-start"
            title: i18n("Start the watcher")
            subtitle: i18n("It normally starts with the session")
            onClicked: System.startWatcher()
        }

        SectionLabel { text: i18n("Updates") }
        ComboCard {
            iconName: "view-refresh"
            title: i18n("Update speed")
            subtitle: i18n("How often processor, memory and the process list are read")
            model: [
                { text: i18n("High (every ½ s)"), value: 500 },
                { text: i18n("Normal (every 1½ s)"), value: 1500 },
                { text: i18n("Low (every 4 s)"), value: 4000 }
            ]
            value: System.interval
            onActivated: v => System.interval = v
        }
        SettingCard {
            iconName: "system-run"
            title: i18n("Apps that start with the session")
            subtitle: i18n("Open the autostart settings")
            onClicked: System.openSettings("@autostart")
        }

        SectionLabel { text: i18n("Performance graphs") }
        Repeater {
            model: page.colors.categories
            delegate: ColorCard {
                required property string modelData
                objectName: "graphColor-" + modelData
                iconName: "color-management"
                title: page.colors.title(modelData)
                subtitle: page.colors.isOwn(modelData) ? i18n("Own colour") : i18n("Default colour")
                color: page.colors.of(modelData)
                onPicked: c => System.setGraphColor(modelData, c)
            }
        }
        SettingCard {
            objectName: "resetPerformance"
            iconName: "edit-reset"
            title: i18n("Restore default order and colours")
            subtitle: i18n("Drag the categories on the performance page to reorder them")
            chevron: false
            QQC2.Button {
                text: i18n("Restore")
                enabled: System.performanceCustomized
                onClicked: System.resetPerformanceLayout()
            }
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
