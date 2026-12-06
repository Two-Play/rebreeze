/*
    Navigation: the pages and at the bottom a small live view of processor
    and memory. Collapsed (the menu button in the top bar) it is a narrow
    strip with only the page symbols, their names as tool tips.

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
    property bool collapsed: false
    signal pageClicked(string name)

    // narrow enough for the symbols only (NavItem: margins + icon padding)
    readonly property int collapsedWidth: Kirigami.Units.smallSpacing * 4 + Kirigami.Units.largeSpacing * 2 + Kirigami.Units.iconSizes.small
    spacing: Kirigami.Units.smallSpacing
    clip: true

    readonly property var pages: [
        { id: "processes", name: i18n("Processes"), icon: "view-process-all" },
        { id: "performance", name: i18n("Performance"), icon: "office-chart-area-stacked" },
        { id: "settings", name: i18n("Settings"), icon: "configure" }
    ]

    Repeater {
        model: side.pages
        delegate: NavItem {
            required property var modelData
            objectName: "nav-" + modelData.id
            text: side.collapsed ? "" : modelData.name
            iconName: modelData.icon
            selected: side.current === modelData.id
            onClicked: side.pageClicked(modelData.id)
            Accessible.name: modelData.name
            QQC2.ToolTip.text: modelData.name
            QQC2.ToolTip.visible: side.collapsed && hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    Item { Layout.fillHeight: true }

    // ---- live meters ------------------------------------------------------
    // fixed items (no Repeater over a new list each update): the bars glide
    // from the last value to the next instead of growing from 0 every time
    component Meter: ColumnLayout {
        id: meter
        visible: !side.collapsed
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
