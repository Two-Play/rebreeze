/*
    Performance like in the Windows 11 task manager: a list of devices on
    the left (processor, memory, every disk, network connection and
    graphics card, each with a small live graph), the chosen one in detail
    on the right. Graphs scroll on smoothly, numbers glide to new values.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager

Item {
    id: page

    signal memoryHogs()

    // "cpu", "memory", "disk:sda", "net:enp3s0", "gpu:card1"
    property string current: "cpu"
    readonly property var hw: System.hardware
    readonly property bool memWarn: System.warnEnabled && System.memPercent >= System.warnThreshold
    readonly property real seconds: System.historyLength * System.interval / 1000
    readonly property color secondColor: Kirigami.Theme.positiveTextColor
    readonly property color netColor: "#d08bd8"
    readonly property color gpuColor: "#6fb7e8"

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

    // a big number that glides to its new value
    component BigValue: QQC2.Label {
        property real value
        property var format: v => page.pct(v)
        property real shown: value
        Behavior on shown { NumberAnimation { duration: System.interval * 0.8; easing.type: Easing.InOutCubic } }
        text: format(shown)
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    // title of the detail view with the big number on the right
    component DetailHead: RowLayout {
        id: head
        property string title
        property string subtitle
        default property alias value: valueHost.data
        Layout.fillWidth: true
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            Kirigami.Heading {
                text: head.title
                level: 2
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: head.subtitle
                visible: text !== ""
                color: Style.subText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        Item {
            id: valueHost
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
    component Card: Rectangle {
        default property alias content: inner.data
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + Kirigami.Units.gridUnit * 2
        radius: Style.radius
        color: Style.card
        border.color: Style.cardBorder
        ColumnLayout {
            id: inner
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.largeSpacing
        }
    }
    component Caption: QQC2.Label {
        color: Style.subText
        font: Kirigami.Theme.smallFont
    }
    component Facts: GridLayout {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        columns: width > Kirigami.Units.gridUnit * 26 ? 3 : 2
        columnSpacing: Kirigami.Units.gridUnit * 2
        rowSpacing: Kirigami.Units.largeSpacing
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
                text: System.paused ? i18n("Continue") : i18n("Pause")
                icon.name: System.paused ? "media-playback-start" : "media-playback-pause"
                onClicked: System.paused = !System.paused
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

                ColumnLayout {
                    width: tabScroll.availableWidth
                    spacing: 2

                    DeviceTab {
                        objectName: "tab-cpu"
                        title: i18n("Processor")
                        subtitle: page.hw.cpuClock > 0 ? i18n("%1  %2 GHz", page.pct(System.cpu), page.hw.cpuClock.toLocaleString(Qt.locale(), "f", 2))
                                                       : page.pct(System.cpu)
                        values: System.cpuHistory
                        selected: page.current === "cpu"
                        onClicked: page.current = "cpu"
                    }
                    DeviceTab {
                        objectName: "tab-memory"
                        title: i18n("Memory")
                        subtitle: i18n("%1 of %2 (%3)", System.formatBytes(System.memUsed), System.formatBytes(System.memTotal), page.pct(System.memPercent))
                        values: System.memHistory
                        lineColor: page.memWarn ? Kirigami.Theme.negativeTextColor : Style.accent
                        selected: page.current === "memory"
                        onClicked: page.current = "memory"
                    }
                    // Repeaters over the count: the items stay, only their values change
                    Repeater {
                        model: page.hw.disks.length
                        delegate: DeviceTab {
                            required property int index
                            readonly property var d: page.hw.disks[index] || ({})
                            objectName: "tab-disk-" + index
                            title: page.diskTitle(index, d)
                            subtitle: i18n("%1  %2", page.diskKind(d), page.pct(d.active || 0))
                            values: d.activeHistory || []
                            lineColor: page.secondColor
                            selected: page.current === "disk:" + d.id
                            onClicked: page.current = "disk:" + d.id
                        }
                    }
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
                            lineColor: page.netColor
                            selected: page.current === "net:" + n.id
                            onClicked: page.current = "net:" + n.id
                        }
                    }
                    Repeater {
                        model: page.hw.gpus.length
                        delegate: DeviceTab {
                            required property int index
                            readonly property var g: page.hw.gpus[index] || ({})
                            objectName: "tab-gpu-" + index
                            title: page.gpuTitle(index)
                            subtitle: (g.usage >= 0 ? page.pct(g.usage) + "  " : "") + (g.name || "")
                            values: g.usageHistory || []
                            lineColor: page.gpuColor
                            selected: page.current === "gpu:" + g.id
                            onClicked: page.current = "gpu:" + g.id
                        }
                    }
                    Item { implicitHeight: Kirigami.Units.gridUnit }
                }
            }

            // ---- the chosen device ----------------------------------------
            QQC2.ScrollView {
                id: detailScroll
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
                    sourceComponent: kind === "memory" ? memoryDetail : kind === "disk" ? diskDetail
                        : kind === "net" ? netDetail : kind === "gpu" ? gpuDetail : cpuDetail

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
                        function onCurrentChanged() { enter.restart(); }
                    }
                }
            }
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 0.5 }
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
                                color: Qt.rgba(Style.accent.r, Style.accent.g, Style.accent.b, 0.35 + 0.4 * core.shown / 100)
                            }
                            QQC2.ToolTip.text: i18n("Core %1: %2 %", index + 1, Math.round(load))
                            QQC2.ToolTip.visible: coreHover.containsMouse
                            MouseArea { id: coreHover; anchors.fill: parent; hoverEnabled: true }
                        }
                    }
                }
                Facts {
                    Fact { label: i18n("Usage"); value: page.pct(System.cpu) }
                    Fact { label: i18n("Speed"); value: page.hw.cpuClock > 0 ? i18n("%1 GHz", page.hw.cpuClock.toLocaleString(Qt.locale(), "f", 2)) : "–" }
                    Fact { label: i18n("Temperature"); value: page.hw.cpuTemperature > 0 ? i18n("%1 °C", Math.round(page.hw.cpuTemperature)) : "–" }
                    Fact { label: i18n("Cores"); value: System.coreCount.toLocaleString(Qt.locale(), "f", 0) }
                    Fact { label: i18n("Processes"); value: System.processes.processCount.toLocaleString(Qt.locale(), "f", 0) }
                    Fact { label: i18n("Up time"); value: System.uptime }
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
                    color: page.memWarn ? Kirigami.Theme.negativeTextColor : Style.text
                }
            }
            Card {
                Caption { text: i18n("Usage over the last %1 seconds", Math.round(page.seconds)) }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 9
                    values: System.memHistory
                    lineColor: page.memWarn ? Kirigami.Theme.negativeTextColor : Style.accent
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
                            color: page.memWarn ? Kirigami.Theme.negativeTextColor : Style.accent
                        }
                        Rectangle {
                            width: parent.width * bar.cache
                            height: parent.height
                            color: Qt.rgba(Style.accent.r, Style.accent.g, Style.accent.b, 0.3)
                        }
                    }
                }
                Facts {
                    Fact { label: i18n("In use"); value: System.formatBytes(System.memUsed); mark: page.memWarn ? Kirigami.Theme.negativeTextColor : Style.accent }
                    Fact { label: i18n("Cached"); value: System.formatBytes(System.memCached); mark: Qt.rgba(Style.accent.r, Style.accent.g, Style.accent.b, 0.45) }
                    Fact { label: i18n("Available"); value: System.formatBytes(System.memAvailable) }
                    Fact { label: i18n("Total"); value: System.formatBytes(System.memTotal) }
                    Fact {
                        label: i18n("Swap")
                        value: System.swapTotal > 0 ? i18n("%1 of %2", System.formatBytes(System.swapUsed), System.formatBytes(System.swapTotal)) : i18n("None")
                    }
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
                    lineColor: page.secondColor
                }
                Caption { text: i18n("Transfer rate") }
                Graph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 5.5
                    values: dd.d.readHistory || []
                    values2: dd.d.writeHistory || []
                    lineColor: page.secondColor
                    autoScale: true
                    minimumTop: 1024 * 1024
                    format: v => page.hw.formatRate(v)
                }
                Facts {
                    Fact { label: i18n("Active time"); value: page.pct(dd.d.active || 0) }
                    Fact { label: i18n("Read"); value: page.hw.formatRate(dd.d.read || 0); mark: page.secondColor }
                    Fact { label: i18n("Write"); value: page.hw.formatRate(dd.d.write || 0); mark: Style.text; dashed: true }
                    Fact { label: i18n("Capacity"); value: System.formatBytes(dd.d.size || 0) }
                    Fact { label: i18n("Type"); value: page.diskKind(dd.d) }
                    Fact { label: i18n("Mounted at"); value: (dd.d.mounts || []).length > 0 ? dd.d.mounts.join(", ") : i18n("Not mounted") }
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
                    lineColor: page.netColor
                    autoScale: true
                    minimumTop: 12500
                    format: v => page.hw.formatBits(v)
                }
                Facts {
                    Fact { label: i18n("Receive"); value: page.hw.formatBits(nd.n.receive || 0); mark: page.netColor }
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
                    lineColor: page.gpuColor
                }
                Caption { visible: gd.g.memTotal > 0; text: i18n("Dedicated graphics memory") }
                Graph {
                    visible: gd.g.memTotal > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                    values: gd.g.memHistory || []
                    lineColor: page.gpuColor
                }
                Facts {
                    Fact { label: i18n("Usage"); value: gd.g.usage >= 0 ? page.pct(gd.g.usage) : "–" }
                    Fact {
                        label: i18n("Graphics memory")
                        value: gd.g.memTotal > 0 ? i18n("%1 of %2", System.formatBytes(gd.g.memUsed), System.formatBytes(gd.g.memTotal)) : "–"
                    }
                    Fact { label: i18n("Temperature"); value: gd.g.temperature > 0 ? i18n("%1 °C", Math.round(gd.g.temperature)) : "–" }
                    Fact { label: i18n("Power draw"); value: gd.g.power > 0 ? i18n("%1 W", Math.round(gd.g.power)) : "–" }
                    Fact { label: i18n("Maker"); value: gd.g.vendor || "–" }
                }
            }
        }
    }
}
