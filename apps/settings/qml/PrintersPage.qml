/*
    Own page "Printers" (replaces kcm_printer_manager and its separate
    print queue and printer settings windows): the printers and printer
    groups CUPS knows with their state, the default printer, the print
    server settings, and in inner levels one printer (pause, accepting
    jobs, sharing, name and place, connection, driver, paper and quality
    defaults, ink/toner, maintenance, its print queue, removing it),
    adding a printer (found ones or an address, driver from the
    recommendations, IPP Everywhere, the list or a PPD file) and all
    print jobs. Reading uses the CUPS tools, changes go through
    cups-pk-helper (asks for a password where needed), see
    DevicesPrinters.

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

    // "" = the page; "printer" (page.current), "add", "queue"
    property string level: ""
    property string current: ""
    trail: level === "printer" ? [currentPrinter ? (currentPrinter.description || currentPrinter.name) : current]
         : level === "add" ? [i18n("Add a printer")]
         : level === "queue" ? [i18n("Print jobs")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property var printers: DevicesPrinters.printers
    readonly property string defaultPrinter: DevicesPrinters.defaultPrinter
    readonly property var currentPrinter: printers.find(p => p.name === current) || null
    // the printer left: back to the list
    onCurrentPrinterChanged: if (level === "printer" && !currentPrinter) level = ""

    Timer { interval: 5000; running: page.visible; repeat: true; onTriggered: DevicesPrinters.refresh() }

    // what the last change through CUPS answered
    property string message: ""
    property string messageType: "info"
    Connections {
        target: DevicesPrinters
        function onDone(action, error) {
            if (error !== "") { page.message = error; page.messageType = "error"; }
            else if (action === "testpage") { page.message = i18n("The test page is on its way."); page.messageType = "positive"; }
            else if (action === "add") { page.message = i18n("The printer was added."); page.messageType = "positive"; }
        }
    }

    function stateText(p) {
        const parts = [];
        parts.push(p.state === "printing" ? i18n("Printing") : p.state === "stopped" ? i18n("Paused") : i18n("Ready"));
        if (!p.accepting) parts.push(i18n("Not accepting jobs"));
        if (p.jobs > 0) parts.push(i18np("1 document waiting", "%1 documents waiting", p.jobs));
        if (p.name === defaultPrinter) parts.push(i18n("Default"));
        if (p.isClass) parts.push(i18np("Group of 1 printer", "Group of %1 printers", p.members.length));
        if (p.location) parts.push(p.location);
        return parts.join(" · ");
    }

    Notice {
        visible: page.message !== ""
        type: page.messageType
        text: page.message
        actionText: i18n("Close")
        onAction: page.message = ""
    }
    Notice {
        visible: !DevicesPrinters.available
        type: "warning"
        text: i18n("The printing service (CUPS) is not running.")
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SettingCard {
            iconName: "list-add"
            title: i18n("Add a printer")
            subtitle: i18n("Network printers usually show up by themselves")
            enabled: DevicesPrinters.available
            onClicked: page.level = "add"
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
                iconName: modelData.isClass ? "printer-group" : "printer"
                title: modelData.description || modelData.name
                subtitle: page.stateText(modelData)
                onClicked: { page.current = modelData.name; page.level = "printer"; }
                QQC2.Button {
                    visible: card.modelData.name !== page.defaultPrinter
                    text: i18n("Make default")
                    onClicked: DevicesPrinters.makeDefault(card.modelData.name)
                }
            }
        }
        SettingCard {
            visible: page.printers.filter(p => !p.isClass).length > 1
            iconName: "printer-group"
            title: i18n("Add a printer group")
            subtitle: i18n("Several printers as one: a document goes to the first free one")
            onClicked: groupDialog.open()
        }
        SettingCard {
            iconName: "view-list-details"
            title: i18n("Print jobs")
            subtitle: i18n("Documents waiting or printed, of all printers")
            onClicked: page.level = "queue"
        }

        SectionLabel { text: i18n("Print server") }
        QtObject {
            id: server
            property int tick: 0
            readonly property var settings: { tick; return DevicesPrinters.serverSettings(); }
            function on(key) { return settings[key] === "1"; }
            function set(key, value) { DevicesPrinters.setServerSetting(key, value); later.start(); }
        }
        Timer { id: later; interval: 3000; onTriggered: server.tick++ }
        Connections {
            target: DevicesPrinters
            function onDone(action, error) { if (action === "server") server.tick++; }
        }
        SwitchCard {
            iconName: "network-workgroup"
            title: i18n("Share printers with other computers")
            subtitle: i18n("Printers marked as shared can be used from the local network")
            isOn: server.on("_share_printers")
            onSwitched: on => server.set("_share_printers", on)
        }
        SwitchCard {
            visible: server.on("_share_printers")
            iconName: "internet-services"
            title: i18n("Also from the internet")
            subtitle: i18n("Not only from the local network")
            isOn: server.on("_remote_any")
            onSwitched: on => server.set("_remote_any", on)
        }
        SwitchCard {
            iconName: "preferences-system-network-server"
            title: i18n("Remote administration")
            subtitle: i18n("Other computers may change the printers here")
            isOn: server.on("_remote_admin")
            onSwitched: on => server.set("_remote_admin", on)
        }
        SwitchCard {
            iconName: "edit-delete"
            title: i18n("Anyone may cancel any job")
            subtitle: i18n("Not only their own documents")
            isOn: server.on("_user_cancel_any")
            onSwitched: on => server.set("_user_cancel_any", on)
        }
        // CUPS' own pages: logs, policies and help that have no place here
        SettingCard {
            iconName: "internet-services"
            title: i18n("Print server web page")
            subtitle: i18n("CUPS' own administration pages and help, in the web browser")
            onClicked: Qt.openUrlExternally("http://localhost:631/admin")
        }
    }

    // ---- Level: one printer -------------------------------------------
    DevicesPrinterDetails {
        visible: page.level === "printer" && !!page.currentPrinter
        printer: page.level === "printer" ? page.currentPrinter : null
        printers: page.printers
        defaultPrinter: page.defaultPrinter
        stateText: page.currentPrinter ? page.stateText(page.currentPrinter) : ""
    }

    // ---- Level: add a printer -------------------------------------------
    DevicesPrinterAdd {
        objectName: "printerAdd"
        visible: page.level === "add"
        active: page.level === "add"
        onAdded: name => { page.current = name; page.level = "printer"; }
    }

    // ---- Level: all print jobs -------------------------------------------
    DevicesPrinterJobs {
        visible: page.level === "queue"
        printer: ""
        active: page.level === "queue"
    }

    FormDialog {
        id: groupDialog
        title: i18n("Add a printer group")
        acceptText: i18n("Add")
        acceptIcon: "list-add"
        acceptEnabled: DevicesPrinters.validName(groupName.text) && chosen.length > 0
        property var chosen: []
        onOpened: { groupName.text = DevicesPrinters.suggestName(i18n("Group")); chosen = []; }
        onAccepted: DevicesPrinters.setClassMembers(groupName.text, chosen)
        QQC2.Label { text: i18n("Name (no spaces)") }
        QQC2.TextField { id: groupName; Layout.fillWidth: true }
        QQC2.Label { text: i18n("Printers in the group") }
        Repeater {
            model: page.printers.filter(p => !p.isClass)
            delegate: QQC2.CheckBox {
                required property var modelData
                text: modelData.description || modelData.name
                checked: groupDialog.chosen.includes(modelData.name)
                onToggled: groupDialog.chosen = checked ? groupDialog.chosen.concat([modelData.name]) : groupDialog.chosen.filter(n => n !== modelData.name)
            }
        }
    }
}
