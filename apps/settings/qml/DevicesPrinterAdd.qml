/*
    Adding a printer (inner level of the Printers page, instead of KDE's
    add printer window): 1. the device, found on USB and the network or
    typed as an address (IPP, IPPS, HTTP, AppSocket/JetDirect, LPD,
    Windows/SMB or any CUPS address), or one of the printers another
    computer shares (looked up on its CUPS server); 2. the driver, a login
    if the printer wants one; 3. its name, description and place. CUPS adds it
    through cups-pk-helper, which asks for a password if needed.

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
    property bool active: false
    signal added(string name)
    spacing: 4
    Layout.fillWidth: true

    // 0: device, 1: driver and names
    property int step: 0
    property var device: null       // {uri, info, makeModel, id, location}
    property var recommended: []
    property string waitingFor: ""  // the queue name being added

    // searching asks for a password (CUPS lists devices only to admins),
    // so it starts on request
    onActiveChanged: if (active) { step = 0; device = null; manualUri.text = ""; remote = []; remoteError = ""; }

    // printers shared by the computer typed as address
    property var remote: []
    property string remoteError: ""
    property bool remoteSearching: false

    function choose(d) {
        // a login in the address goes to its own fields
        const plain = login.load(d.uri);
        device = Object.assign({}, d, { uri: plain });
        recommended = [];
        if (d.id || d.makeModel) DevicesPrinters.recommend(d.id || "", d.makeModel || "", d.uri);
        const label = d.info || d.makeModel || "";
        queueName.text = DevicesPrinters.suggestName(label || i18n("Printer"));
        description.text = label;
        place.text = d.location || "";
        step = 1;
    }
    Connections {
        target: DevicesPrinters
        function onBestDrivers(uri, list) { if (root.device && uri === root.device.uri) root.recommended = list; }
        function onRemotePrinters(address, list, error) {
            root.remoteSearching = false;
            root.remote = list;
            root.remoteError = error;
        }
        function onDone(action, error) {
            if (action === "add" && root.waitingFor !== "") {
                const name = root.waitingFor;
                root.waitingFor = "";
                if (error === "") root.added(name);
            }
        }
    }
    // a typed address as URI: "192.168.1.5" → IPP, full URIs stay
    function uriOf(text, kind) {
        const t = text.trim();
        if (t === "" || /^[a-z]+:\/\//.test(t)) return t;
        switch (kind) {
        case "socket": return "socket://" + t + (t.includes(":") ? "" : ":9100");
        case "lpd": return "lpd://" + t + (t.includes("/") ? "" : "/" + (lpdQueue.text.trim() || "queue"));
        case "smb": return "smb://" + t.replace(/^\\\\/, "").replace(/\\/g, "/");
        case "http": return "http://" + t + (t.includes("/") ? "" : ":631/ipp/print");
        case "ipps": return "ipps://" + t + (t.includes("/") ? "" : "/ipp/print");
        case "other": return t;
        default: return "ipp://" + t + (t.includes("/") ? "" : "/ipp/print");
        }
    }

    // ---- Step 1: the device -----------------------------------------------
    ColumnLayout {
        visible: root.step === 0
        spacing: 4
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            SectionLabel { text: i18n("Found printers"); first: true; Layout.fillWidth: true }
            QQC2.BusyIndicator {
                visible: DevicesPrinters.searching
                running: visible
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }
            QQC2.Button {
                text: DevicesPrinters.found.length > 0 ? i18n("Search again") : i18n("Search")
                icon.name: "view-refresh"
                enabled: !DevicesPrinters.searching
                onClicked: DevicesPrinters.search()
            }
        }
        QQC2.Label {
            visible: DevicesPrinters.found.length === 0
            text: DevicesPrinters.searching ? i18n("Searching on USB and the network…")
                : i18n("Search for printers on USB and the network (asks for an administrator password), or type the address below.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            color: Style.subText
        }
        Repeater {
            model: DevicesPrinters.found
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.cls === "network" ? "network-wired" : "printer"
                title: modelData.info || modelData.makeModel || modelData.uri
                subtitle: [modelData.makeModel !== modelData.info ? modelData.makeModel : "", modelData.uri].filter(s => s).join(" · ")
                onClicked: root.choose(modelData)
            }
        }

        SectionLabel { text: i18n("By address") }
        ComboCard {
            id: kind
            iconName: "network-connect"
            title: i18n("Connection")
            comboWidth: Kirigami.Units.gridUnit * 14
            property string current: "ipp"
            model: [
                { text: i18n("Internet Printing Protocol (IPP)"), value: "ipp" },
                { text: i18n("IPP, encrypted (IPPS)"), value: "ipps" },
                { text: i18n("IPP over HTTP"), value: "http" },
                { text: i18n("AppSocket / JetDirect"), value: "socket" },
                { text: i18n("LPD"), value: "lpd" },
                { text: i18n("Windows printer (SMB)"), value: "smb" },
                { text: i18n("Other address (URI)"), value: "other" }
            ]
            value: current
            onActivated: v => { current = v; root.remote = []; root.remoteError = ""; }
        }
        SettingCard {
            iconName: "edit-rename"
            title: i18n("Address")
            subtitle: kind.current === "smb" ? i18n("e.g. workgroup/server/printer or server/printer")
                    : kind.current === "other" ? i18n("A full CUPS address, e.g. dnssd://… or usb://…")
                    : kind.current === "lpd" ? i18n("Name or IP address, e.g. 192.168.1.20")
                    : i18n("A printer's or a print server's name or IP address, e.g. 192.168.1.20")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    id: manualUri
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                    Accessible.name: i18n("Address")
                    onAccepted: next.clicked()
                }
                QQC2.Button {
                    id: next
                    text: i18n("Continue")
                    enabled: manualUri.text.trim() !== "" && (kind.current !== "other" || /^[a-z][a-z0-9+.-]*:/.test(manualUri.text.trim()))
                    onClicked: root.choose({ uri: root.uriOf(manualUri.text, kind.current), info: "", makeModel: "", id: "", location: "" })
                }
            }
        }
        SettingCard {
            visible: kind.current === "lpd"
            iconName: "view-list-details"
            title: i18n("Queue")
            subtitle: i18n("The queue name on the LPD server; empty for “queue”")
            chevron: false
            QQC2.TextField {
                id: lpdQueue
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                Accessible.name: i18n("Queue")
                validator: RegularExpressionValidator { regularExpression: /[^\/#\\ ]*/ }
            }
        }
        // a CUPS server on another computer: its shared printers
        SettingCard {
            visible: kind.current === "ipp" || kind.current === "ipps" || kind.current === "http"
            iconName: "network-server"
            title: i18n("Printers of a print server")
            subtitle: i18n("List the printers the computer at this address shares")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.BusyIndicator {
                    visible: root.remoteSearching
                    running: visible
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                QQC2.Button {
                    text: i18n("Search")
                    icon.name: "edit-find"
                    enabled: manualUri.text.trim() !== "" && !root.remoteSearching
                    onClicked: {
                        root.remoteSearching = true;
                        root.remoteError = "";
                        root.remote = [];
                        const t = manualUri.text.trim();
                        DevicesPrinters.searchHost(kind.current === "ipps" && !t.includes("://") ? "ipps://" + t : t);
                    }
                }
            }
        }
        QQC2.Label {
            visible: root.remoteError !== ""
            text: root.remoteError
            wrapMode: Text.Wrap
            color: Style.subText
            Layout.fillWidth: true
        }
        Repeater {
            model: root.remote
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.isClass ? "folder-network" : "printer"
                title: modelData.info
                subtitle: modelData.uri
                onClicked: root.choose(modelData)
            }
        }
    }

    // ---- Step 2: driver and names -----------------------------------------
    ColumnLayout {
        visible: root.step === 1
        spacing: 4
        Layout.fillWidth: true
        SettingCard {
            iconName: "printer"
            title: root.device ? (root.device.info || root.device.makeModel || root.device.uri) : ""
            subtitle: root.device ? root.device.uri : ""
            chevron: false
            QQC2.Button {
                text: i18n("Other printer")
                onClicked: root.step = 0
            }
        }
        DevicesPrinterLogin {
            id: login
            objectName: "printerLogin"
            uri: root.device ? root.device.uri : ""
        }
        SectionLabel { text: i18n("Driver") }
        DevicesPrinterDriver {
            id: driver
            recommended: root.recommended
            makeHint: root.device && root.device.makeModel ? root.device.makeModel.split(" ")[0] : ""
        }
        SectionLabel { text: i18n("Name") }
        SettingCard {
            iconName: "edit-rename"
            title: i18n("Queue name")
            subtitle: DevicesPrinters.validName(queueName.text) ? i18n("Short, without spaces; programs use it")
                    : i18n("Already used or not allowed (no spaces, / or #)")
            chevron: false
            QQC2.TextField { id: queueName; Layout.preferredWidth: Kirigami.Units.gridUnit * 14; Accessible.name: i18n("Queue name") }
        }
        SettingCard {
            iconName: "documentinfo"
            title: i18n("Description")
            subtitle: i18n("The name people see")
            chevron: false
            QQC2.TextField { id: description; Layout.preferredWidth: Kirigami.Units.gridUnit * 14; Accessible.name: i18n("Description") }
        }
        SettingCard {
            iconName: "mark-location"
            title: i18n("Location")
            subtitle: i18n("e.g. Office, 2nd floor")
            chevron: false
            QQC2.TextField { id: place; Layout.preferredWidth: Kirigami.Units.gridUnit * 14; Accessible.name: i18n("Location") }
        }
        RowLayout {
            Layout.topMargin: Kirigami.Units.largeSpacing
            Item { Layout.fillWidth: true }
            QQC2.BusyIndicator {
                visible: root.waitingFor !== ""
                running: visible
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            AccentButton {
                text: i18n("Add printer")
                icon.name: "list-add"
                enabled: root.device && driver.ppd !== "" && DevicesPrinters.validName(queueName.text) && root.waitingFor === ""
                onClicked: {
                    root.waitingFor = queueName.text;
                    DevicesPrinters.addPrinter(queueName.text, login.apply(root.device.uri), driver.ppd, description.text.trim(), place.text.trim());
                }
            }
        }
    }
}
