/*
    Own page "About": device name (can be renamed), hardware and the
    versions, as kinfo reports them; copy all to the clipboard.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

OwnPage {
    id: page
    area: "system"
    title: i18n("About")

    readonly property var hostProps: {
        Sys.revision;
        return {
            pretty: Sys.prop("system", "org.freedesktop.hostname1", "/org/freedesktop/hostname1", "org.freedesktop.hostname1", "PrettyHostname") || "",
            host: Sys.prop("system", "org.freedesktop.hostname1", "/org/freedesktop/hostname1", "org.freedesktop.hostname1", "Hostname") || "",
            vendor: Sys.prop("system", "org.freedesktop.hostname1", "/org/freedesktop/hostname1", "org.freedesktop.hostname1", "HardwareVendor") || "",
            model: Sys.prop("system", "org.freedesktop.hostname1", "/org/freedesktop/hostname1", "org.freedesktop.hostname1", "HardwareModel") || ""
        };
    }
    readonly property string deviceName: hostProps.pretty || hostProps.host
    // "Key: value" lines of kinfo
    readonly property var info: {
        const map = {};
        for (const line of Sys.run("kinfo").split("\n")) {
            const i = line.indexOf(":");
            if (i > 0) map[line.slice(0, i).trim()] = line.slice(i + 1).trim();
        }
        return map;
    }
    readonly property var hardware: [
        [i18n("Processor"), info["Processors"] || ""],
        [i18n("Memory"), info["Memory"] || ""],
        [i18n("Graphics"), info["Graphics Processor"] || ""],
        [i18n("Manufacturer"), (hostProps.vendor + " " + hostProps.model).trim()]
    ].filter(r => r[1] !== "")
    readonly property var software: [
        [i18n("Operating system"), info["Operating System"] || ""],
        [i18n("KDE Plasma"), info["KDE Plasma Version"] || ""],
        [i18n("KDE Frameworks"), info["KDE Frameworks Version"] || ""],
        [i18n("Qt"), info["Qt Version"] || ""],
        [i18n("Kernel"), info["Kernel Version"] || ""],
        [i18n("Graphics platform"), info["Graphics Platform"] || ""]
    ].filter(r => r[1] !== "")

    // ---- Device ---------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: deviceRow.implicitHeight + Kirigami.Units.gridUnit * 1.6
        radius: Style.radius
        color: Style.card
        border.width: 1
        border.color: Style.cardBorder
        RowLayout {
            id: deviceRow
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 0.8
            spacing: Kirigami.Units.gridUnit
            Kirigami.Icon {
                source: "computer"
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
                    text: page.info["Operating System"] || ""
                    color: Style.subText
                }
            }
            QQC2.Button {
                text: i18n("Rename this PC")
                onClicked: renameDialog.open()
            }
        }
    }

    component InfoTable: Rectangle {
        id: table
        property var rows: []
        Layout.fillWidth: true
        implicitHeight: grid.implicitHeight + Kirigami.Units.gridUnit * 1.2
        radius: Style.radius
        color: Style.card
        border.width: 1
        border.color: Style.cardBorder
        GridLayout {
            id: grid
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 0.6
            anchors.leftMargin: Kirigami.Units.gridUnit
            columns: 2
            columnSpacing: Kirigami.Units.gridUnit * 2
            rowSpacing: Kirigami.Units.smallSpacing * 2
            Repeater {
                model: table.rows.length * 2
                delegate: QQC2.Label {
                    required property int index
                    readonly property var row: table.rows[Math.floor(index / 2)]
                    text: index % 2 === 0 ? row[0] : row[1]
                    color: index % 2 === 0 ? Style.subText : Style.text
                    wrapMode: Text.Wrap
                    Layout.preferredWidth: index % 2 === 0 ? Kirigami.Units.gridUnit * 9 : -1
                    Layout.fillWidth: index % 2 === 1
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.gridUnit
        SectionLabel { text: i18n("Device specifications"); first: true; Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Copy")
            icon.name: "edit-copy"
            flat: true
            onClicked: {
                clip.text = page.hardware.concat(page.software).map(r => r[0] + ": " + r[1]).join("\n");
                clip.selectAll();
                clip.copy();
                copied.visible = true;
            }
        }
        QQC2.Label {
            id: copied
            visible: false
            text: i18n("Copied")
            color: Style.subText
        }
    }
    TextEdit { id: clip; visible: false }
    InfoTable { rows: page.hardware }

    SectionLabel { text: i18n("Software") }
    InfoTable { rows: page.software }

    SectionLabel { text: i18n("More") }
    SettingCard {
        visible: Sys.hasProgram("kinfocenter")
        iconName: "help-about"
        title: i18n("Detailed system information")
        subtitle: i18n("Info Center: devices, memory, graphics, network")
        onClicked: Sys.start("kinfocenter")
    }

    QQC2.Dialog {
        id: renameDialog
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: i18n("Rename this PC")
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onOpened: { nameField.text = page.deviceName; nameField.selectAll(); nameField.forceActiveFocus(); }
        ColumnLayout {
            width: Kirigami.Units.gridUnit * 20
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
        }
        onAccepted: {
            const name = nameField.text.trim();
            if (name === "" || name === page.deviceName) return;
            // pretty name as typed, host name reduced to safe characters
            const host = name.toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+|-+$/g, "");
            Sys.callAsync("system", "org.freedesktop.hostname1", "/org/freedesktop/hostname1", "org.freedesktop.hostname1", "SetPrettyHostname", [name, true]);
            if (host !== "")
                Sys.callAsync("system", "org.freedesktop.hostname1", "/org/freedesktop/hostname1", "org.freedesktop.hostname1", "SetStaticHostname", [host, true]);
            refresh.start();
        }
        Timer { id: refresh; interval: 3000; onTriggered: Sys.touch() }
    }
}
