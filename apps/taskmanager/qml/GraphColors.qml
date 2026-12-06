/*
    The colours of the performance graphs per category: the user's own
    (System.graphColors, saved in rebreeze-taskmanagerrc) or the defaults.
    Processor and memory follow the colour scheme's accent, disks its
    "positive" colour; network and graphics cards have colours of their
    own that read well on light and dark schemes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.TaskManager
import ReBreeze.Ui

QtObject {
    // the categories of the performance page, in their default order
    readonly property var categories: ["cpu", "memory", "disk", "net", "gpu"]

    readonly property color defaultCpu: Style.accent
    readonly property color defaultMemory: Style.accent
    readonly property color defaultDisk: Style.positive
    readonly property color defaultNet: "#d08bd8"
    readonly property color defaultGpu: "#6fb7e8"

    readonly property var own: System.graphColors
    readonly property color cpu: own.cpu || defaultCpu
    readonly property color memory: own.memory || defaultMemory
    readonly property color disk: own.disk || defaultDisk
    readonly property color net: own.net || defaultNet
    readonly property color gpu: own.gpu || defaultGpu

    function of(kind) {
        return kind === "memory" ? memory : kind === "disk" ? disk : kind === "net" ? net : kind === "gpu" ? gpu : cpu;
    }
    function isOwn(kind) { return own[kind] !== undefined; }
    function title(kind) {
        if (kind === "memory") return i18n("Memory");
        if (kind === "disk") return i18n("Disks");
        if (kind === "net") return i18n("Network");
        if (kind === "gpu") return i18n("Graphics cards");
        return i18n("Processor");
    }
}
