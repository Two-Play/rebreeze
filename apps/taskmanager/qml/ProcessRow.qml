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
    // bytes per second and percent; -1: not measurable
    required property double disk
    required property double gpu
    // how many of its processes are stopped (paused, state T)
    required property int stopped
    // nice value (-100: the processes of a group differ) and priority name
    required property int nice
    required property string priority

    property bool selected: false
    property real cpuWidth
    property real memWidth
    property real diskWidth
    property real gpuWidth
    property bool showDisk: true
    property bool showGpu: true
    property real niceWidth
    property real priorityWidth
    property bool showNice: false
    property bool showPriority: false
    signal toggle()
    signal menu()
    signal showDetails()

    readonly property bool isSection: kind === "section"
    // the tooltip with the command line (tests)
    readonly property var detailToolTip: detailTip
    readonly property bool expandable: isSection || (kind === "group" && count > 1)
    readonly property bool paused: !isSection && stopped > 0
    // "Paused", or how many of a group's processes are
    readonly property string pausedText: !paused ? "" : stopped >= count ? i18n("Paused")
                                                                       : i18np("%1 paused", "%1 paused", stopped)
    // a narrow name column: the paused mark as a symbol only (its text in
    // the tooltip), so the name keeps its room
    readonly property real nameRoom: width - cpuWidth - memWidth - (showDisk ? diskWidth : 0) - (showGpu ? gpuWidth : 0)
                                     - (showNice ? niceWidth : 0) - (showPriority ? priorityWidth : 0)
    readonly property bool compactBadge: nameRoom < Kirigami.Units.gridUnit * (depth > 0 ? 19 : 15)
    // warm tint: stronger the more it uses
    readonly property color heat: "#e8a33d"

    width: ListView.view ? ListView.view.width : implicitWidth
    implicitHeight: isSection ? Kirigami.Units.gridUnit * 2.3 : Kirigami.Units.gridUnit * 1.9
    padding: 0
    hoverEnabled: true
    Accessible.name: paused ? i18nc("process name, paused state", "%1, %2", name, pausedText) : name

    function sectionTitle() {
        if (section === "apps") return i18n("Apps");
        if (section === "background") return i18n("Background processes");
        return i18n("Processes of other users");
    }
    // "–" when a value cannot be measured (never a made-up 0)
    function diskText(v) { return v < 0 ? "–" : System.hardware.formatRate(v); }
    function gpuText(v) { return v < 0 ? "–" : i18nc("percent with one decimal", "%1 %", v.toLocaleString(Qt.locale(), "f", 1)); }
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
            // single processes under the name of their app
            Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                + (row.depth > 0 ? Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.smallSpacing * 2 : 0)

            Kirigami.Icon {
                visible: !row.isSection
                source: row.iconName !== "" ? row.iconName : "window"
                fallback: "window"
                Layout.preferredWidth: row.depth > 0 ? Kirigami.Units.iconSizes.small : Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Layout.preferredWidth
            }
            QQC2.Label {
                id: nameLabel
                objectName: "nameLabel"
                text: row.isSection ? i18nc("section title and number of entries", "%1 (%2)", row.sectionTitle(), row.count) : row.name
                textFormat: Text.PlainText
                font.weight: row.isSection ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                // as wide as the name (shorter only when the line is full),
                // so the number of processes follows right after it
                Layout.fillWidth: true
                Layout.preferredWidth: Math.ceil(nameWidth.advanceWidth) + 1
                Layout.maximumWidth: Layout.preferredWidth
                TextMetrics {
                    id: nameWidth
                    font: nameLabel.font
                    text: nameLabel.text
                }
                // the command line as plain text: a program may put anything in it
                QQC2.ToolTip {
                    id: detailTip
                    objectName: "detailTip"
                    text: row.detail
                    visible: !row.isSection && row.detail !== "" && hoverArea.containsMouse
                    delay: Kirigami.Units.toolTipDelay * 3
                    contentItem: QQC2.Label {
                        text: detailTip.text
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        width: Math.min(implicitWidth, Kirigami.Units.gridUnit * 40)
                        color: Kirigami.Theme.textColor
                    }
                }
                MouseArea {
                    id: hoverArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
            }
            // a section folds like the accordions of the settings app
            Chevron {
                visible: row.isSection
                open: row.expanded
                size: Kirigami.Units.iconSizes.small * 0.75
            }
            // an app with several processes: their number, a click shows them
            QQC2.AbstractButton {
                id: countButton
                objectName: "processCount"
                visible: row.kind === "group" && row.count > 1
                hoverEnabled: true
                padding: 0
                leftPadding: Kirigami.Units.smallSpacing * 2
                rightPadding: Kirigami.Units.smallSpacing * 1.5
                implicitHeight: Kirigami.Units.gridUnit * 1.2
                onClicked: row.toggle()
                Accessible.name: row.expanded ? i18n("Hide the single processes") : i18np("Show %1 process", "Show %1 processes", row.count)
                QQC2.ToolTip.text: Accessible.name
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                background: Rectangle {
                    radius: height / 2
                    color: row.expanded ? Style.accentSoft : countButton.hovered ? Style.cardBorder : Style.navHover
                    border.color: Style.cardBorder
                }
                contentItem: RowLayout {
                    spacing: 2
                    QQC2.Label {
                        text: row.count
                        color: row.expanded ? Style.text : Style.subText
                        font: Kirigami.Theme.smallFont
                    }
                    Chevron {
                        open: row.expanded
                        color: row.expanded ? Style.accent : Style.subText
                        size: Kirigami.Units.iconSizes.small * 0.75
                    }
                }
            }
            // stopped by a signal: it does nothing until it is resumed
            Rectangle {
                id: pausedBadge
                objectName: "pausedBadge"
                visible: row.paused
                radius: height / 2
                color: Style.accentSoft
                border.color: Style.cardBorder
                implicitHeight: Kirigami.Units.gridUnit * 1.2
                implicitWidth: pausedRow.implicitWidth + Kirigami.Units.smallSpacing * (row.compactBadge ? 3 : 4)
                Accessible.name: row.pausedText
                RowLayout {
                    id: pausedRow
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: "media-playback-pause"
                        color: Style.accent
                        isMask: true
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.75
                        Layout.preferredHeight: Layout.preferredWidth
                    }
                    QQC2.Label {
                        objectName: "pausedText"
                        visible: !row.compactBadge
                        text: row.pausedText
                        color: Style.text
                        font: Kirigami.Theme.smallFont
                    }
                }
                QQC2.ToolTip.text: (row.compactBadge ? row.pausedText + " – " : "") + (row.kind === "process" || row.count === 1
                    ? i18n("Stopped by a signal: it does nothing until it is resumed")
                    : i18np("%1 of its processes is stopped by a signal", "%1 of its processes are stopped by a signal", row.stopped))
                QQC2.ToolTip.visible: pausedHover.containsMouse
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                MouseArea {
                    id: pausedHover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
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
                anchors.rightMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.isSection
                text: System.formatBytes(row.memory)
                font.features: { "tnum": 1 }
            }
        }
        // ---- disk ----
        Rectangle {
            objectName: "diskCell"
            visible: row.showDisk
            Layout.preferredWidth: row.diskWidth
            Layout.fillHeight: true
            // 50 MB/s and more: the full tint
            color: row.isSection ? "transparent" : Qt.rgba(row.heat.r, row.heat.g, row.heat.b, row.heatAlpha(row.disk / (50 * 1024 * 1024)))
            QQC2.Label {
                objectName: "diskText"
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.isSection
                text: row.diskText(row.disk)
                color: row.disk < 0 ? Style.subText : Style.text
                font.features: { "tnum": 1 }
            }
            MouseArea {
                id: diskHover
                anchors.fill: parent
                hoverEnabled: row.disk < 0 && !row.isSection
                acceptedButtons: Qt.NoButton
            }
            QQC2.ToolTip.text: i18n("Not measurable: the process belongs to another user or does not allow reading its disk use")
            QQC2.ToolTip.visible: diskHover.containsMouse
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        // ---- graphics card ----
        Rectangle {
            objectName: "gpuCell"
            visible: row.showGpu
            Layout.preferredWidth: row.gpuWidth
            Layout.fillHeight: true
            color: row.isSection ? "transparent" : Qt.rgba(row.heat.r, row.heat.g, row.heat.b, row.heatAlpha(row.gpu / 50))
            QQC2.Label {
                objectName: "gpuText"
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.gridUnit
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.isSection
                text: row.gpuText(row.gpu)
                color: row.gpu < 0 ? Style.subText : Style.text
                font.features: { "tnum": 1 }
            }
            MouseArea {
                id: gpuHover
                anchors.fill: parent
                hoverEnabled: row.gpu < 0 && !row.isSection
                acceptedButtons: Qt.NoButton
            }
            QQC2.ToolTip.text: System.processGpuAvailable
                ? i18n("Not measurable: the process belongs to another user or does not allow reading its graphics card use")
                : i18n("The graphics driver does not report the use of single processes")
            QQC2.ToolTip.visible: gpuHover.containsMouse
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        // ---- nice value and priority (optional) ----
        QQC2.Label {
            objectName: "niceText"
            visible: row.showNice
            Layout.preferredWidth: row.niceWidth
            rightPadding: Kirigami.Units.largeSpacing
            horizontalAlignment: Text.AlignRight
            text: row.isSection ? "" : row.nice === -100 ? "–" : row.nice.toLocaleString(Qt.locale(), "f", 0)
            color: row.nice === -100 ? Style.subText : Style.text
            font.features: { "tnum": 1 }
        }
        QQC2.Label {
            objectName: "priorityText"
            visible: row.showPriority
            Layout.preferredWidth: row.priorityWidth
            rightPadding: Kirigami.Units.gridUnit
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: row.isSection ? "" : row.priority
            color: row.nice === -100 ? Style.subText : Style.text
        }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: row.menu()
    }
    // a single process: its details; a group with several: open it
    onDoubleClicked: {
        if (kind === "process" || (kind === "group" && count === 1)) showDetails();
        else if (expandable) toggle();
    }
}
