/*
    The detail levels of the "About" page (what the Info Center shows):
    processor (lscpu), memory (/proc/meminfo), graphics (kinfo, the DRM
    cards and OpenGL), drives (lsblk), network interfaces (ip), USB and
    PCI devices (lsusb, lspci) and firmware (DMI). Only read, nothing is
    changed; the tools are asked when a level is opened.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property string level
    property var dmi: ({})
    property string graphics
    property string platform
    spacing: 4
    Layout.fillWidth: true

    function json(program, args) {
        try { return JSON.parse(AppsSystem.run(program, args, true) || "{}"); } catch (e) { return {}; }
    }
    function bytes(kib) { return AppsSystem.size(kib * 1024); }

    // [{title, icon, rows: [[label, value]]}] for the level
    readonly property var groups: {
        switch (level) {
        case "cpu": {
            const fields = (json("lscpu", ["-J"]).lscpu || []).filter(f => f.field !== "Flags:" && f.data);
            const main = fields.filter(f => !f.field.startsWith("Vulnerability"));
            const vuln = fields.filter(f => f.field.startsWith("Vulnerability"));
            return [{ title: i18n("Processor"), rows: main.map(f => [f.field.replace(/:$/, ""), f.data]) },
                    { title: i18n("Security weaknesses and their fixes"), rows: vuln.map(f => [f.field.replace(/^Vulnerability /, "").replace(/:$/, ""), f.data]) }];
        }
        case "memory": {
            const m = AppsSystem.memInfo();
            return [{ title: i18n("Memory"), usage: m.MemTotal > 0 ? 1 - m.MemAvailable / m.MemTotal : 0, rows: [
                        [i18n("Installed and usable"), bytes(m.MemTotal)],
                        [i18n("Available"), bytes(m.MemAvailable)],
                        [i18n("In use"), bytes(m.MemTotal - m.MemAvailable)],
                        [i18n("Cache"), bytes((m.Cached || 0) + (m.Buffers || 0))],
                        [i18n("Shared"), bytes(m.Shmem || 0)]] },
                    { title: i18n("Swap"), usage: m.SwapTotal > 0 ? 1 - m.SwapFree / m.SwapTotal : 0, rows: m.SwapTotal > 0 ? [
                        [i18n("Size"), bytes(m.SwapTotal)],
                        [i18n("In use"), bytes(m.SwapTotal - m.SwapFree)]] : [[i18n("Size"), i18n("No swap space")]] }];
        }
        case "graphics": {
            const out = [{ title: i18n("Graphics"), rows: [[i18n("Graphics processor"), graphics], [i18n("Graphics platform"), platform]].filter(r => r[1]) }];
            if (Sys.hasProgram("eglinfo")) {
                const rows = [];
                for (const line of AppsSystem.run("eglinfo", ["-B"], true).split("\n")) {
                    const m = line.match(/^\s*(OpenGL (?:core profile |ES profile )?(?:vendor|renderer|version) string):\s*(.+)$/);
                    if (m && !rows.some(r => r[0] === m[1])) rows.push([m[1], m[2]]);
                }
                if (rows.length > 0) out.push({ title: "OpenGL", rows: rows.slice(0, 6) });
            }
            for (const g of AppsSystem.gpus())
                out.push({ title: g.card, rows: [[i18n("Driver"), g.driver], [i18n("PCI address"), g.pci], [i18n("Vendor and device"), g.vendor + ":" + g.device],
                                                 [i18n("Outputs"), g.connectors.join(", ")]].filter(r => r[1]) });
            return out;
        }
        case "storage": {
            const devs = json("lsblk", ["-J", "-b", "-o", "NAME,TYPE,SIZE,MODEL,FSTYPE,MOUNTPOINTS,TRAN,ROTA,LABEL"]).blockdevices || [];
            return devs.filter(d => d.type === "disk").map(d => ({
                title: (d.model || d.name).trim(), icon: d.tran === "usb" ? "drive-removable-media-usb" : "drive-harddisk",
                rows: [[i18n("Device"), "/dev/" + d.name], [i18n("Size"), AppsSystem.size(d.size)],
                       [i18n("Kind"), (d.rota ? i18n("Hard disk") : i18n("Solid state drive")) + (d.tran ? " (" + d.tran.toUpperCase() + ")" : "")]]
                    .concat((d.children || []).map(p => [p.name, [AppsSystem.size(p.size), p.fstype, p.label, (p.mountpoints || []).filter(x => x).join(", ")].filter(x => x).join("  ·  ")]))
            }));
        }
        case "network": {
            let list = [];
            try { list = JSON.parse(AppsSystem.run("ip", ["-j", "addr"], true) || "[]"); } catch (e) {}
            return list.filter(i => i.ifname !== "lo").map(i => ({
                title: i.ifname, icon: i.ifname.startsWith("w") ? "network-wireless" : "network-wired",
                rows: [[i18n("State"), i.operstate === "UP" ? i18n("Connected") : i.operstate === "DOWN" ? i18n("Not connected") : i.operstate],
                       [i18n("Hardware address"), i.address || ""]]
                    .concat((i.addr_info || []).map(a => [a.family === "inet6" ? "IPv6" : "IPv4", a.local + "/" + a.prefixlen]))
                    .filter(r => r[1])
            }));
        }
        case "usb": {
            const rows = AppsSystem.run("lsusb", [], true).split("\n").map(l => l.match(/^Bus (\d+) Device (\d+): ID (\S+) ?(.*)$/)).filter(m => m)
                .map(m => [m[4] || m[3], i18n("Bus %1, device %2, ID %3", Number(m[1]), Number(m[2]), m[3])]);
            return [{ title: i18n("USB devices"), rows: rows }];
        }
        case "pci": {
            const rows = AppsSystem.run("lspci", [], true).split("\n").map(l => l.match(/^(\S+) ([^:]+): (.+)$/)).filter(m => m).map(m => [m[2], m[3]]);
            return [{ title: i18n("PCI devices"), rows: rows }];
        }
        case "firmware": {
            const names = { sys_vendor: i18n("Manufacturer"), product_name: i18n("Product"), product_version: i18n("Version"), product_family: i18n("Family"),
                            board_vendor: i18n("Board maker"), board_name: i18n("Board"), board_version: i18n("Board version"),
                            bios_vendor: i18n("Firmware maker"), bios_version: i18n("Firmware version"), bios_date: i18n("Firmware date") };
            const rows = Object.keys(names).filter(k => dmi[k]).map(k => [names[k], dmi[k]]);
            rows.push([i18n("Start mode"), Sys.exists("/sys/firmware/efi") ? "UEFI" : "BIOS"]);
            return [{ title: i18n("Firmware and board"), rows: rows }];
        }
        }
        return [];
    }

    Repeater {
        model: root.groups
        delegate: ColumnLayout {
            required property var modelData
            required property int index
            visible: modelData.rows.length > 0
            spacing: 4
            Layout.fillWidth: true
            SectionLabel { text: modelData.title; first: index === 0 }
            Card {
                verticalPadding: Kirigami.Units.gridUnit * 0.6
                spacing: Kirigami.Units.smallSpacing * 2
                UsageBar {
                    visible: modelData.usage !== undefined
                    value: modelData.usage || 0
                    Layout.fillWidth: true
                }
                Repeater {
                    model: modelData.rows
                    delegate: InfoRow {
                        required property var modelData
                        label: modelData[0]
                        value: modelData[1]
                        labelWidth: Kirigami.Units.gridUnit * 11
                    }
                }
            }
        }
    }
    QQC2.Label {
        visible: root.groups.length === 0 || root.groups.every(g => g.rows.length === 0)
        text: i18n("Nothing found.")
        color: Style.subText
    }
}
