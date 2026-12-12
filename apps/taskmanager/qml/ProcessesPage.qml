/*
    The running apps and processes with their processor and memory use.
    Click a column to sort (name, CPU, memory, disk, graphics card), right-click (or Del) to end a task.
    The right-click menu also pauses and resumes processes and sends other
    signals; processes of other users go through polkit (pkexec).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Item {
    id: page

    signal memoryHogs()

    readonly property var model: System.processes
    // for the tests
    readonly property var processMenu: contextMenu
    readonly property var confirmSignalDialog: confirmSignal
    readonly property var protectWarningDialog: protectWarning
    readonly property var signalFailedDialog: signalFailed
    readonly property var otherSignalsDialog: otherSignals
    readonly property var signalListView: signalList
    property string selectedKey: ""
    property string selectedName: ""
    property bool selectedOwn: false
    property int selectedCount: 0
    property int selectedStopped: 0
    readonly property bool canEnd: selectedKey !== "" && !selectedKey.startsWith("section:") && selectedOwn
    // signals also reach other users' processes (polkit asks for the password)
    readonly property bool canSignal: selectedKey !== "" && !selectedKey.startsWith("section:")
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

    function refreshSelection() {
        const i = model.indexOf(selectedKey);
        if (i < 0) return;
        const idx = model.index(i, 0);
        selectedCount = model.data(idx, ProcessModel.CountRole);
        selectedStopped = model.data(idx, ProcessModel.StoppedRole);
    }
    function select(r) {
        selectedKey = r.key;
        selectedName = r.name;
        selectedOwn = r.own;
        selectedCount = r.count;
        selectedStopped = r.stopped;
        list.currentIndex = r.index;
    }
    // the same by key (tests, and keeping the state current)
    function selectKey(key) {
        const i = model.indexOf(key);
        if (i < 0) return false;
        const idx = model.index(i, 0);
        select({ key: key, index: i, name: model.data(idx, ProcessModel.NameRole), own: model.data(idx, ProcessModel.OwnRole),
                 count: model.data(idx, ProcessModel.CountRole), stopped: model.data(idx, ProcessModel.StoppedRole) });
        list.positionViewAtIndex(i, ListView.Center);
        return true;
    }

    // ---- signals --------------------------------------------------------------
    // Linux numbers of the common signals
    readonly property int sigHup: 1
    readonly property int sigInt: 2
    readonly property int sigKill: 9
    readonly property int sigTerm: 15
    readonly property int sigCont: 18
    readonly property int sigStop: 19
    // the menu: End task, Pause or Resume (whichever applies), Send signal ▸
    function menuEntries(expandable, expanded) {
        const common = [
            { id: "sig:" + sigStop, text: i18n("Stop (pause)"), shortcut: "SIGSTOP" },
            { id: "sig:" + sigCont, text: i18n("Continue (resume)"), shortcut: "SIGCONT" },
            { id: "sig:" + sigTerm, text: i18n("Terminate"), shortcut: "SIGTERM" },
            { id: "sig:" + sigKill, text: i18n("Kill"), shortcut: "SIGKILL" },
            { id: "sig:" + sigHup, text: i18n("Hangup"), shortcut: "SIGHUP" },
            { id: "sig:" + sigInt, text: i18n("Interrupt"), shortcut: "SIGINT" },
            { separator: true },
            { id: "otherSignal", text: i18n("Other…") }
        ];
        const entries = [
            { id: "end", text: i18n("End task"), icon: "process-stop", enabled: canEnd },
            { id: "force", text: i18n("End immediately"), icon: "edit-bomb", enabled: canEnd },
            { separator: true },
            selectedStopped > 0
                ? { id: "resume", text: i18n("Resume"), icon: "media-playback-start", enabled: canSignal }
                : { id: "pause", text: i18n("Pause"), icon: "media-playback-pause", enabled: canSignal },
            { text: i18n("Send signal"), icon: "system-run", enabled: canSignal, items: common }
        ];
        if (expandable)
            entries.push({ separator: true },
                         { id: "expand", text: expanded ? i18n("Collapse") : i18n("Show single processes") });
        return entries;
    }
    // what the user chose: ask first where needed, then send
    function requestSignal(sig) {
        if (!canSignal) return;
        const key = selectedKey, name = selectedName;
        const c = model.signalCheck(key, sig);
        if (c.self) {
            signalFailed.text = i18n("The task manager does not send signals to itself.");
            signalFailed.open();
            return;
        }
        if (c.stopping && c.protectedName !== "") {
            protectWarning.ask(key, name, sig, c.protectedName);
            return;
        }
        if (c.destructive) {
            confirmSignal.ask(key, name, sig, c.name, c.protectedName);
            return;
        }
        sendSignal(key, sig);
    }
    function sendSignal(key, sig) {
        model.sendSignal(key, sig);
    }
    Connections {
        target: page.model
        function onSignalResult(key, sig, ok, message) {
            if (ok) return;
            signalFailed.text = message;
            signalFailed.open();
        }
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
        function onDataChanged() { page.refreshSelection(); }
        function onModelReset() {
            page.refreshSelection();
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
                            contextMenu.popupAtCursor(this, page.menuEntries(expandable, expanded));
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

    Native.NativeMenu {
        id: contextMenu
        objectName: "processMenu"
        onTriggered: id => {
            if (id === "end") page.endSelected();
            else if (id === "force") page.forceSelected();
            else if (id === "expand") page.model.toggleExpanded(page.selectedKey);
            else if (id === "pause") page.requestSignal(page.sigStop);
            else if (id === "resume") page.requestSignal(page.sigCont);
            else if (id === "otherSignal") otherSignals.open();
            else if (id.startsWith("sig:")) page.requestSignal(parseInt(id.slice(4)));
        }
    }

    // Kill and the other signals that end a program abruptly
    ConfirmDialog {
        id: confirmSignal
        objectName: "confirmSignal"
        property string key
        property string name
        property int sig: 0
        property string signalName
        property string desktopName
        function ask(k, n, s, sn, desktop) {
            key = k; name = n; sig = s; signalName = sn; desktopName = desktop;
            open();
        }
        title: sig === page.sigKill ? i18n("Kill “%1”?", name) : i18n("Send %1 to “%2”?", signalName, name)
        text: (sig === page.sigKill ? i18n("It ends immediately and loses everything it has not saved.")
                                    : i18n("Programs that do not handle %1 end immediately and lose everything they have not saved.", signalName))
            + (desktopName !== "" ? "\n" + i18n("“%1” is part of the desktop: the screen may freeze or go black until you log in again.", desktopName) : "")
        acceptText: sig === page.sigKill ? i18n("Kill") : i18n("Send %1", signalName)
        acceptIcon: "process-stop"
        destructive: true
        onAccepted: page.sendSignal(key, sig)
    }

    // pausing KWin, Plasma's shell, Xwayland or the session bus freezes the desktop
    ConfirmDialog {
        id: protectWarning
        objectName: "protectWarning"
        property string key
        property string name
        property int sig: 0
        property string desktopName
        function ask(k, n, s, desktop) {
            key = k; name = n; sig = s; desktopName = desktop;
            open();
        }
        title: i18n("Pause a part of the desktop?")
        text: i18n("“%1” draws the desktop or connects its programs. While it is paused, the screen and the input may freeze, and you may not be able to reach the task manager to resume it.", desktopName)
            + "\n" + i18n("Only do this if you can resume it another way, for example from a terminal on another console.")
        acceptText: i18n("Pause anyway")
        acceptIcon: "media-playback-pause"
        destructive: true
        onAccepted: page.sendSignal(key, sig)
    }

    ConfirmDialog {
        id: signalFailed
        objectName: "signalFailed"
        title: i18n("Could not send the signal")
        acceptText: i18n("OK")
        cancelVisible: false
    }

    // "Other…": every signal with its number and what it does
    FormDialog {
        id: otherSignals
        objectName: "otherSignals"
        property int chosen: -1
        title: i18n("Send a signal to “%1”", page.selectedName)
        acceptText: i18n("Send")
        acceptIcon: "system-run"
        acceptEnabled: chosen > 0
        contentWidth: Kirigami.Units.gridUnit * 26
        onAboutToShow: {
            chosen = -1;
            signalList.currentIndex = -1;
            signalList.positionViewAtBeginning();
        }
        onAccepted: if (chosen > 0) page.requestSignal(chosen)

        QQC2.Label {
            text: i18n("Programs can react to most signals in their own way. Stop and Kill cannot be caught.")
            color: Style.subText
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 16
            radius: Style.radius
            color: Style.card
            border.color: Style.cardBorder
            clip: true
            ListView {
                id: signalList
                objectName: "signalList"
                anchors.fill: parent
                anchors.margins: 1
                clip: true
                model: otherSignals.visible ? page.model.signalList() : []
                boundsBehavior: Flickable.StopAtBounds
                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                delegate: QQC2.ItemDelegate {
                    id: sigRow
                    required property var modelData
                    required property int index
                    readonly property bool chosen: otherSignals.chosen === modelData.number
                    width: ListView.view.width
                    hoverEnabled: true
                    Accessible.name: modelData.name + ", " + modelData.description
                    onClicked: otherSignals.chosen = modelData.number
                    onDoubleClicked: { otherSignals.chosen = modelData.number; otherSignals.accept(); }
                    background: Rectangle {
                        color: sigRow.chosen ? Style.navSelected : sigRow.hovered ? Style.navHover : "transparent"
                        Rectangle {
                            visible: sigRow.chosen
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            radius: 1.5
                            height: parent.height * 0.5
                            color: Style.accent
                        }
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        QQC2.Label {
                            text: sigRow.modelData.number
                            color: Style.subText
                            horizontalAlignment: Text.AlignRight
                            font.features: { "tnum": 1 }
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 1.3
                        }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            RowLayout {
                                spacing: Kirigami.Units.smallSpacing
                                QQC2.Label {
                                    text: sigRow.modelData.name
                                    font.weight: Font.DemiBold
                                }
                                Kirigami.Icon {
                                    visible: sigRow.modelData.destructive
                                    source: "dialog-warning"
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                    Layout.preferredHeight: Layout.preferredWidth
                                    QQC2.ToolTip.text: i18n("May end the program immediately: asks first")
                                    QQC2.ToolTip.visible: warnHover.containsMouse
                                    MouseArea { id: warnHover; anchors.fill: parent; hoverEnabled: true }
                                }
                            }
                            QQC2.Label {
                                text: sigRow.modelData.description
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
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
