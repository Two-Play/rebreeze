/*
    The running apps and processes with their processor and memory use.
    Click a column to sort, right-click (or Del) to end a task.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

Item {
    id: page

    signal memoryHogs()

    readonly property var model: System.processes
    property string selectedKey: ""
    property string selectedName: ""
    property bool selectedOwn: false
    readonly property bool canEnd: selectedKey !== "" && !selectedKey.startsWith("section:") && selectedOwn
    readonly property real cpuWidth: Kirigami.Units.gridUnit * 6
    readonly property real memWidth: Kirigami.Units.gridUnit * 8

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
                                Kirigami.Icon {
                                    visible: head.active
                                    source: page.model.descending ? "go-down-symbolic" : "go-up-symbolic"
                                    isMask: true
                                    color: Style.accent
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.75
                                    Layout.preferredHeight: Layout.preferredWidth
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
                            contextMenu.expandable = expandable;
                            contextMenu.expanded = expanded;
                            contextMenu.popup();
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

    QQC2.Menu {
        id: contextMenu
        property bool expandable
        property bool expanded
        QQC2.MenuItem {
            text: i18n("End task")
            icon.name: "process-stop"
            enabled: page.canEnd
            onTriggered: page.endSelected()
        }
        QQC2.MenuItem {
            text: i18n("End immediately")
            icon.name: "edit-bomb"
            enabled: page.canEnd
            onTriggered: page.forceSelected()
        }
        QQC2.MenuSeparator { visible: contextMenu.expandable }
        QQC2.MenuItem {
            visible: contextMenu.expandable
            height: visible ? implicitHeight : 0
            text: contextMenu.expanded ? i18n("Collapse") : i18n("Show single processes")
            onTriggered: page.model.toggleExpanded(page.selectedKey)
        }
    }

    QQC2.Dialog {
        id: confirmForce
        property string key
        property string name
        property bool notResponding: false
        anchors.centerIn: parent
        modal: true
        title: notResponding ? i18n("“%1” is still running", name) : i18n("End “%1” immediately?", name)
        QQC2.Label {
            text: (confirmForce.notResponding ? i18n("It did not close by itself – maybe it is not responding.") + "\n" : "")
                + i18n("Ending it immediately loses everything it has not saved.")
            wrapMode: Text.WordWrap
            width: Kirigami.Units.gridUnit * 22
        }
        footer: QQC2.DialogButtonBox {
            QQC2.Button {
                text: i18n("End immediately")
                icon.name: "process-stop"
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.DestructiveRole
                onClicked: {
                    if (!page.model.end(confirmForce.key, true)) failed.open();
                    confirmForce.close();
                }
            }
            QQC2.Button {
                text: i18n("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
        }
        onClosed: notResponding = false
    }

    QQC2.Dialog {
        id: failed
        anchors.centerIn: parent
        modal: true
        title: i18n("Could not end the task")
        standardButtons: QQC2.Dialog.Ok
        QQC2.Label {
            text: i18n("It belongs to another user or to the system.")
            wrapMode: Text.WordWrap
            width: Kirigami.Units.gridUnit * 20
        }
    }
}
