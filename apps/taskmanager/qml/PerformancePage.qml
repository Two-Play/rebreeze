/*
    Performance: a list of devices on the left (processor, memory, every
    disk, network connection, graphics card and NPU, the batteries, the
    temperatures and the fans, each with a small live graph), the chosen
    one in detail on the right: graphs, the changing values below them and
    a list of facts that hardly change. Graphs scroll on smoothly, numbers
    glide to new values. A category without a device (no battery, no NPU)
    is not shown.

    The categories on the left can be reordered by dragging them, with
    Alt+Up/Alt+Down or from the context menu (also Menu key / Shift+F10),
    which also changes the colour of their graphs. Order and colours are
    saved by System (rebreeze-taskmanagerrc, [Performance]).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Item {
    id: page

    signal memoryHogs()

    // "cpu", "memory", "disk:sda", "net:enp3s0", "gpu:card1", "npu:accel0",
    // "battery:BAT0", "temp", "fan"
    property string current: "cpu"
    readonly property var hw: System.hardware
    readonly property var sensors: System.sensors
    readonly property bool memWarn: System.warnEnabled && System.memPercent >= System.warnThreshold
    readonly property real seconds: System.historyLength * System.interval / 1000
    readonly property GraphColors colors: GraphColors {}
    // the order of the categories on the left
    readonly property var order: System.performanceOrder

    // ---- reordering ---------------------------------------------------------
    // categories without a device (no graphics card) are not shown
    function hasDevices(kind) {
        if (kind === "disk") return hw.disks.length > 0;
        if (kind === "net") return hw.networks.length > 0;
        if (kind === "gpu") return hw.gpus.length > 0;
        if (kind === "npu") return sensors.npus.length > 0;
        if (kind === "battery") return sensors.batteries.length > 0;
        if (kind === "temp") return sensors.temperatures.length > 0;
        if (kind === "fan") return sensors.fans.length > 0;
        return true;
    }
    // the shown neighbour above (-1) or below (+1), or ""
    function neighbour(kind, direction) {
        const shown = order.filter(k => hasDevices(k));
        const i = shown.indexOf(kind) + direction;
        return i >= 0 && i < shown.length ? shown[i] : "";
    }
    function move(kind, direction) {
        const other = neighbour(kind, direction);
        if (other === "") return;
        const next = order.slice();
        const a = next.indexOf(kind), b = next.indexOf(other);
        next[a] = other;
        next[b] = kind;
        System.performanceOrder = next;
        focusLater(kind);
    }
    // the dragged category goes to place "to" among the others
    function moveTo(kind, to) {
        const next = order.filter(k => k !== kind);
        next.splice(to, 0, kind);
        if (next.join() !== order.join()) System.performanceOrder = next;
    }
    // the blocks are made new after a move: the keyboard focus follows
    function focusLater(kind) {
        Qt.callLater(() => {
            const b = blockOf(kind);
            if (b) b.focusFirst();
        });
    }
    function blockOf(kind) {
        for (let i = 0; i < blocks.count; ++i) {
            const b = blocks.itemAt(i);
            if (b && b.kind === kind) return b;
        }
        return null;
    }
    function openMenu(block, atCursor) {
        menuKind = block.kind;
        const entries = [
            { id: "up", text: i18n("Move up"), icon: "go-up", enabled: neighbour(block.kind, -1) !== "", shortcut: "Alt+Up" },
            { id: "down", text: i18n("Move down"), icon: "go-down", enabled: neighbour(block.kind, 1) !== "", shortcut: "Alt+Down" },
            { separator: true },
            { id: "color", text: i18n("Change graph colour…"), icon: "color-management" },
            { id: "defaultColor", text: i18n("Default colour"), icon: "edit-undo", enabled: colors.isOwn(block.kind) },
            { separator: true },
            { id: "reset", text: i18n("Restore default order and colours"), icon: "edit-reset", enabled: System.performanceCustomized }
        ];
        if (atCursor) categoryMenu.popupAtCursor(block, entries);
        else categoryMenu.popup(block, Kirigami.Units.gridUnit, Kirigami.Units.gridUnit * 2, entries);
    }
    property string menuKind: ""
    // dragging: the category and where it would land (index among the others), -1: nowhere
    property string dragKind: ""
    property int dropIndex: -1

    function pct(v) { return i18nc("percent", "%1 %", Math.round(v)); }
    function find(list, id) {
        for (let i = 0; i < list.length; ++i) if (list[i].id === id) return list[i];
        return null;
    }
    function indexOf(list, id) {
        for (let i = 0; i < list.length; ++i) if (list[i].id === id) return i;
        return -1;
    }
    function diskKind(d) {
        if (d.kind === "nvme") return i18n("SSD (NVMe)");
        if (d.kind === "hdd") return i18n("Hard disk");
        if (d.kind === "usb") return i18n("USB drive");
        return i18n("SSD");
    }
    function diskTitle(i, d) {
        // short names like drive letters: "/", "/home", "windows" (not /home/me/windows)
        const m = (d.mounts || []).filter(p => !p.startsWith("/boot")).map(p => p.split("/").length > 2 ? p.split("/").pop() : p);
        return m.length > 0 ? i18nc("disk number and where it is mounted", "Disk %1 (%2)", i, m.slice(0, 2).join(" ")) : i18n("Disk %1", i);
    }
    function netKind(n) {
        if (n.kind === "wifi") return i18n("Wi-Fi");
        if (n.kind === "vpn") return i18n("VPN");
        return i18n("Ethernet");
    }
    function gpuTitle(i) { return i18n("GPU %1", i); }
    function npuTitle(i) { return i18n("NPU %1", i); }
    function batteryTitle(i) { return sensors.batteries.length > 1 ? i18n("Battery %1", i + 1) : i18n("Battery"); }
    function batteryState(b) {
        if (b.state === "charging") return i18n("Charging");
        if (b.state === "discharging") return i18n("On battery");
        if (b.state === "full") return i18n("Fully charged");
        if (b.state === "not-charging") return i18n("Plugged in, not charging");
        return i18n("Unknown");
    }
    function celsius(v) { return v > -50 ? i18n("%1 °C", Math.round(v)) : "–"; }
    function rpm(v) { return v >= 0 ? i18n("%1 rpm", Math.round(v).toLocaleString(Qt.locale(), "f", 0)) : "–"; }
    function watts(v) { return v >= 0 ? i18n("%1 W", v.toLocaleString(Qt.locale(), "f", v < 10 ? 1 : 0)) : "–"; }
    function count(v) { return v >= 0 ? v.toLocaleString(Qt.locale(), "f", 0) : ""; }
    function bytes(v) { return v > 0 ? System.formatBytes(v) : ""; }
    function ghz(v) { return v > 0 ? i18n("%1 GHz", v.toLocaleString(Qt.locale(), "f", 2)) : ""; }
    // 1 h 25 min, 12 min
    function duration(s) {
        if (!(s > 0)) return "";
        const total = Math.round(s / 60), h = Math.floor(total / 60), m = total % 60;
        return h > 0 ? i18nc("hours and minutes", "%1 h %2 min", h, m) : i18nc("minutes", "%1 min", Math.max(1, m));
    }
    // the title of a group of temperatures
    function tempTitle(t) {
        if (t.kind === "cpu") return i18n("Processor");
        if (t.kind === "gpu") return t.name ? i18n("Graphics card: %1", t.name) : i18n("Graphics card");
        if (t.kind === "disk") return t.name ? i18n("Drive: %1", t.name) : i18n("Drive");
        return i18n("Other sensors");
    }
    // the hottest group of temperatures (for the tab)
    function hottest() {
        let best = null;
        for (const t of sensors.temperatures) if (!best || t.value > best.value) best = t;
        return best;
    }
    function fastestFan() {
        let best = null;
        for (const f of sensors.fans) if (!best || f.rpm > best.rpm) best = f;
        return best;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        PageTitle {
            title: i18n("Performance")
            subtitle: i18n("Up for %1", System.uptime)
            QQC2.Button {
                objectName: "pauseButton"
                text: System.paused ? i18n("Continue") : i18n("Pause")
                icon.name: System.paused ? "media-playback-start" : "media-playback-pause"
                onClicked: System.paused = !System.paused
                QQC2.ToolTip.text: i18n("Stops the graphs and the list of processes until you continue")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }

        MemoryBanner {
            onMemoryHogs: page.memoryHogs()
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.gridUnit

            // ---- device list ("tabs") ---------------------------------------
            QQC2.ScrollView {
                id: tabScroll
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                Layout.fillHeight: true
                contentWidth: availableWidth
                QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
                // a mouse drag moves a category, it does not scroll the list
                // (the wheel, the scroll bar and touch still do)
                Binding {
                    target: tabScroll.contentItem
                    property: "acceptedButtons"
                    value: Qt.NoButton
                }

                Item {
                    id: tabHost
                    width: tabScroll.availableWidth
                    implicitHeight: tabColumn.implicitHeight + Kirigami.Units.gridUnit

                    ColumnLayout {
                        id: tabColumn
                        width: parent.width
                        spacing: 2

                        // one block per category, in the saved order
                        Repeater {
                            id: blocks
                            model: page.order
                            delegate: Item {
                                id: block
                                required property string modelData
                                required property int index
                                readonly property string kind: modelData
                                readonly property bool dragging: dragHandler.active
                                objectName: "category-" + kind
                                Layout.fillWidth: true
                                implicitHeight: content.item ? content.item.implicitHeight : 0
                                visible: page.hasDevices(kind)
                                z: dragging ? 2 : 0
                                Accessible.name: page.colors.title(kind)
                                Accessible.description: i18n("Alt+Up and Alt+Down move it, the menu key opens its menu")

                                function focusFirst() {
                                    for (const c of (content.item ? content.item.children : [])) {
                                        if (c.activeFocusOnTab && c.visible) {
                                            c.forceActiveFocus(Qt.TabFocusReason);
                                            return;
                                        }
                                    }
                                }
                                // the pointer → the new place among the others: above
                                // every block whose middle is below it
                                function dropPlace() {
                                    const centre = y + dragHandler.centroid.position.y;
                                    let place = 0;
                                    for (const k of page.order) {
                                        if (k === kind) continue;
                                        const b = page.blockOf(k);
                                        if (b && b.visible && b.y + b.height / 2 < centre) place = page.order.filter(x => x !== kind).indexOf(k) + 1;
                                    }
                                    return place;
                                }

                                Loader {
                                    id: content
                                    width: parent.width
                                    opacity: block.dragging ? 0.85 : 1
                                    transform: Translate { y: block.dragging ? dragHandler.activeTranslation.y : 0 }
                                    sourceComponent: ({ memory: memoryTabs, disk: diskTabs, net: netTabs, gpu: gpuTabs, npu: npuTabs,
                                                        battery: batteryTabs, temp: tempTabs, fan: fanTabs })[block.kind] || cpuTabs
                                }
                                // a raised card under the dragged block
                                Rectangle {
                                    anchors.fill: content
                                    transform: Translate { y: block.dragging ? dragHandler.activeTranslation.y : 0 }
                                    z: -1
                                    visible: block.dragging
                                    radius: Style.radius
                                    color: Style.raisedSolid
                                    border.color: Style.cardBorder
                                }

                                DragHandler {
                                    id: dragHandler
                                    target: null
                                    xAxis.enabled: false
                                    // the list must not scroll away under the pointer
                                    grabPermissions: PointerHandler.CanTakeOverFromAnything
                                    cursorShape: active ? Qt.ClosedHandCursor : undefined
                                    property bool canceled: false
                                    onActiveChanged: {
                                        if (active) {
                                            canceled = false;
                                            page.dragKind = block.kind;
                                            page.dropIndex = block.dropPlace();
                                        } else {
                                            // a cancelled drag (another item took the pointer,
                                            // Escape) is told right after: decide a moment later
                                            const to = page.dropIndex;
                                            Qt.callLater(() => {
                                                page.dragKind = "";
                                                page.dropIndex = -1;
                                                if (to >= 0 && !canceled) page.moveTo(block.kind, to);
                                            });
                                        }
                                    }
                                    onCanceled: canceled = true
                                    onActiveTranslationChanged: if (active) page.dropIndex = block.dropPlace()
                                }
                                TapHandler {
                                    acceptedButtons: Qt.RightButton
                                    onTapped: page.openMenu(block, true)
                                }
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.AltModifier) && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
                                        page.move(block.kind, event.key === Qt.Key_Up ? -1 : 1);
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                                        page.openMenu(block, false);
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }

                    // where the dragged category would land
                    Rectangle {
                        id: dropLine
                        objectName: "dropLine"
                        readonly property var others: page.order.filter(k => k !== page.dragKind && page.hasDevices(k))
                        readonly property var below: page.dropIndex >= 0 ? page.blockOf(page.order.filter(k => k !== page.dragKind)[page.dropIndex] || "") : null
                        readonly property var last: others.length > 0 ? page.blockOf(others[others.length - 1]) : null
                        visible: page.dragKind !== "" && page.dropIndex >= 0
                        x: Kirigami.Units.smallSpacing
                        width: parent.width - 2 * x
                        height: 2
                        radius: 1
                        color: Style.accent
                        y: below && below.visible ? below.y - height : (last ? last.y + last.height : 0)
                    }
                }
            }

            // ---- the chosen device ----------------------------------------
            QQC2.ScrollView {
                id: detailScroll
                objectName: "detailScroll"
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

                Loader {
                    id: detail
                    objectName: "detail"
                    width: detailScroll.availableWidth
                    readonly property string kind: page.current.split(":")[0]
                    readonly property string itemId: page.current.split(":").slice(1).join(":")
                    sourceComponent: ({ memory: memoryDetail, disk: diskDetail, net: netDetail, gpu: gpuDetail, npu: npuDetail,
                                        battery: batteryDetail, temp: tempDetail, fan: fanDetail })[kind] || cpuDetail

                    // a new tab fades and slides in a little
                    transform: Translate { id: slide }
                    ParallelAnimation {
                        id: enter
                        NumberAnimation { target: detail; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                        NumberAnimation { target: slide; property: "x"; from: Kirigami.Units.gridUnit; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    }
                    // also when only the device changes (disk 0 → disk 1)
                    Connections {
                        target: page
                        function onCurrentChanged() {
                            enter.restart();
                            // another device starts at its top
                            detailScroll.contentItem.contentY = 0;
                        }
                    }
                }
            }
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 0.5 }
    }

    // ---- the tabs of each category ---------------------------------------------
    Component {
        id: cpuTabs
        ColumnLayout {
            spacing: 2
            DeviceTab {
                objectName: "tab-cpu"
                title: i18n("Processor")
                subtitle: page.hw.cpuClock > 0 ? i18n("%1  %2 GHz", page.pct(System.cpu), page.hw.cpuClock.toLocaleString(Qt.locale(), "f", 2))
                                               : page.pct(System.cpu)
                values: System.cpuHistory
                lineColor: page.colors.cpu
                selected: page.current === "cpu"
                onClicked: page.current = "cpu"
            }
        }
    }
    Component {
        id: memoryTabs
        ColumnLayout {
            spacing: 2
            DeviceTab {
                objectName: "tab-memory"
                title: i18n("Memory")
                subtitle: i18n("%1 of %2 (%3)", System.formatBytes(System.memUsed), System.formatBytes(System.memTotal), page.pct(System.memPercent))
                values: System.memHistory
                lineColor: page.memWarn ? Style.negative : page.colors.memory
                selected: page.current === "memory"
                onClicked: page.current = "memory"
            }
        }
    }
    // Repeaters over the count: the items stay, only their values change
    Component {
        id: diskTabs
        ColumnLayout {
            spacing: 2
            Repeater {
                model: page.hw.disks.length
                delegate: DeviceTab {
                    required property int index
                    readonly property var d: page.hw.disks[index] || ({})
                    objectName: "tab-disk-" + index
                    title: page.diskTitle(index, d)
                    subtitle: i18n("%1  %2", page.diskKind(d), page.pct(d.active || 0))
                    values: d.activeHistory || []
                    lineColor: page.colors.disk
                    selected: page.current === "disk:" + d.id
                    onClicked: page.current = "disk:" + d.id
                }
            }
        }
    }
    Component {
        id: netTabs
        ColumnLayout {
            spacing: 2
            Repeater {
                model: page.hw.networks.length
                delegate: DeviceTab {
                    required property int index
                    readonly property var n: page.hw.networks[index] || ({})
                    objectName: "tab-net-" + index
                    title: page.netKind(n)
                    subtitle: i18n("%1  ↓ %2  ↑ %3", n.name || "", page.hw.formatBits(n.receive || 0), page.hw.formatBits(n.send || 0))
                    values: n.receiveHistory || []
                    values2: n.sendHistory || []
                    autoScale: true
                    minimumTop: 12500 // 100 Kbit/s
                    lineColor: page.colors.net
                    selected: page.current === "net:" + n.id
                    onClicked: page.current = "net:" + n.id
                }
            }
        }
    }
    Component {
        id: gpuTabs
        ColumnLayout {
            spacing: 2
            Repeater {
                model: page.hw.gpus.length
                delegate: DeviceTab {
                    required property int index
                    readonly property var g: page.hw.gpus[index] || ({})
                    objectName: "tab-gpu-" + index
                    title: page.gpuTitle(index)
                    subtitle: (g.usage >= 0 ? page.pct(g.usage) + "  " : "") + (g.name || "")
                    values: g.usageHistory || []
                    lineColor: page.colors.gpu
                    selected: page.current === "gpu:" + g.id
                    onClicked: page.current = "gpu:" + g.id
                }
            }
        }
    }

    Component {
        id: npuTabs
        ColumnLayout {
            spacing: 2
            Repeater {
                model: page.sensors.npus.length
                delegate: DeviceTab {
                    required property int index
                    readonly property var n: page.sensors.npus[index] || ({})
                    objectName: "tab-npu-" + index
                    title: page.npuTitle(index)
                    subtitle: (n.usage >= 0 ? page.pct(n.usage) + "  " : "") + (n.name || "")
                    values: n.usageHistory || []
                    lineColor: page.colors.npu
                    selected: page.current === "npu:" + n.id
                    onClicked: page.current = "npu:" + n.id
                }
            }
        }
    }
    Component {
        id: batteryTabs
        ColumnLayout {
            spacing: 2
            Repeater {
                model: page.sensors.batteries.length
                delegate: DeviceTab {
                    required property int index
                    readonly property var b: page.sensors.batteries[index] || ({})
                    objectName: "tab-battery-" + index
                    title: page.batteryTitle(index)
                    subtitle: i18n("%1  %2", page.pct(b.percent || 0), page.batteryState(b))
                    values: b.percentHistory || []
                    lineColor: page.colors.battery
                    selected: page.current === "battery:" + b.id
                    onClicked: page.current = "battery:" + b.id
                }
            }
        }
    }
    Component {
        id: tempTabs
        ColumnLayout {
            spacing: 2
            DeviceTab {
                // the processor's temperature (it comes first), the hottest in the text
                readonly property var first: page.sensors.temperatures[0] || ({})
                readonly property var hot: page.hottest() || ({})
                objectName: "tab-temp"
                title: i18n("Temperatures")
                subtitle: hot.kind === first.kind ? page.celsius(hot.value) + "  " + page.tempTitle(hot)
                                                  : i18n("%1, hottest %2", page.celsius(first.value), page.celsius(hot.value))
                values: first.history || []
                lineColor: page.colors.temp
                selected: page.current === "temp"
                onClicked: page.current = "temp"
            }
        }
    }
    Component {
        id: fanTabs
        ColumnLayout {
            spacing: 2
            DeviceTab {
                readonly property var fast: page.fastestFan() || ({})
                objectName: "tab-fan"
                title: i18n("Fans")
                subtitle: page.sensors.fans.length > 1 ? i18np("%2  %1 fan", "%2  %1 fans", page.sensors.fans.length, page.rpm(fast.rpm))
                                                        : page.rpm(fast.rpm)
                values: fast.history || []
                autoScale: true
                minimumTop: 1000
                lineColor: page.colors.fan
                selected: page.current === "fan"
                onClicked: page.current = "fan"
            }
        }
    }

    Native.NativeMenu {
        id: categoryMenu
        onTriggered: id => {
            const kind = page.menuKind;
            if (id === "up") page.move(kind, -1);
            else if (id === "down") page.move(kind, 1);
            else if (id === "color") {
                colorDialog.kind = kind;
                colorDialog.selectedColor = page.colors.of(kind);
                colorDialog.open();
            } else if (id === "defaultColor") System.setGraphColor(kind, "");
            else if (id === "reset") System.resetPerformanceLayout();
        }
    }
    ColorDialog {
        id: colorDialog
        property string kind
        title: i18n("Colour of the %1 graphs", page.colors.title(kind))
        onAccepted: System.setGraphColor(kind, selectedColor)
    }

    // ---- processor ----------------------------------------------------------
    Component {
        id: cpuDetail
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: i18n("Processor")
                subtitle: System.cpuName
                BigValue { value: System.cpu }
            }
            Card {
                Caption { text: i18n("Usage over the last %1 seconds", Math.round(page.seconds)) }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 9
                    values: System.cpuHistory
                    lineColor: page.colors.cpu
                }
                Caption { text: i18n("Cores") }
                // one bar per core; the count stays, so the bars only move
                GridLayout {
                    Layout.fillWidth: true
                    columns: Math.max(4, Math.min(16, Math.floor(width / (Kirigami.Units.gridUnit * 2.2))))
                    columnSpacing: 4
                    rowSpacing: 4
                    Repeater {
                        model: System.coreCount
                        delegate: Rectangle {
                            id: core
                            required property int index
                            readonly property real load: System.cores[index] || 0
                            property real shown: load
                            Behavior on shown { NumberAnimation { duration: System.interval * 0.8; easing.type: Easing.InOutCubic } }
                            Layout.fillWidth: true
                            implicitHeight: Kirigami.Units.gridUnit * 1.8
                            radius: 3
                            color: Style.track
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: parent.height * Math.max(0, Math.min(1, core.shown / 100))
                                radius: 3
                                color: Style.alpha(page.colors.cpu, 0.35 + 0.4 * core.shown / 100)
                            }
                            QQC2.ToolTip.text: i18n("Core %1: %2 %", index + 1, Math.round(load))
                            QQC2.ToolTip.visible: coreHover.containsMouse
                            MouseArea { id: coreHover; anchors.fill: parent; hoverEnabled: true }
                        }
                    }
                }
                Facts {
                    Fact { label: i18n("Usage"); value: page.pct(System.cpu) }
                    Fact { label: i18n("Speed"); value: page.hw.cpuClock > 0 ? page.ghz(page.hw.cpuClock) : "–" }
                    Fact { label: i18n("Temperature"); value: page.hw.cpuTemperature > 0 ? page.celsius(page.hw.cpuTemperature) : "–" }
                    Fact { label: i18n("Processes"); value: System.processes.processCount.toLocaleString(Qt.locale(), "f", 0) }
                    Fact { label: i18n("Threads"); value: page.count(System.threadCount) || "–" }
                    Fact { label: i18n("Handles"); value: page.count(System.handleCount) || "–" }
                    Fact { label: i18n("Up time"); value: System.uptime }
                }
                Caption { text: i18n("Details"); Layout.topMargin: Kirigami.Units.largeSpacing }
                DetailList {
                    objectName: "cpuDetails"
                    readonly property var c: page.sensors.cpuInfo
                    rows: [
                        [i18n("Base speed"), page.ghz(c.baseSpeed)],
                        [i18n("Maximum speed"), page.ghz(c.maxSpeed)],
                        [i18n("Sockets"), page.count(c.sockets)],
                        [i18n("Cores"), page.count(c.cores)],
                        [i18n("Logical processors"), page.count(c.logical)],
                        [i18n("Virtualisation"), c.virtualMachine ? i18n("Virtual machine")
                                                 : c.virtualization === "vt-x" ? i18n("Supported (Intel VT-x)")
                                                 : c.virtualization === "amd-v" ? i18n("Supported (AMD-V)")
                                                 : c.virtualization === "none" ? i18n("Not supported") : ""],
                        [i18n("L1 cache"), page.bytes(c.l1)],
                        [i18n("L2 cache"), page.bytes(c.l2)],
                        [i18n("L3 cache"), page.bytes(c.l3)]
                    ]
                }
            }
        }
    }

    // ---- memory ---------------------------------------------------------------
    Component {
        id: memoryDetail
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: i18n("Memory")
                subtitle: System.warnEnabled ? i18n("%1 of %2 in use · warning at %3 %", System.formatBytes(System.memUsed), System.formatBytes(System.memTotal), System.warnThreshold)
                                             : i18n("%1 of %2 in use", System.formatBytes(System.memUsed), System.formatBytes(System.memTotal))
                BigValue {
                    value: System.memPercent
                    color: page.memWarn ? Style.negative : Style.text
                }
            }
            Card {
                Caption { text: i18n("Usage over the last %1 seconds", Math.round(page.seconds)) }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 9
                    values: System.memHistory
                    lineColor: page.memWarn ? Style.negative : page.colors.memory
                    limit: System.warnEnabled ? System.warnThreshold : -1
                }
                Caption { text: i18n("Composition") }
                // in use | cache | free, gliding
                Rectangle {
                    id: bar
                    Layout.fillWidth: true
                    implicitHeight: Kirigami.Units.gridUnit * 0.9
                    radius: 3
                    color: Style.track
                    clip: true
                    property real used: System.memUsed / Math.max(1, System.memTotal)
                    property real cache: Math.min(System.memCached, System.memAvailable) / Math.max(1, System.memTotal)
                    Behavior on used { NumberAnimation { duration: System.interval * 0.8; easing.type: Easing.InOutCubic } }
                    Behavior on cache { NumberAnimation { duration: System.interval * 0.8; easing.type: Easing.InOutCubic } }
                    Row {
                        anchors.fill: parent
                        Rectangle {
                            width: parent.width * bar.used
                            height: parent.height
                            color: page.memWarn ? Style.negative : page.colors.memory
                        }
                        Rectangle {
                            width: parent.width * bar.cache
                            height: parent.height
                            color: Style.alpha(page.colors.memory, 0.3)
                        }
                    }
                }
                Facts {
                    Fact { label: i18n("In use"); value: System.formatBytes(System.memUsed); mark: page.memWarn ? Style.negative : page.colors.memory }
                    Fact { label: i18n("Cached"); value: System.formatBytes(System.memCached); mark: Style.alpha(page.colors.memory, 0.45) }
                    Fact { label: i18n("Available"); value: System.formatBytes(System.memAvailable) }
                    Fact { label: i18n("Total"); value: System.formatBytes(System.memTotal) }
                    Fact {
                        label: i18n("Swap")
                        value: System.swapTotal > 0 ? i18n("%1 of %2", System.formatBytes(System.swapUsed), System.formatBytes(System.swapTotal)) : i18n("None")
                    }
                }
                Caption { text: i18n("Details"); Layout.topMargin: Kirigami.Units.largeSpacing }
                // module data comes from udev's copy of the firmware table;
                // what only root may read stays "Not available"
                DetailList {
                    objectName: "memoryDetails"
                    readonly property var m: page.sensors.memoryInfo
                    rows: [
                        [i18n("Installed"), page.bytes(m.installed)],
                        [i18n("Speed"), m.speed > 0 ? i18n("%1 MT/s", m.speed) : ""],
                        [i18n("Slots used"), m.slotsUsed > 0 && m.slotsTotal > 0 ? i18n("%1 of %2", m.slotsUsed, m.slotsTotal) : ""],
                        [i18n("Form factor"), m.formFactor || ""],
                        [i18n("Type"), m.type || ""],
                        [i18n("Hardware reserved"), m.reserved >= 0 ? System.formatBytes(m.reserved) : ""]
                    ]
                }
            }
        }
    }

    // ---- disk -------------------------------------------------------------------
    Component {
        id: diskDetail
        ColumnLayout {
            id: dd
            readonly property int index: page.indexOf(page.hw.disks, detail.itemId)
            readonly property var d: page.hw.disks[index] || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: page.diskTitle(dd.index, dd.d)
                subtitle: [dd.d.model, page.diskKind(dd.d), System.formatBytes(dd.d.size || 0)].filter(x => x).join(" · ")
                BigValue { value: dd.d.active || 0 }
            }
            Card {
                Caption { text: i18n("Active time") }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 7
                    values: dd.d.activeHistory || []
                    lineColor: page.colors.disk
                }
                Caption { text: i18n("Transfer rate") }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 5.5
                    values: dd.d.readHistory || []
                    values2: dd.d.writeHistory || []
                    lineColor: page.colors.disk
                    autoScale: true
                    minimumTop: 1024 * 1024
                    format: v => page.hw.formatRate(v)
                }
                Facts {
                    Fact { label: i18n("Active time"); value: page.pct(dd.d.active || 0) }
                    Fact { label: i18n("Read"); value: page.hw.formatRate(dd.d.read || 0); mark: page.colors.disk }
                    Fact { label: i18n("Write"); value: page.hw.formatRate(dd.d.write || 0); mark: Style.text; dashed: true }
                    Fact { label: i18n("Capacity"); value: System.formatBytes(dd.d.size || 0) }
                    Fact { label: i18n("Used"); value: dd.d.used >= 0 ? System.formatBytes(dd.d.used) : "–" }
                    Fact { label: i18n("Free"); value: dd.d.free >= 0 ? System.formatBytes(dd.d.free) : "–" }
                }
                Caption { text: i18n("Space"); Layout.topMargin: Kirigami.Units.largeSpacing }
                // the whole drive (its mounted parts), then every partition
                UsageBar {
                    objectName: "diskBar"
                    visible: dd.d.used >= 0
                    value: dd.d.mountedSize > 0 ? dd.d.used / dd.d.mountedSize : 0
                    implicitHeight: 6
                }
                Repeater {
                    model: (dd.d.partitions || []).length
                    delegate: ColumnLayout {
                        id: part
                        required property int index
                        readonly property var p: dd.d.partitions[index] || ({})
                        objectName: "partition"
                        spacing: 3
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: [part.p.mount || i18n("Not mounted"), part.p.name, part.p.fs].filter(x => x).join(" · ")
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                text: part.p.used >= 0 ? i18n("%1 free of %2", System.formatBytes(part.p.free), System.formatBytes(part.p.size))
                                                       : System.formatBytes(part.p.size || 0)
                                color: Style.subText
                                font.features: { "tnum": 1 }
                            }
                        }
                        UsageBar {
                            visible: part.p.used >= 0
                            value: part.p.size > 0 ? part.p.used / part.p.size : 0
                        }
                    }
                }
                Caption { text: i18n("Details"); Layout.topMargin: Kirigami.Units.largeSpacing }
                DetailList {
                    objectName: "diskDetails"
                    rows: [
                        [i18n("Model"), dd.d.model || ""],
                        [i18n("Type"), page.diskKind(dd.d)],
                        [i18n("Capacity"), System.formatBytes(dd.d.size || 0)],
                        [i18n("System drive"), dd.d.system ? i18n("Yes") : i18n("No")],
                        [i18n("Mounted at"), (dd.d.mounts || []).length > 0 ? dd.d.mounts.join(", ") : i18n("Not mounted")],
                        [i18n("Device"), dd.d.id ? "/dev/" + dd.d.id : ""]
                    ]
                }
            }
        }
    }

    // ---- network ------------------------------------------------------------------
    Component {
        id: netDetail
        ColumnLayout {
            id: nd
            readonly property var n: page.find(page.hw.networks, detail.itemId) || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: page.netKind(nd.n)
                subtitle: nd.n.name || ""
                BigValue {
                    value: (nd.n.receive || 0) + (nd.n.send || 0)
                    format: v => page.hw.formatBits(v)
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.5
                }
            }
            Card {
                Caption { text: i18n("Throughput over the last %1 seconds", Math.round(page.seconds)) }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 10
                    values: nd.n.receiveHistory || []
                    values2: nd.n.sendHistory || []
                    lineColor: page.colors.net
                    autoScale: true
                    minimumTop: 12500
                    format: v => page.hw.formatBits(v)
                }
                Facts {
                    Fact { label: i18n("Receive"); value: page.hw.formatBits(nd.n.receive || 0); mark: page.colors.net }
                    Fact { label: i18n("Send"); value: page.hw.formatBits(nd.n.send || 0); mark: Style.text; dashed: true }
                    Fact { label: i18n("IPv4 address"); value: nd.n.address || "–" }
                    Fact { label: i18n("Link speed"); value: nd.n.speed > 0 ? i18n("%1 Mbit/s", nd.n.speed) : "–" }
                    Fact { label: i18n("Adapter"); value: nd.n.name || "" }
                    Fact { label: i18n("Connection type"); value: page.netKind(nd.n) }
                }
            }
        }
    }

    // ---- graphics card ------------------------------------------------------------
    Component {
        id: gpuDetail
        ColumnLayout {
            id: gd
            readonly property int index: page.indexOf(page.hw.gpus, detail.itemId)
            readonly property var g: page.hw.gpus[index] || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: page.gpuTitle(gd.index)
                subtitle: gd.g.name || ""
                BigValue { visible: gd.g.usage >= 0; value: Math.max(0, gd.g.usage || 0) }
            }
            Card {
                Caption { text: gd.g.usage >= 0 ? i18n("Usage over the last %1 seconds", Math.round(page.seconds)) : i18n("This graphics card does not report its usage") }
                Graph {
                    visible: gd.g.usage >= 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 8
                    values: gd.g.usageHistory || []
                    lineColor: page.colors.gpu
                }
                Caption { visible: gd.g.memTotal > 0; text: i18n("Dedicated graphics memory") }
                Graph {
                    visible: gd.g.memTotal > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                    values: gd.g.memHistory || []
                    lineColor: page.colors.gpu
                }
                Facts {
                    Fact { label: i18n("Usage"); value: gd.g.usage >= 0 ? page.pct(gd.g.usage) : "–" }
                    Fact {
                        label: i18n("Graphics memory")
                        value: gd.g.memTotal > 0 ? i18n("%1 of %2", System.formatBytes(gd.g.memUsed), System.formatBytes(gd.g.memTotal)) : "–"
                    }
                    Fact { label: i18n("Temperature"); value: gd.g.temperature > 0 ? i18n("%1 °C", Math.round(gd.g.temperature)) : "–" }
                    Fact { label: i18n("Power draw"); value: gd.g.power > 0 ? i18n("%1 W", Math.round(gd.g.power)) : "–" }
                    Fact {
                        label: i18n("Shared graphics memory")
                        value: gd.g.sharedTotal > 0 ? i18n("%1 of %2", System.formatBytes(Math.max(0, gd.g.sharedUsed)), System.formatBytes(gd.g.sharedTotal)) : "–"
                    }
                }
                Caption { text: i18n("Details"); Layout.topMargin: Kirigami.Units.largeSpacing }
                DetailList {
                    objectName: "gpuDetails"
                    rows: [
                        [i18n("Model"), gd.g.name || ""],
                        [i18n("Maker"), gd.g.vendor || ""],
                        [i18n("Driver"), gd.g.driver || ""],
                        [i18n("Driver version"), gd.g.driverVersion ? gd.g.driverVersion
                                                 : gd.g.driver && gd.g.kernel ? i18n("Part of Linux %1", gd.g.kernel) : ""],
                        [i18n("Dedicated memory"), page.bytes(gd.g.memTotal)],
                        [i18n("Shared memory"), page.bytes(gd.g.sharedTotal)]
                    ]
                }
            }
        }
    }

    // ---- NPU ------------------------------------------------------------------------
    Component {
        id: npuDetail
        ColumnLayout {
            id: npd
            readonly property int index: page.indexOf(page.sensors.npus, detail.itemId)
            readonly property var n: page.sensors.npus[index] || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: page.npuTitle(npd.index)
                subtitle: npd.n.name || ""
                BigValue { visible: npd.n.usage >= 0; value: Math.max(0, npd.n.usage || 0) }
            }
            Card {
                Caption {
                    text: npd.n.usage >= 0 ? i18n("Usage over the last %1 seconds", Math.round(page.seconds))
                                           : i18n("The driver of this NPU does not report its usage")
                }
                Graph {
                    visible: npd.n.usage >= 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 9
                    values: npd.n.usageHistory || []
                    lineColor: page.colors.npu
                }
                Facts {
                    Fact { label: i18n("Usage"); value: npd.n.usage >= 0 ? page.pct(npd.n.usage) : "–" }
                    Fact { label: i18n("Speed"); value: npd.n.frequency > 0 ? i18n("%1 MHz", Math.round(npd.n.frequency)) : "–" }
                    Fact { label: i18n("Memory in use"); value: npd.n.memory >= 0 ? System.formatBytes(npd.n.memory) : "–" }
                }
                Caption { text: i18n("Details"); Layout.topMargin: Kirigami.Units.largeSpacing }
                DetailList {
                    objectName: "npuDetails"
                    rows: [
                        [i18n("Model"), npd.n.name || ""],
                        [i18n("Maker"), npd.n.vendor || ""],
                        [i18n("Driver"), npd.n.driver || ""],
                        [i18n("Maximum speed"), npd.n.maxFrequency > 0 ? i18n("%1 MHz", Math.round(npd.n.maxFrequency)) : ""]
                    ]
                }
            }
        }
    }

    // ---- battery --------------------------------------------------------------------
    Component {
        id: batteryDetail
        ColumnLayout {
            id: bd
            readonly property int index: page.indexOf(page.sensors.batteries, detail.itemId)
            readonly property var b: page.sensors.batteries[index] || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: page.batteryTitle(bd.index)
                subtitle: [bd.b.vendor, bd.b.model].filter(x => x).join(" ")
                BigValue { value: bd.b.percent || 0 }
            }
            Card {
                Caption { text: i18n("Charge over the last %1 seconds", Math.round(page.seconds)) }
                Graph {
                    objectName: "batteryCharge"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 7
                    values: bd.b.percentHistory || []
                    lineColor: page.colors.battery
                    limit: 20
                }
                Caption { text: i18n("Power draw") }
                Graph {
                    objectName: "batteryPower"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 5
                    values: bd.b.powerHistory || []
                    lineColor: page.colors.battery
                    autoScale: true
                    minimumTop: 5
                    format: v => page.watts(v)
                }
                Facts {
                    Fact { label: i18n("Charge"); value: page.pct(bd.b.percent || 0); mark: page.colors.battery }
                    Fact { objectName: "batteryState"; label: i18n("State"); value: page.batteryState(bd.b) }
                    Fact {
                        objectName: "batteryTime"
                        label: bd.b.state === "charging" ? i18n("Full in") : i18n("Time left")
                        value: page.duration(bd.b.timeLeft) || "–"
                    }
                    Fact { objectName: "batteryPowerValue"; label: i18n("Power draw"); value: page.watts(bd.b.power) }
                    Fact { label: i18n("Health"); value: bd.b.health >= 0 ? page.pct(bd.b.health) : "–" }
                    Fact { label: i18n("Charge cycles"); value: page.count(bd.b.cycles) || "–" }
                }
                Caption { text: i18n("Details"); Layout.topMargin: Kirigami.Units.largeSpacing }
                DetailList {
                    objectName: "batteryDetails"
                    function wh(v) { return v > 0 ? i18n("%1 Wh", v.toLocaleString(Qt.locale(), "f", 1)) : ""; }
                    rows: [
                        [i18n("Full charge capacity"), wh(bd.b.energyFull)],
                        [i18n("Design capacity"), wh(bd.b.energyDesign)],
                        [i18n("Manufacturer"), bd.b.vendor || ""],
                        [i18n("Model"), bd.b.model || ""],
                        [i18n("Technology"), bd.b.technology || ""],
                        [i18n("Voltage"), bd.b.voltage > 0 ? i18n("%1 V", bd.b.voltage.toLocaleString(Qt.locale(), "f", 1)) : ""]
                    ]
                }
            }
        }
    }

    // ---- temperatures -----------------------------------------------------------------
    Component {
        id: tempDetail
        ColumnLayout {
            id: td
            readonly property var hot: page.hottest() || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: i18n("Temperatures")
                subtitle: i18n("Hottest: %1", page.tempTitle(td.hot))
                BigValue { value: td.hot.value || 0; format: v => page.celsius(v) }
            }
            // one card per processor, graphics card, drive and the rest
            Repeater {
                model: page.sensors.temperatures.length
                delegate: Card {
                    id: tcard
                    required property int index
                    readonly property var t: page.sensors.temperatures[index] || ({})
                    // the graph reaches a little above the warning mark
                    readonly property real graphTop: Math.max(100, (t.critical > 0 ? t.critical : t.high > 0 ? t.high : 0) + 5)
                    objectName: "tempGroup-" + t.kind
                    Layout.fillWidth: true
                    RowLayout {
                        Layout.fillWidth: true
                        Caption { text: page.tempTitle(tcard.t); elide: Text.ElideRight; Layout.fillWidth: true }
                        QQC2.Label {
                            text: page.celsius(tcard.t.value)
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                            color: tcard.t.high > 0 && tcard.t.value >= tcard.t.high ? Style.negative : Style.text
                        }
                    }
                    Graph {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * (tcard.t.kind === "cpu" ? 6 : 4)
                        values: tcard.t.history || []
                        values2: tcard.t.history2 || []
                        maximum: tcard.graphTop
                        limit: tcard.t.high > 0 ? tcard.t.high : tcard.t.critical
                        lineColor: page.colors.temp
                    }
                    Facts {
                        visible: tcard.t.kind === "cpu" && tcard.t.value2 >= 0
                        Fact { label: i18n("Package"); value: page.celsius(tcard.t.value); mark: page.colors.temp }
                        Fact { label: i18n("Hottest core"); value: page.celsius(tcard.t.value2); mark: Style.text; dashed: true }
                    }
                    // every sensor of the group
                    DetailList {
                        visible: (tcard.t.sensors || []).length > 1 || (tcard.t.kind === "other")
                        rows: (tcard.t.sensors || []).map(x => [x.label || page.tempTitle(tcard.t), page.celsius(x.value)])
                    }
                }
            }
        }
    }

    // ---- fans -----------------------------------------------------------------------------
    Component {
        id: fanDetail
        ColumnLayout {
            id: fd
            readonly property var fast: page.fastestFan() || ({})
            spacing: Kirigami.Units.largeSpacing
            DetailHead {
                title: i18n("Fans")
                subtitle: i18np("%1 fan", "%1 fans", page.sensors.fans.length)
                BigValue { value: fd.fast.rpm || 0; format: v => page.rpm(v) }
            }
            Card {
                Repeater {
                    model: page.sensors.fans.length
                    delegate: ColumnLayout {
                        id: fan
                        required property int index
                        readonly property var f: page.sensors.fans[index] || ({})
                        objectName: "fan"
                        spacing: Kirigami.Units.smallSpacing
                        Layout.fillWidth: true
                        Layout.topMargin: index > 0 ? Kirigami.Units.largeSpacing : 0
                        RowLayout {
                            Layout.fillWidth: true
                            Caption { text: [fan.f.name, fan.f.chip].filter(x => x).join(" · "); elide: Text.ElideRight; Layout.fillWidth: true }
                            QQC2.Label {
                                text: fan.f.rpm > 0 ? page.rpm(fan.f.rpm) : i18n("Stopped")
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                        }
                        Graph {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                            values: fan.f.history || []
                            lineColor: page.colors.fan
                            autoScale: true
                            minimumTop: 1000
                            format: v => page.rpm(v)
                        }
                    }
                }
            }
        }
    }
}
