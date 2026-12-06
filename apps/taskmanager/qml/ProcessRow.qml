/*
    One line of the process list: a section ("Apps (5)"), a group (an app
    with all its processes) or a single process inside an opened group.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

QQC2.ItemDelegate {
    id: row

    required property int index
    required property string kind
    required property string key
    required property string name
    required property string iconName
    required property double cpu
    required property double memory
    required property int count
    required property bool expanded
    required property int depth
    required property bool own
    required property string detail
    required property int pid
    required property string section

    property bool selected: false
    property real cpuWidth
    property real memWidth
    signal toggle()
    signal menu()

    readonly property bool isSection: kind === "section"
    readonly property bool expandable: isSection || (kind === "group" && count > 1)
    // warm tint like in the Windows task manager: stronger the more it uses
    readonly property color heat: "#e8a33d"

    width: ListView.view ? ListView.view.width : implicitWidth
    implicitHeight: isSection ? Kirigami.Units.gridUnit * 2.3 : Kirigami.Units.gridUnit * 1.9
    padding: 0
    hoverEnabled: true
    Accessible.name: name

    function sectionTitle() {
        if (section === "apps") return i18n("Apps");
        if (section === "background") return i18n("Background processes");
        return i18n("Processes of other users");
    }
    function heatAlpha(fraction) {
        return fraction <= 0.001 ? 0 : 0.07 + Math.min(1, fraction) * 0.38;
    }

    background: Rectangle {
        color: row.selected ? Style.navSelected : (row.hovered && !row.isSection ? Style.navHover : "transparent")
        Rectangle {
            visible: row.selected
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            radius: 1.5
            height: parent.height * 0.5
            color: Style.accent
        }
    }

    contentItem: RowLayout {
        spacing: 0

        // ---- name ----
        RowLayout {
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: Kirigami.Units.largeSpacing + (row.depth > 0 ? Kirigami.Units.gridUnit * 2.2 : 0)

            QQC2.ToolButton {
                visible: row.expandable
                icon.name: row.expanded ? "go-down-symbolic" : "go-next-symbolic"
                icon.width: Kirigami.Units.iconSizes.small
                icon.height: Kirigami.Units.iconSizes.small
                flat: true
                padding: 2
                onClicked: row.toggle()
                Accessible.name: row.expanded ? i18n("Collapse") : i18n("Expand")
            }
            // keeps names in line whether or not there is an arrow
            Item {
                visible: !row.expandable && row.depth === 0
                implicitWidth: Kirigami.Units.iconSizes.small + 4
            }
            Kirigami.Icon {
                visible: !row.isSection
                source: row.iconName !== "" ? row.iconName : "window"
                fallback: "window"
                Layout.preferredWidth: row.depth > 0 ? Kirigami.Units.iconSizes.small : Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Layout.preferredWidth
            }
            QQC2.Label {
                text: row.isSection ? i18nc("section title and number of entries", "%1 (%2)", row.sectionTitle(), row.count)
                    : row.kind === "group" && row.count > 1 ? i18nc("app name and number of processes", "%1 (%2)", row.name, row.count)
                    : row.name
                font.weight: row.isSection ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                Layout.fillWidth: true
                QQC2.ToolTip.text: row.detail
                QQC2.ToolTip.visible: !row.isSection && row.detail !== "" && hoverArea.containsMouse
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay * 3
                MouseArea {
                    id: hoverArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
            }
            QQC2.Label {
                visible: row.kind === "process"
                text: i18nc("process id", "PID %1", row.pid)
                color: Style.subText
                font: Kirigami.Theme.smallFont
                Layout.rightMargin: Kirigami.Units.largeSpacing
            }
        }

        // ---- CPU ----
        Rectangle {
            Layout.preferredWidth: row.cpuWidth
            Layout.fillHeight: true
            color: row.isSection ? "transparent" : Qt.rgba(row.heat.r, row.heat.g, row.heat.b, row.heatAlpha(row.cpu / 40))
            QQC2.Label {
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.isSection
                text: i18nc("percent with one decimal", "%1 %", row.cpu.toLocaleString(Qt.locale(), "f", 1))
                font.features: { "tnum": 1 }
            }
        }
        // ---- memory ----
        Rectangle {
            Layout.preferredWidth: row.memWidth
            Layout.fillHeight: true
            color: row.isSection ? "transparent" : Qt.rgba(row.heat.r, row.heat.g, row.heat.b, row.heatAlpha(row.memory / Math.max(1, System.memTotal) * 8))
            QQC2.Label {
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.gridUnit
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.isSection
                text: System.formatBytes(row.memory)
                font.features: { "tnum": 1 }
            }
        }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: row.menu()
    }
    onDoubleClicked: if (expandable) toggle()
}
