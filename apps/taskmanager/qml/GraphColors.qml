/*
    The colours of the performance graphs per category: the user's own
    (System.graphColors, saved in rebreeze-taskmanagerrc) or the defaults.
    Processor and memory follow the colour scheme's accent, disks its
    "positive" colour; the others have colours of their own that read
    well on light and dark schemes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.TaskManager
import ReBreeze.Ui

QtObject {
    // the categories of the performance page, in their default order
    readonly property var categories: ["cpu", "memory", "disk", "net", "gpu", "npu", "battery", "temp", "fan"]

    readonly property color defaultCpu: Style.accent
    readonly property color defaultMemory: Style.accent
    readonly property color defaultDisk: Style.positive
    readonly property color defaultNet: "#d08bd8"
    readonly property color defaultGpu: "#6fb7e8"
    readonly property color defaultNpu: "#9d8cf0"
    readonly property color defaultBattery: "#d9a43a"
    readonly property color defaultTemp: "#e8734f"
    readonly property color defaultFan: "#3fb8b0"

    readonly property var own: System.graphColors
    readonly property color cpu: own.cpu || defaultCpu
    readonly property color memory: own.memory || defaultMemory
    readonly property color disk: own.disk || defaultDisk
    readonly property color net: own.net || defaultNet
    readonly property color gpu: own.gpu || defaultGpu
    readonly property color npu: own.npu || defaultNpu
    readonly property color battery: own.battery || defaultBattery
    readonly property color temp: own.temp || defaultTemp
    readonly property color fan: own.fan || defaultFan

    function of(kind) {
        return ({ memory: memory, disk: disk, net: net, gpu: gpu, npu: npu, battery: battery, temp: temp, fan: fan })[kind] || cpu;
    }
    function isOwn(kind) { return own[kind] !== undefined; }
    function title(kind) {
        if (kind === "memory") return i18n("Memory");
        if (kind === "disk") return i18n("Disks");
        if (kind === "net") return i18n("Network");
        if (kind === "gpu") return i18n("Graphics cards");
        if (kind === "npu") return i18n("NPUs");
        if (kind === "battery") return i18n("Battery");
        if (kind === "temp") return i18n("Temperatures");
        if (kind === "fan") return i18n("Fans");
        return i18n("Processor");
    }
}
