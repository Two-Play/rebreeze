/*
    Own page "About" (replaces KDE's "About this System"): device name
    (can be renamed), the system with its website, hardware and software
    versions as KDE reports them, copying it all (also in English, for bug
    reports) and, instead of the Info Center, a level with details for
    processor, memory, graphics, drives, network, devices and firmware.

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
    area: "system"
    title: i18n("About")

    // "" = the page; else one of the detail levels
    property string level: ""
    readonly property var levels: ({
        cpu: [i18n("Processor"), "cpu"], memory: [i18n("Memory"), "memory"], graphics: [i18n("Graphics"), "video-display"],
        storage: [i18n("Drives"), "drive-harddisk"], network: [i18n("Network"), "network-wired"], usb: [i18n("USB devices"), "drive-removable-media-usb"],
        pci: [i18n("PCI devices"), "preferences-devices-tree"], firmware: [i18n("Firmware and board"), "computer"]
    })
    trail: level !== "" ? [levels[level][0]] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property string hn: "org.freedesktop.hostname1"
    readonly property var hostProps: {
        Sys.revision;
        return {
            pretty: Sys.prop("system", hn, "/org/freedesktop/hostname1", hn, "PrettyHostname") || "",
            host: Sys.prop("system", hn, "/org/freedesktop/hostname1", hn, "Hostname") || "",
            vendor: Sys.prop("system", hn, "/org/freedesktop/hostname1", hn, "HardwareVendor") || "",
            model: Sys.prop("system", hn, "/org/freedesktop/hostname1", hn, "HardwareModel") || "",
            chassis: Sys.prop("system", hn, "/org/freedesktop/hostname1", hn, "Chassis") || ""
        };
    }
    readonly property string deviceName: hostProps.pretty || hostProps.host
    readonly property var os: AppsSystem.osRelease()
    readonly property var dmi: AppsSystem.dmi()
    // kinfo's lines, translated and in English; the keys are English in both
    readonly property var kinfoLocal: AppsSystem.kinfo(false)
    readonly property var kinfoEnglish: AppsSystem.kinfo(true)
    function info(englishKey) {
        const i = kinfoEnglish.findIndex(r => r.key === englishKey);
        return i >= 0 && kinfoLocal[i] ? kinfoLocal[i].value : "";
    }
    readonly property string productName: (dmi.product_name || hostProps.model || "")
    readonly property var hardware: [
        [i18n("Processor"), info("Processors")],
        [i18n("Memory"), info("Memory")],
        [i18n("Graphics"), info("Graphics Processor")],
        [i18n("Manufacturer"), dmi.sys_vendor || hostProps.vendor || ""],
        [i18n("Product"), productName],
        [i18n("System version"), dmi.product_version || ""]
    ].filter(r => r[1] !== "")
    readonly property var software: [
        [i18n("Operating system"), info("Operating System") || os.PRETTY_NAME || ""],
        [i18n("KDE Plasma"), info("KDE Plasma Version")],
        [i18n("KDE Frameworks"), info("KDE Frameworks Version")],
        [i18n("Qt"), info("Qt Version")],
        [i18n("Kernel"), info("Kernel Version")],
        [i18n("Graphics platform"), info("Graphics Platform")]
    ].filter(r => r[1] !== "")

    // text for the clipboard: kinfo plus the device, in English or translated
    function details(english) {
        const rows = (english ? kinfoEnglish : kinfoLocal).map(r => r.key + ": " + r.value);
        const extra = english ? [["Manufacturer", dmi.sys_vendor || hostProps.vendor], ["Product Name", productName], ["System Version", dmi.product_version], ["Serial Number", serial]]
                              : [[i18n("Manufacturer"), dmi.sys_vendor || hostProps.vendor], [i18n("Product"), productName], [i18n("System version"), dmi.product_version], [i18n("Serial number"), serial]];
        return rows.concat(extra.filter(r => r[1]).map(r => r[0] + ": " + r[1])).join("\n");
    }
    function copy(text) {
        clip.text = text;
        clip.selectAll();
        clip.copy();
        copied.visible = true;
        copiedTimer.restart();
    }

    // the serial number: only root may read it, so like KDE's module it is
    // read through the KAuth helper when "Show" is clicked (polkit may ask
    // for a password then)
    property string serial: ""
    property string serialError: ""
    property bool serialBusy: false
    function showSerial() {
        serialBusy = true;
        serialError = "";
        AppsSystem.readSerial();
    }
    Connections {
        target: AppsSystem
        function onSerialRead(facts, error) {
            page.serialBusy = false;
            const s = String(facts["system-serial-number"] || "").trim();
            if (error === "cancelled") page.serialError = "";
            else if (error === "missing") page.serialError = i18n("The helper for reading it is not installed.");
            else if (error === "denied") page.serialError = i18n("Not allowed");
            else if (error !== "") page.serialError = i18n("Could not be read (%1).", error);
            else if (s === "") page.serialError = i18n("Not given by the manufacturer");
            else page.serial = s;
        }
    }

    component InfoTable: Card {
        id: table
        property var rows: []
        property bool serialRow: false
        visible: rows.length > 0
        verticalPadding: Kirigami.Units.gridUnit * 0.6
        spacing: Kirigami.Units.smallSpacing * 2
        Repeater {
            model: table.rows
            delegate: InfoRow {
                required property var modelData
                label: modelData[0]
                value: modelData[1]
                labelWidth: Kirigami.Units.gridUnit * 10
            }
        }
        InfoRow {
            visible: table.serialRow
            objectName: "serialRow"
            label: i18n("Serial number")
            value: page.serial !== "" ? page.serial : page.serialError
            labelWidth: Kirigami.Units.gridUnit * 10
            QQC2.Button {
                visible: page.serial === ""
                enabled: !page.serialBusy
                text: page.serialBusy ? i18n("Reading…") : i18n("Show")
                icon.name: "view-visible"
                flat: true
                onClicked: page.showSerial()
            }
        }
    }

    // ---- The page ----------------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        Notice {
            visible: page.renameError !== ""
            Layout.fillWidth: true
            type: "error"
            text: i18n("The name was not changed: %1", page.renameError)
        }
        Card {
            RowLayout {
                spacing: Kirigami.Units.gridUnit
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: page.os.LOGO || (page.hostProps.chassis === "laptop" ? "computer-laptop" : "computer")
                    fallback: "computer"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                    Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Kirigami.Heading {
                        text: page.deviceName
                        level: 2
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: page.info("Operating System") || page.os.PRETTY_NAME || ""
                        color: Style.subText
                    }
                    QQC2.Label {
                        visible: !!page.os.HOME_URL
                        text: "<a href=\"" + page.os.HOME_URL + "\">" + page.os.HOME_URL + "</a>"
                        textFormat: Text.StyledText
                        onLinkActivated: link => Qt.openUrlExternally(link)
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
                QQC2.Button {
                    text: i18n("Rename this PC")
                    onClicked: renameDialog.open()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit
            SectionLabel { text: i18n("Device specifications"); first: true; Layout.fillWidth: true }
            QQC2.Label {
                id: copied
                visible: false
                text: i18n("Copied")
                color: Style.subText
                Timer { id: copiedTimer; interval: 3000; onTriggered: copied.visible = false }
            }
            QQC2.Button {
                text: i18n("Copy")
                icon.name: "edit-copy"
                flat: true
                onClicked: page.copy(page.details(false))
            }
            QQC2.Button {
                text: i18n("Copy in English")
                icon.name: "edit-copy"
                flat: true
                onClicked: page.copy(page.details(true))
                QQC2.ToolTip.text: i18n("For bug reports and help forums")
                QQC2.ToolTip.visible: hovered
            }
        }
        TextEdit { id: clip; visible: false }
        InfoTable { rows: page.hardware; serialRow: true }

        SectionLabel { text: i18n("Software") }
        InfoTable { rows: page.software }

        SectionLabel { text: i18n("Details") }
        Repeater {
            model: ["cpu", "memory", "graphics", "storage", "network", "usb", "pci", "firmware"]
            delegate: SettingCard {
                required property string modelData
                iconName: page.levels[modelData][1]
                title: page.levels[modelData][0]
                onClicked: page.level = modelData
            }
        }
    }

    // ---- Details -----------------------------------------------------------
    AppsAboutDetails {
        objectName: "aboutDetails"
        visible: page.level !== ""
        level: page.level
        dmi: page.dmi
        graphics: page.info("Graphics Processor")
        platform: page.info("Graphics Platform")
    }

    FormDialog {
        id: renameDialog
        title: i18n("Rename this PC")
        acceptText: i18n("Rename")
        acceptEnabled: nameField.text.trim() !== ""
        onAboutToShow: { nameField.text = page.deviceName; nameField.selectAll(); nameField.forceActiveFocus(); }
        onAccepted: {
            const name = nameField.text.trim();
            if (name === "" || name === page.deviceName) return;
            // pretty name as typed, host name reduced to safe characters
            const host = name.toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+|-+$/g, "");
            Sys.callAsync("system", page.hn, "/org/freedesktop/hostname1", page.hn, "SetPrettyHostname", [name, true]);
            if (host !== "")
                Sys.callAsync("system", page.hn, "/org/freedesktop/hostname1", page.hn, "SetStaticHostname", [host, true]);
            refresh.start();
        }
        QQC2.Label {
            text: i18n("Letters, digits and hyphens work everywhere. A password may be asked for.")
            wrapMode: Text.Wrap
            color: Style.subText
            Layout.fillWidth: true
        }
        QQC2.TextField {
            id: nameField
            Layout.fillWidth: true
            onAccepted: renameDialog.accept()
        }
        Timer { id: refresh; interval: 3000; onTriggered: Sys.touch() }
    }
    // the answer of hostnamed: read again at once, say it when it failed
    property string renameError: ""
    Connections {
        target: Sys
        function onCallFinished(method, ok, message) {
            if (method !== "SetPrettyHostname" && method !== "SetStaticHostname") return;
            page.renameError = ok ? "" : message;
            Sys.touch();
        }
    }
}
