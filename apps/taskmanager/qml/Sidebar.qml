/*
    Navigation: app title with the "always on top" pin, search, the pages
    and at the bottom a small live view of processor and memory.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

ColumnLayout {
    id: side

    property string current: ""
    property alias searchField: search
    signal pageClicked(string name)
    signal searchChanged(string text)

    spacing: Kirigami.Units.smallSpacing

    readonly property var pages: [
        { id: "processes", name: i18n("Processes"), icon: "view-process-all" },
        { id: "performance", name: i18n("Performance"), icon: "office-chart-area-stacked" },
        { id: "settings", name: i18n("Settings"), icon: "configure" }
    ]

    SidebarHeader {
        title: i18n("Task Manager")
        subtitle: i18np("%1 app open", "%1 apps open", System.processes.appCount)
        iconName: "utilities-system-monitor"
        // always on top: pinned like a note on the screen
        QQC2.ToolButton {
            id: pin
            objectName: "pin"
            icon.name: "window-pin"
            checkable: true
            checked: System.alwaysOnTop
            onToggled: System.alwaysOnTop = checked
            QQC2.ToolTip.text: System.alwaysOnTop ? i18n("Always on top: on (Ctrl+T)") : i18n("Always on top (Ctrl+T)")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            Accessible.name: i18n("Always on top")
        }
    }

    SearchField {
        id: search
        objectName: "search"
        placeholderText: i18n("Find a process")
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        onTextChanged: side.searchChanged(text)
    }

    Repeater {
        model: side.pages
        delegate: NavItem {
            required property var modelData
            text: modelData.name
            iconName: modelData.icon
            selected: side.current === modelData.id
            onClicked: side.pageClicked(modelData.id)
        }
    }

    Item { Layout.fillHeight: true }

    // ---- live meters ------------------------------------------------------
    // fixed items (no Repeater over a new list each update): the bars glide
    // from the last value to the next instead of growing from 0 every time
    component Meter: ColumnLayout {
        id: meter
        property string label
        property real value
        property bool warn: false
        // the shown value follows the reading smoothly
        property real shown: value
        Behavior on shown { NumberAnimation { duration: System.interval * 0.8; easing.type: Easing.InOutCubic } }
        spacing: 3
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        RowLayout {
            QQC2.Label {
                text: meter.label
                color: Style.subText
                font: Kirigami.Theme.smallFont
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: i18nc("percent", "%1 %", Math.round(meter.shown))
                color: meter.warn ? Style.negative : Style.subText
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                font.features: { "tnum": 1 }
            }
        }
        UsageBar {
            value: meter.value / 100
            warn: meter.warn
            duration: System.interval * 0.8
            easing: Easing.InOutCubic
        }
    }
    Meter {
        label: i18n("Processor")
        value: System.cpu
    }
    Meter {
        label: i18n("Memory")
        value: System.memPercent
        warn: System.warnEnabled && System.memPercent >= System.warnThreshold
    }
    Item { implicitHeight: Kirigami.Units.largeSpacing }
}
