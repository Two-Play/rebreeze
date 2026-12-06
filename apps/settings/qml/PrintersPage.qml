/*
    Own page "Printers": the printers CUPS knows with their state, the
    default printer of this user (lpoptions, no password needed), the
    print queue and a test page. Adding and configuring printers stays in
    KDE's printer module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "devices"
    title: i18n("Printers")

    property int tick: 0
    Timer { interval: 5000; running: true; repeat: true; onTriggered: page.tick++ }

    // [{id, description, location, state, enabled}] from lpstat (C locale)
    readonly property var printers: {
        page.tick; Sys.revision;
        const out = [];
        let cur = null;
        for (const line of Sys.run("env", ["LC_ALL=C", "lpstat", "-l", "-p"]).split("\n")) {
            let m = line.match(/^printer (\S+) (?:is )?(idle|now printing|disabled)/);
            if (m) {
                cur = { id: m[1], description: "", location: "", state: m[2], enabled: m[2] !== "disabled" };
                out.push(cur);
                continue;
            }
            if (!cur) continue;
            m = line.match(/^\s+Description: (.*)$/);
            if (m) cur.description = m[1];
            m = line.match(/^\s+Location: (.*)$/);
            if (m) cur.location = m[1];
        }
        return out;
    }
    readonly property string defaultPrinter: {
        page.tick; Sys.revision;
        const m = Sys.run("env", ["LC_ALL=C", "lpstat", "-d"]).match(/destination: (\S+)/);
        return m ? m[1] : "";
    }
    readonly property var jobs: {
        page.tick;
        const out = {};
        for (const line of Sys.run("env", ["LC_ALL=C", "lpstat", "-o"]).split("\n")) {
            const m = line.match(/^(\S+)-\d+\s/);
            if (m) out[m[1]] = (out[m[1]] || 0) + 1;
        }
        return out;
    }
    function stateText(p) {
        const n = jobs[p.id] || 0;
        const parts = [];
        parts.push(p.state === "now printing" ? i18n("Printing") : p.enabled ? i18n("Ready") : i18n("Paused"));
        if (n > 0) parts.push(i18np("1 document waiting", "%1 documents waiting", n));
        if (p.id === defaultPrinter) parts.push(i18n("Default"));
        if (p.location) parts.push(p.location);
        return parts.join(" · ");
    }

    SettingCard {
        iconName: "list-add"
        title: i18n("Add a printer or scanner")
        subtitle: i18n("Network printers usually show up by themselves")
        onClicked: page.moduleClicked("kcm_printer_manager")
    }

    SectionLabel { text: i18n("Printers") }
    QQC2.Label {
        visible: page.printers.length === 0
        text: i18n("No printer is set up.")
        color: Style.subText
    }
    Repeater {
        model: page.printers
        delegate: SettingCard {
            id: card
            required property var modelData
            iconName: "printer"
            title: modelData.description || modelData.id
            subtitle: page.stateText(modelData)
            chevron: false
            onClicked: Sys.start("plasma-print-queue", [modelData.id])
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: card.modelData.id !== page.defaultPrinter
                    text: i18n("Make default")
                    onClicked: { Sys.run("lpoptions", ["-d", card.modelData.id]); page.tick++; }
                }
                QQC2.ToolButton {
                    icon.name: "view-list-details"
                    onClicked: Sys.start("plasma-print-queue", [card.modelData.id])
                    QQC2.ToolTip.text: i18n("Open print queue")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
                QQC2.ToolButton {
                    icon.name: "document-print"
                    onClicked: { Sys.run("lp", ["-d", card.modelData.id, "/usr/share/cups/data/testprint"]); page.tick++; }
                    QQC2.ToolTip.text: i18n("Print a test page")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
                QQC2.ToolButton {
                    icon.name: "configure"
                    onClicked: Sys.start("configure-printer", [card.modelData.id])
                    QQC2.ToolTip.text: i18n("Printer settings")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Remove printers, share them, print server and the complete KDE module")
        onClicked: page.moduleClicked("kcm_printer_manager")
    }
}
