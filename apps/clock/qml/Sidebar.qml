/*
    Navigation: the clock's pages, the settings at the bottom, and above
    them the next alarm. In a narrow window it is a strip with only the
    symbols, their names as tool tips.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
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
        { id: "alarms", name: i18n("Alarms"), icon: "alarm-symbolic" },
        { id: "timer", name: i18n("Timer"), icon: "player-time" },
        { id: "stopwatch", name: i18n("Stopwatch"), icon: "chronometer" },
        { id: "world", name: i18n("World clock"), icon: "globe" },
        { id: "focus", name: i18n("Focus"), icon: "view-time-schedule" }
    ]

    component Entry: NavItem {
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

    Repeater {
        model: side.pages
        delegate: Entry {
            // something rings or runs there: a dot
            Rectangle {
                readonly property bool busy: modelData.id === "timer" ? Timers.runningCount + Timers.ringingCount > 0
                                           : modelData.id === "alarms" ? Alarms.ringing.length > 0
                                           : modelData.id === "stopwatch" ? Stopwatch.running
                                           : modelData.id === "focus" ? Focus.running : false
                visible: busy && !side.collapsed
                width: Kirigami.Units.smallSpacing * 2
                height: width
                radius: width / 2
                color: Style.accent
            }
        }
    }

    Item { Layout.fillHeight: true }

    // the next alarm, at a glance
    ColumnLayout {
        objectName: "nextAlarm"
        visible: !side.collapsed && Alarms.nextAlarm > 0
        spacing: 0
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        QQC2.Label {
            text: i18n("Next alarm")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        QQC2.Label {
            text: Config.use24, Alarms.nextAlarm > 0 ? Config.format(Alarms.nextAlarm, "ddd") + " " + Config.timeText(Alarms.nextAlarm) : ""
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
    }

    Entry {
        modelData: ({ id: "settings", name: i18n("Settings"), icon: "configure" })
    }
    Item { implicitHeight: Kirigami.Units.smallSpacing }
}
