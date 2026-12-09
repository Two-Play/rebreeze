/*
    The running apps and processes with their processor and memory use.
    Click a column to sort (name, CPU, memory, disk, graphics card), right-click (or Del) to end a task.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui
import ReBreeze.Ui.Native

Item {
    id: page

    signal memoryHogs()

    readonly property var model: System.processes
    property string selectedKey: ""
    property string selectedName: ""
    property bool selectedOwn: false
    readonly property bool canEnd: selectedKey !== "" && !selectedKey.startsWith("section:") && selectedOwn
    readonly property real cpuWidth: Kirigami.Units.gridUnit * 5.5
    readonly property real memWidth: Kirigami.Units.gridUnit * 6.5
    readonly property real diskWidth: Kirigami.Units.gridUnit * 6.5
    readonly property real gpuWidth: Kirigami.Units.gridUnit * 5
    // narrow windows: the graphics card and then the disk give way, so the
    // names stay readable
    readonly property real nameMinimum: Kirigami.Units.gridUnit * 12
    readonly property real listWidth: listCard.width
    readonly property bool showDisk: listWidth >= nameMinimum + cpuWidth + memWidth + diskWidth
    readonly property bool showGpu: listWidth >= nameMinimum + cpuWidth + memWidth + diskWidth + gpuWidth
    readonly property var hw: System.hardware
    // what all disks read and write together, and the busiest graphics card
    readonly property real diskTotal: {
        let sum = 0;
        for (const d of hw.disks) sum += (d.read || 0) + (d.write || 0);
        return sum;
    }
    readonly property real gpuTotal: {
        let top = -1;
        for (const g of hw.gpus) top = Math.max(top, g.usage);
        return top;
    }

    function select(r) {
        selectedKey = r.key;
        selectedName = r.name;
        selectedOwn = r.own;
        list.currentIndex = r.index;
    }
    // end politely (SIGTERM); if it is still there after a moment, offer to force it
    function endSelected() {
        if (!canEnd) return;
        const key = selectedKey;
        if (model.end(key, false)) {
            stillThere.key = key;
            stillThere.name = selectedName;
            stillThere.restart();
        } else {
            failed.open();
        }
    }
    function forceSelected() {
        if (!canEnd) return;
        confirmForce.key = selectedKey;
        confirmForce.name = selectedName;
        confirmForce.open();
    }

    Timer {
        id: stillThere
        property string key
        property string name
        interval: 3000
        onTriggered: {
            if (page.model.countOf(key) > 0) {
                confirmForce.key = key;
                confirmForce.name = name;
                confirmForce.notResponding = true;
                confirmForce.open();
            }
        }
    }

    // keep the selection and the scroll position when the list is rebuilt
    Connections {
        target: page.model
        property real keepY: 0
        function onModelAboutToBeReset() { keepY = list.contentY; }
        function onModelReset() {
            list.currentIndex = page.model.indexOf(page.selectedKey);
            list.contentY = Math.min(keepY, Math.max(0, list.contentHeight - list.height));
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
        anchors.bottomMargin: Kirigami.Units.gridUnit
        spacing: 4

        PageTitle {
            title: i18n("Processes")
            subtitle: i18n("%1 · %2", i18np("%1 app", "%1 apps", page.model.appCount),
                           i18np("%1 process", "%1 processes", page.model.processCount))
            QQC2.Button {
                objectName: "endTask"
                text: i18n("End task")
                icon.name: "process-stop"
                enabled: page.canEnd
                onClicked: page.endSelected()
                QQC2.ToolTip.text: i18n("Close the selected app (Del)")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }

        MemoryBanner {
            showButton: !(page.model.sortKey === "memory" && page.model.descending)
            onMemoryHogs: page.memoryHogs()
        }

        // ---- the list on a card -------------------------------------------
        Rectangle {
            id: listCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Style.radius
            color: Style.card
            border.color: Style.cardBorder
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 1
                spacing: 0

                // column heads: total use above the name, like Windows
                RowLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 2.8
                    Layout.maximumHeight: Kirigami.Units.gridUnit * 2.8

                    component Head: QQC2.AbstractButton {
                        id: head
                        property string sortKey
                        property string label
                        property string total
                        property bool alignRight: true
                        readonly property bool active: page.model.sortKey === sortKey
                        objectName: "head-" + sortKey
                        Layout.fillHeight: true
                        hoverEnabled: true
                        onClicked: {
                            if (active) page.model.descending = !page.model.descending;
                            else page.model.sortKey = sortKey;
                        }
                        Accessible.name: i18n("Sort by %1", label)
                        background: Rectangle { color: head.hovered ? Style.navHover : "transparent" }
                        contentItem: ColumnLayout {
                            spacing: 0
                            QQC2.Label {
                                visible: head.total !== ""
                                text: head.total
                                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                                font.weight: Font.DemiBold
                                Layout.alignment: head.alignRight ? Qt.AlignRight : Qt.AlignLeft
                            }
                            RowLayout {
                                spacing: 2
                                Layout.alignment: head.alignRight ? Qt.AlignRight : Qt.AlignLeft
                                Chevron {
                                    visible: head.active
                                    direction: page.model.descending ? "down" : "up"
                                    color: Style.accent
                                    size: Kirigami.Units.iconSizes.small * 0.75
                                }
                                QQC2.Label {
                                    text: head.label
                                    color: head.active ? Style.text : Style.subText
                                    font: Kirigami.Theme.smallFont
                                }
                            }
                        }
                    }

                    Head {
                        sortKey: "name"
                        label: i18n("Name")
                        alignRight: false
                        Layout.fillWidth: true
                        leftPadding: Kirigami.Units.largeSpacing * 2
                    }
                    Head {
                        sortKey: "cpu"
                        label: i18n("CPU")
                        total: i18nc("percent", "%1 %", Math.round(System.cpu))
                        Layout.preferredWidth: page.cpuWidth
                        rightPadding: Kirigami.Units.largeSpacing
                    }
                    Head {
                        sortKey: "memory"
                        label: i18n("Memory")
                        total: i18nc("percent", "%1 %", Math.round(System.memPercent))
                        Layout.preferredWidth: page.memWidth
                        rightPadding: Kirigami.Units.largeSpacing
                    }
                    Head {
                        sortKey: "disk"
                        label: i18n("Disk")
                        total: page.hw.formatRate(page.diskTotal)
                        visible: page.showDisk
                        Layout.preferredWidth: page.diskWidth
                        rightPadding: Kirigami.Units.largeSpacing
                    }
                    Head {
                        sortKey: "gpu"
                        label: i18nc("graphics card, column title", "GPU")
                        total: page.gpuTotal >= 0 ? i18nc("percent", "%1 %", Math.round(page.gpuTotal)) : "–"
                        visible: page.showGpu
                        Layout.preferredWidth: page.gpuWidth
                        rightPadding: Kirigami.Units.gridUnit
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Style.cardBorder
                }

                ListView {
                    id: list
                    objectName: "processList"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: page.model
                    focus: true
                    // the selection follows the key, not the row number
                    keyNavigationEnabled: false
                    highlightFollowsCurrentItem: false
                    boundsBehavior: Flickable.StopAtBounds
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                    function step(by) {
                        const i = Math.max(0, Math.min(count - 1, page.model.indexOf(page.selectedKey) + by));
                        positionViewAtIndex(i, ListView.Contain);
                        const item = itemAtIndex(i);
                        if (item) page.select(item);
                    }
                    Keys.onUpPressed: step(-1)
                    Keys.onDownPressed: step(1)

                    delegate: ProcessRow {
                        cpuWidth: page.cpuWidth
                        memWidth: page.memWidth
                        diskWidth: page.diskWidth
                        gpuWidth: page.gpuWidth
                        showDisk: page.showDisk
                        showGpu: page.showGpu
                        selected: key === page.selectedKey
                        onClicked: {
                            list.forceActiveFocus();
                            if (isSection) page.model.toggleExpanded(key);
                            else page.select(this);
                        }
                        onToggle: page.model.toggleExpanded(key)
                        onMenu: {
                            page.select(this);
                            if (isSection) return;
                            const entries = [
                                { id: "end", text: i18n("End task"), icon: "process-stop", enabled: page.canEnd },
                                { id: "force", text: i18n("End immediately"), icon: "edit-bomb", enabled: page.canEnd }
                            ];
                            if (expandable)
                                entries.push({ separator: true },
                                             { id: "expand", text: expanded ? i18n("Collapse") : i18n("Show single processes") });
                            contextMenu.popupAtCursor(this, entries);
                        }
                    }

                    Keys.onDeletePressed: event => {
                        if (event.modifiers & Qt.ShiftModifier) page.forceSelected();
                        else page.endSelected();
                    }
                    Keys.onReturnPressed: if (page.selectedKey !== "") page.model.toggleExpanded(page.selectedKey)
                    Keys.onSpacePressed: if (page.selectedKey !== "") page.model.toggleExpanded(page.selectedKey)

                    QQC2.Label {
                        anchors.centerIn: parent
                        visible: list.count === 0
                        text: page.model.filter !== "" ? i18n("No process matches “%1”", page.model.filter) : i18n("Reading processes…")
                        color: Style.subText
                    }
                }
            }
        }
    }

    NativeMenu {
        id: contextMenu
        onTriggered: id => {
            if (id === "end") page.endSelected();
            else if (id === "force") page.forceSelected();
            else if (id === "expand") page.model.toggleExpanded(page.selectedKey);
        }
    }

    ConfirmDialog {
        id: confirmForce
        property string key
        property string name
        property bool notResponding: false
        title: notResponding ? i18n("“%1” is still running", name) : i18n("End “%1” immediately?", name)
        text: (notResponding ? i18n("It did not close by itself – maybe it is not responding.") + "\n" : "")
            + i18n("Ending it immediately loses everything it has not saved.")
        acceptText: i18n("End immediately")
        acceptIcon: "process-stop"
        destructive: true
        onAccepted: if (!page.model.end(key, true)) failed.open()
        onClosed: notResponding = false
    }

    ConfirmDialog {
        id: failed
        title: i18n("Could not end the task")
        text: i18n("It belongs to another user or to the system.")
        acceptText: i18n("OK")
        cancelVisible: false
    }
}
