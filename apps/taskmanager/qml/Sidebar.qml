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

    RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.margins: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Rectangle {
            implicitWidth: Kirigami.Units.gridUnit * 2.4
            implicitHeight: implicitWidth
            radius: width / 2
            color: Qt.rgba(Style.accent.r, Style.accent.g, Style.accent.b, 0.22)
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.smallMedium
                height: width
                source: "utilities-system-monitor"
            }
        }
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            QQC2.Label {
                text: i18n("Task Manager")
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: i18np("%1 app open", "%1 apps open", System.processes.appCount)
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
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

    QQC2.TextField {
        id: search
        objectName: "search"
        placeholderText: i18n("Find a process")
        leftPadding: Kirigami.Units.gridUnit * 1.8
        Accessible.name: placeholderText
        Kirigami.Icon {
            anchors.left: parent.left
            anchors.leftMargin: Kirigami.Units.smallSpacing * 2
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.iconSizes.small
            height: width
            source: "search"
            isMask: true
            color: Style.subText
        }
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        onTextChanged: side.searchChanged(text)
        Keys.onEscapePressed: text = ""
    }

    Repeater {
        model: side.pages
        delegate: QQC2.AbstractButton {
            id: nav
            required property var modelData
            readonly property bool selected: side.current === modelData.id

            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing * 2
            Layout.rightMargin: Kirigami.Units.smallSpacing * 2
            implicitHeight: Kirigami.Units.gridUnit * 2.1
            hoverEnabled: true
            activeFocusOnTab: true
            Accessible.name: modelData.name
            onClicked: side.pageClicked(modelData.id)

            background: Rectangle {
                radius: Style.radius
                color: nav.selected ? Style.navSelected : (nav.hovered ? Style.navHover : "transparent")
                border.width: nav.visualFocus ? 2 : 0
                border.color: Style.accent
                Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    radius: 1.5
                    height: nav.selected ? parent.height * 0.45 : 0
                    opacity: nav.selected ? 1 : 0
                    color: Style.accent
                    Behavior on height { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2 } }
                }
            }
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: nav.modelData.icon
                    isMask: true
                    color: nav.selected ? Style.accent : Style.text
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: nav.modelData.name
                    elide: Text.ElideRight
                    color: Style.text
                    Layout.fillWidth: true
                }
            }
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
                color: meter.warn ? Kirigami.Theme.negativeTextColor : Style.subText
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: Style.track
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, meter.shown / 100))
                height: parent.height
                radius: 2
                color: meter.warn ? Kirigami.Theme.negativeTextColor : Style.accent
                Behavior on color { ColorAnimation { duration: Style.animDuration } }
            }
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
