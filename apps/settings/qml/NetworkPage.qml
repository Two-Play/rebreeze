/*
    Own page "Network": Wi-Fi on/off, airplane mode, the connections in
    use and the available ones (connect, disconnect, password for new
    networks, details with transfer rates and a QR code to share Wi-Fi),
    and the whole connection editor of KDE's network module: every saved
    connection with all its settings (NetEditor), adding Wi-Fi, hotspot,
    Ethernet, VPN, WireGuard, bridge, bond, VLAN and DSL connections,
    importing and exporting VPN files, and the options of plasma-nm.
    Live state comes from Plasma's network models like the network
    applet; saved connections from NetworkManager through NetConnections.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.prison as Prison
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "network"
    title: i18n("Network")

    PlasmaNM.Handler { id: handler }
    PlasmaNM.EnabledConnections { id: nmEnabled }
    PlasmaNM.AvailableDevices { id: devices }
    readonly property var config: PlasmaNM.ConfigurationProxy
    // plasma-nm options without change signals: read once, kept here
    property bool forAllUsers: false
    property bool askPin: false
    // plasma-nm's own settings that its QML side cannot write: read and
    // written in its file directly ([General] in plasma-nm), where its
    // password agent and notifications read them
    readonly property bool passwordDialog: { Sys.revision; return Sys.read("plasma-nm", "General", "ShowPasswordDialog", true) === true; }
    readonly property bool connectionNotes: { Sys.revision; return Sys.read("plasma-nm", "General", "ConnectionNotificationsEnabled", true) === true; }
    PlasmaNM.NetworkModel { id: networks }
    PlasmaNM.AppletProxyModel { id: sorted; sourceModel: networks }

    // "" = the page; "saved" = all saved connections; "edit" = one of
    // them (editPath); "details" = a connection in use (detail)
    property string level: ""
    property string editPath: ""
    property var detail: null
    property string detailPath: ""
    function closeDetails() {
        detail = null;
        detailPath = "";
        level = "";
    }
    trail: level === "saved" ? [i18n("Saved connections")]
         : level === "edit" ? [i18n("Saved connections"), editor.name || i18n("Connection")]
         : level === "details" && detail ? [detail.ItemUniqueName] : []
    function goToLevel(index) {
        if (index === 0) level = "";
        else if (index === 1 && level === "edit") level = "saved";
    }
    onLevelChanged: {
        contentItem.contentY = 0;
        if (level !== "edit") editPath = "";
    }
    function edit(path) {
        editPath = path;
        level = "edit";
    }

    // connected ones and the rest of the applet's sorted list; counted
    // again whenever the list or a state changes
    property int activeCount: 0
    property int otherCount: 0
    function recount() {
        let a = 0;
        const role = sorted.KItemModels.KRoleNames.role("ConnectionState");
        for (let i = 0; i < sorted.rowCount(); ++i) {
            const st = sorted.data(sorted.index(i, 0), role);
            if (st === PlasmaNM.Enums.Activated || st === PlasmaNM.Enums.Activating) ++a;
        }
        activeCount = a;
        otherCount = sorted.rowCount() - a;
    }
    Connections {
        target: sorted
        function onRowsInserted() { page.recount(); }
        function onRowsRemoved() { page.recount(); }
        function onModelReset() { page.recount(); }
        function onDataChanged() { page.recount(); }
        function onLayoutChanged() { page.recount(); }
    }
    Component.onCompleted: {
        recount();
        forAllUsers = config.systemConnectionsByDefault;
        askPin = config.unlockModemOnDetection;
    }

    Timer {
        // keep the Wi-Fi list fresh while the page is shown
        interval: 10000
        repeat: true
        triggeredOnStart: true
        running: nmEnabled.wirelessEnabled && page.level === ""
        onTriggered: handler.requestScan()
    }

    function typeIcon(type) {
        switch (type) {
        case PlasmaNM.Enums.Wireless: return "network-wireless";
        case PlasmaNM.Enums.Wired: return "network-wired";
        case PlasmaNM.Enums.Vpn: return "network-vpn";
        case PlasmaNM.Enums.Bluetooth: return "network-bluetooth";
        case PlasmaNM.Enums.Gsm: case PlasmaNM.Enums.Cdma: return "network-mobile-100";
        default: return "network-wired";
        }
    }
    function secured(security) {
        return security !== PlasmaNM.Enums.NoneSecurity && security !== PlasmaNM.Enums.UnknownSecurity;
    }
    // networks that need a user name and certificates: no single password
    function enterprise(security) {
        return ["DynamicWep", "Leap", "WpaEap", "Wpa2Eap", "Wpa3Eap", "Wpa3SuiteB192"].some(n => PlasmaNM.Enums[n] !== undefined && PlasmaNM.Enums[n] === security);
    }
    // the shortest password of the network's security (WEP keys: 5 characters)
    function minPassword(security) {
        return security === PlasmaNM.Enums.StaticWep ? 5 : 8;
    }
    // NetworkManager's type of a saved connection → [section, icon]
    function kindOf(type) {
        switch (type) {
        case "802-11-wireless": return [i18n("Wi-Fi"), "network-wireless"];
        case "802-3-ethernet": return [i18n("Ethernet"), "network-wired"];
        case "vpn": return [i18n("VPN"), "network-vpn"];
        case "wireguard": return [i18n("WireGuard"), "network-vpn"];
        case "bridge": return [i18n("Bridge"), "network-wired"];
        case "bond": return [i18n("Bond"), "network-wired"];
        case "vlan": return [i18n("VLAN"), "network-wired"];
        case "team": return [i18n("Team"), "network-wired"];
        case "macsec": return [i18n("MACsec"), "network-wired"];
        case "infiniband": return [i18n("InfiniBand"), "network-wired"];
        case "gsm": case "cdma": return [i18n("Mobile broadband"), "network-mobile-100"];
        case "pppoe": return [i18n("DSL"), "network-modem"];
        case "bluetooth": return [i18n("Bluetooth"), "network-bluetooth"];
        default: return [i18n("Other"), "network-wired"];
        }
    }
    // saved connections without the devices of bridges and bonds (shown
    // there), and virtual ones only if plasma-nm is told to show them
    readonly property var saved: {
        NetConnections.revision;
        return NetConnections.list.filter(c => c.master === "" && (config.manageVirtualConnections || ["bridge", "bond", "vlan", "team"].indexOf(c.type) < 0 || c.active));
    }
    readonly property var savedKinds: {
        const out = [];
        for (const c of saved) {
            const k = kindOf(c.type)[0];
            if (out.indexOf(k) < 0) out.push(k);
        }
        return out;
    }

    // ---- Adding --------------------------------------------------------
    // the next "add" that finishes opens its editor
    property bool openAdded: false
    property string message: ""
    Connections {
        target: NetConnections
        function onFinished(op, ok, detail) {
            if (op === "add" && page.openAdded) {
                page.openAdded = false;
                if (ok) page.edit(detail);
                else page.message = i18n("The connection could not be added: %1", detail);
            } else if (op === "import") {
                page.message = ok ? i18n("The VPN was imported.") : i18n("The VPN could not be imported: %1", detail);
            } else if (!ok && op !== "update") {
                page.message = detail;
            }
        }
    }
    function randomPassword() {
        const chars = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789";
        let out = "";
        for (let i = 0; i < 12; ++i) out += chars[Math.floor(Math.random() * chars.length)];
        return out;
    }
    // the settings of a new connection of a kind
    function newSettings(kind, name, ssid, password, device, vlanId) {
        const conn = { id: name, autoconnect: true };
        if (!page.forAllUsers) conn.permissions = ["user:" + NetConnections.userName() + ":"];
        const ip = { ipv4: { method: "auto" }, ipv6: { method: "auto" } };
        let s;
        switch (kind) {
        case "wifi":
            conn.type = "802-11-wireless";
            s = { "802-11-wireless": { ssid: ssid, mode: "infrastructure" } };
            if (password !== "") s["802-11-wireless-security"] = { "key-mgmt": "wpa-psk", psk: password };
            break;
        case "hotspot":
            conn.type = "802-11-wireless";
            conn.autoconnect = false;
            s = { "802-11-wireless": { ssid: ssid, mode: "ap", band: "bg" },
                  "802-11-wireless-security": { "key-mgmt": "wpa-psk", psk: password || randomPassword() } };
            ip.ipv4.method = "shared";
            ip.ipv6.method = "ignore";
            break;
        case "ethernet":
            conn.type = "802-3-ethernet";
            s = { "802-3-ethernet": {} };
            if (device !== "") conn["interface-name"] = device;
            break;
        case "wireguard":
            conn.type = "wireguard";
            conn["interface-name"] = device || "wg0";
            s = { wireguard: { "peer-routes": true } };
            ip.ipv4.method = "disabled";
            ip.ipv6.method = "disabled";
            break;
        case "bridge": case "bond": case "team":
            conn.type = kind;
            conn["interface-name"] = device || (kind === "bridge" ? "br0" : kind === "bond" ? "bond0" : "team0");
            s = {};
            s[kind] = kind === "bond" ? { options: { mode: "active-backup", miimon: "100" } }
                    : kind === "team" ? { config: JSON.stringify({ runner: { name: "activebackup" }, link_watch: { name: "ethtool" } }) }
                    : { stp: true };
            break;
        case "infiniband":
            conn.type = "infiniband";
            s = { infiniband: { "transport-mode": "datagram" } };
            if (device !== "") conn["interface-name"] = device;
            break;
        case "macsec":
            conn.type = "macsec";
            conn["interface-name"] = "macsec-" + device;
            // pre-shared key mode; keys are entered in the editor afterwards
            s = { macsec: { parent: device, mode: 0, encrypt: true, validation: 2, "send-sci": true } };
            break;
        case "vlan":
            conn.type = "vlan";
            conn["interface-name"] = device + "." + vlanId;
            s = { vlan: { parent: device, id: vlanId } };
            break;
        case "pppoe":
            conn.type = "pppoe";
            s = { pppoe: { username: ssid, password: password || null, parent: device || null }, "802-3-ethernet": {} };
            break;
        default: // "vpn:<service>"
            conn.type = "vpn";
            s = { vpn: { "service-type": kind.slice(4), data: {} } };
        }
        s.connection = conn;
        s.ipv4 = ip.ipv4;
        s.ipv6 = ip.ipv6;
        return s;
    }

    FormDialog {
        id: addDialog
        title: i18n("Add a connection")
        acceptText: i18n("Add")
        acceptIcon: "list-add"
        readonly property string kind: kindBox.currentValue || "wifi"
        readonly property bool needsSsid: kind === "wifi" || kind === "hotspot"
        readonly property bool needsDevice: kind === "vlan" || kind === "pppoe" || kind === "macsec"
        acceptEnabled: nameField.text.trim() !== ""
                       && (!needsSsid || ssidField.text !== "")
                       && (kind !== "hotspot" || passField.text === "" || passField.text.length >= 8)
                       && (kind !== "wifi" || passField.text === "" || passField.text.length >= 8)
                       && (!needsDevice || kind === "pppoe" || deviceBox.currentText !== "")
        onOpened: { nameField.text = ""; ssidField.text = ""; passField.text = ""; nameField.forceActiveFocus(); }
        onAccepted: {
            page.openAdded = true;
            NetConnections.add(page.newSettings(kind, nameField.text.trim(), kind === "pppoe" ? userField.text : ssidField.text,
                                                passField.text, needsDevice ? deviceBox.currentText : ifaceField.text.trim(),
                                                vlanBox.value));
        }
        QQC2.Label { text: i18n("Kind") }
        QQC2.ComboBox {
            id: kindBox
            Layout.fillWidth: true
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "wifi", text: i18n("Wi-Fi") },
                { value: "hotspot", text: i18n("Wi-Fi hotspot") },
                { value: "ethernet", text: i18n("Ethernet") },
                { value: "wireguard", text: i18n("WireGuard") }
            ].concat(NetConnections.vpnPlugins.map(p => ({ value: "vpn:" + p.service, text: i18n("VPN: %1", p.name) }))).concat([
                { value: "bridge", text: i18n("Bridge") },
                { value: "bond", text: i18n("Bond") },
                { value: "vlan", text: i18n("VLAN") },
                { value: "team", text: i18n("Team") },
                { value: "macsec", text: i18n("MACsec") },
                { value: "infiniband", text: i18n("InfiniBand") },
                { value: "pppoe", text: i18n("DSL (PPPoE)") }
            ])
        }
        QQC2.Label { text: i18n("Name") }
        QQC2.TextField {
            id: nameField
            Layout.fillWidth: true
            Accessible.name: i18n("Name")
        }
        QQC2.Label { visible: addDialog.needsSsid; text: i18n("Network name (SSID)") }
        QQC2.TextField {
            id: ssidField
            visible: addDialog.needsSsid
            Layout.fillWidth: true
            Accessible.name: i18n("Network name (SSID)")
        }
        QQC2.Label { visible: addDialog.kind === "pppoe"; text: i18n("User name") }
        QQC2.TextField {
            id: userField
            visible: addDialog.kind === "pppoe"
            Layout.fillWidth: true
            Accessible.name: i18n("User name")
        }
        QQC2.Label {
            visible: addDialog.needsSsid || addDialog.kind === "pppoe"
            text: addDialog.kind === "hotspot" ? i18n("Password (empty: one is made up)") : i18n("Password (optional)")
        }
        Kirigami.PasswordField {
            id: passField
            visible: addDialog.needsSsid || addDialog.kind === "pppoe"
            Layout.fillWidth: true
            Accessible.name: i18n("Password")
        }
        QQC2.Label {
            visible: ["ethernet", "wireguard", "bridge", "bond", "team", "infiniband"].indexOf(addDialog.kind) >= 0
            text: addDialog.kind === "ethernet" || addDialog.kind === "infiniband" ? i18n("Only on device (optional)") : i18n("Interface name")
        }
        QQC2.TextField {
            id: ifaceField
            visible: ["ethernet", "wireguard", "bridge", "bond", "team", "infiniband"].indexOf(addDialog.kind) >= 0
            Layout.fillWidth: true
            placeholderText: addDialog.kind === "wireguard" ? "wg0" : addDialog.kind === "bridge" ? "br0" : addDialog.kind === "bond" ? "bond0" : addDialog.kind === "team" ? "team0" : addDialog.kind === "infiniband" ? "ib0" : "eth0"
            Accessible.name: i18n("Interface name")
        }
        QQC2.Label { visible: addDialog.needsDevice; text: i18n("Device") }
        QQC2.ComboBox {
            id: deviceBox
            visible: addDialog.needsDevice
            Layout.fillWidth: true
            model: NetConnections.devices.filter(d => d.type === 1 || (addDialog.kind !== "pppoe" && (d.type === 10 || d.type === 13 || d.type === 15))).map(d => d.iface)
            Accessible.name: i18n("Device")
        }
        QQC2.Label { visible: addDialog.kind === "vlan"; text: i18n("VLAN ID") }
        QQC2.SpinBox {
            id: vlanBox
            visible: addDialog.kind === "vlan"
            from: 1
            to: 4094
            value: 1
            editable: true
            Accessible.name: i18n("VLAN ID")
        }
    }
    FileDialog {
        id: importDialog
        title: i18n("Import a VPN")
        nameFilters: [i18n("VPN files (*.ovpn *.conf *.pcf *.pbk)"), i18n("All files (*)")]
        onAccepted: NetConnections.importVpn(String(selectedFile))
    }

    Notice {
        visible: page.message !== ""
        text: page.message
        actionText: i18n("Close")
        onAction: page.message = ""
        Layout.fillWidth: true
    }

    component NetworkCard: SettingCard {
        id: card
        required property var model
        readonly property bool isActive: model.ConnectionState === PlasmaNM.Enums.Activated
        readonly property bool activating: model.ConnectionState === PlasmaNM.Enums.Activating
        readonly property bool saved: model.Uuid !== ""
        readonly property bool needsPassword: !saved && page.secured(model.SecurityType)
        property bool askPassword: false
        // the details level of a connection that goes away (or is no longer
        // in use) must not stay open as an empty dead end
        readonly property bool shownInDetails: page.level === "details" && page.detailPath !== "" && page.detailPath === String(model.ConnectionPath)
        onIsActiveChanged: if (!isActive && shownInDetails) page.closeDetails()
        Component.onDestruction: if (shownInDetails) page.closeDetails()
        iconName: model.Type === PlasmaNM.Enums.Wireless ? model.ConnectionIcon : page.typeIcon(model.Type)
        title: model.ItemUniqueName
        subtitle: {
            const parts = [];
            if (isActive) parts.push(i18n("Connected"));
            else if (activating) parts.push(i18n("Connecting…"));
            else if (saved) parts.push(i18n("Saved"));
            if (model.Type === PlasmaNM.Enums.Wireless) {
                parts.push(page.secured(model.SecurityType) ? i18n("Secured") : i18n("Open"));
                parts.push(i18nc("signal strength", "%1 %", model.Signal));
            }
            return parts.join(" · ");
        }
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Kirigami.PasswordField {
                id: password
                visible: card.askPassword
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                placeholderText: i18n("Password")
                onAccepted: connectButton.clicked()
                Keys.onEscapePressed: { card.askPassword = false; text = ""; }
            }
            QQC2.Button {
                id: connectButton
                text: card.isActive || card.activating ? i18n("Disconnect") : i18n("Connect")
                // a network with a user name and certificates is set up in the editor, not with a password
                enabled: (!card.askPassword || password.text.length >= page.minPassword(card.model.SecurityType))
                         && !(card.needsPassword && page.enterprise(card.model.SecurityType))
                QQC2.ToolTip.text: i18n("This network needs a user name or certificates. Set it up under “Saved connections”.")
                QQC2.ToolTip.visible: hovered && card.needsPassword && page.enterprise(card.model.SecurityType)
                onClicked: {
                    if (card.isActive || card.activating) {
                        handler.deactivateConnection(card.model.ConnectionPath, card.model.DevicePath);
                    } else if (card.saved) {
                        handler.activateConnection(card.model.ConnectionPath, card.model.DevicePath, card.model.SpecificPath);
                    } else if (card.needsPassword && !card.askPassword) {
                        card.askPassword = true;
                        password.forceActiveFocus();
                    } else {
                        handler.addAndActivateConnection(card.model.DevicePath, card.model.SpecificPath, password.text);
                        card.askPassword = false;
                    }
                }
            }
            QQC2.ToolButton {
                visible: card.isActive
                icon.name: "documentinfo"
                onClicked: { page.detail = card.model; page.detailPath = String(card.model.ConnectionPath); page.level = "details"; }
                QQC2.ToolTip.text: i18n("Details")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
            QQC2.ToolButton {
                visible: card.saved
                icon.name: "configure"
                onClicked: page.edit(card.model.ConnectionPath)
                QQC2.ToolTip.text: i18n("Settings")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
            QQC2.ToolButton {
                visible: card.saved && !card.isActive
                icon.name: "edit-delete"
                onClicked: {
                    const path = card.model.ConnectionPath;
                    page.ask(i18n("Forget this network?"), i18n("Its saved settings and password are deleted."), () => handler.removeConnection(path));
                }
                QQC2.ToolTip.text: i18n("Forget")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SwitchCard {
            visible: devices.wirelessDeviceAvailable
            iconName: "network-wireless"
            title: i18n("Wi-Fi")
            subtitle: nmEnabled.wirelessHwEnabled ? "" : i18n("Turned off by a hardware switch")
            enabled: nmEnabled.wirelessHwEnabled && !config.airplaneModeEnabled
            isOn: nmEnabled.wirelessEnabled
            onSwitched: on => handler.enableWireless(on)
        }
        SwitchCard {
            visible: devices.modemDeviceAvailable
            iconName: "network-mobile-100"
            title: i18n("Mobile broadband")
            enabled: nmEnabled.wwanHwEnabled && !config.airplaneModeEnabled
            isOn: nmEnabled.wwanEnabled
            onSwitched: on => handler.enableWwan(on)
        }
        SwitchCard {
            iconName: "network-flightmode-on"
            title: i18n("Airplane mode")
            subtitle: i18n("Turns off all wireless connections")
            isOn: config.airplaneModeEnabled
            onSwitched: on => { handler.enableAirplaneMode(on); config.airplaneModeEnabled = on; }
        }

        // ---- Connections ---------------------------------------------------
        SectionLabel { text: i18n("Connected") }
        QQC2.Label {
            visible: page.activeCount === 0
            text: i18n("Not connected to a network.")
            color: Style.subText
        }
        Repeater {
            model: sorted
            delegate: NetworkCard { visible: isActive || activating }
        }

        SectionLabel {
            visible: page.otherCount > 0
            text: i18n("Available")
        }
        Repeater {
            model: sorted
            delegate: NetworkCard { visible: !isActive && !activating }
        }

        SectionLabel { text: i18n("Connections") }
        SettingCard {
            iconName: "network-connect"
            title: i18n("Saved connections")
            subtitle: i18np("%1 connection: change, export or remove", "%1 connections: change, export or remove", page.saved.length)
            onClicked: page.level = "saved"
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a connection")
            subtitle: i18n("Wi-Fi, Ethernet, VPN, WireGuard, bridge, bond, VLAN, DSL")
            onClicked: addDialog.open()
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Import a VPN")
            subtitle: i18n("From an OpenVPN, WireGuard or other VPN file")
            onClicked: importDialog.open()
        }

        SectionLabel { text: i18n("Options") }
        SwitchCard {
            iconName: "system-users"
            title: i18n("New connections for all users")
            subtitle: i18n("Otherwise new connections are only yours")
            isOn: page.forAllUsers
            onSwitched: on => { config.systemConnectionsByDefault = on; page.forAllUsers = on; }
        }
        SwitchCard {
            iconName: "network-wired"
            title: i18n("Show virtual connections")
            subtitle: i18n("Bridges, bonds and VLANs in the lists")
            isOn: config.manageVirtualConnections
            onSwitched: on => config.manageVirtualConnections = on
        }
        SwitchCard {
            iconName: "network-mobile-100"
            title: i18n("Ask for the SIM PIN when a modem is found")
            isOn: page.askPin
            onSwitched: on => { config.unlockModemOnDetection = on; page.askPin = on; }
        }
        SwitchCard {
            iconName: "dialog-password"
            title: i18n("Ask for missing passwords in a window")
            subtitle: i18n("Otherwise in the network list of the panel")
            isOn: page.passwordDialog
            onSwitched: on => Sys.write("plasma-nm", "General", "ShowPasswordDialog", on)
        }
        SwitchCard {
            objectName: "connectionNotifications"
            iconName: "preferences-desktop-notification"
            title: i18n("Notifications for connection changes")
            subtitle: i18n("When a network is connected or the connection is lost")
            isOn: page.connectionNotes
            onSwitched: on => Sys.write("plasma-nm", "General", "ConnectionNotificationsEnabled", on)
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "network-connect"
            title: i18n("Proxy")
            subtitle: i18n("For networks that need a proxy server")
            onClicked: page.moduleClicked("@proxy")
        }
        SettingCard {
            iconName: "network-wireless-hotspot"
            title: i18n("Mobile hotspot")
            subtitle: i18n("Share the internet connection over Wi-Fi")
            onClicked: page.moduleClicked("@hotspot")
        }
    }

    // ---- Saved connections ---------------------------------------------
    ColumnLayout {
        visible: page.level === "saved"
        spacing: 4
        Layout.fillWidth: true

        SettingCard {
            iconName: "list-add"
            title: i18n("Add a connection")
            onClicked: addDialog.open()
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Import a VPN")
            onClicked: importDialog.open()
        }
        Repeater {
            model: page.savedKinds
            delegate: ColumnLayout {
                id: kindGroup
                required property string modelData
                spacing: 4
                Layout.fillWidth: true
                SectionLabel { text: kindGroup.modelData }
                Repeater {
                    model: page.saved.filter(c => page.kindOf(c.type)[0] === kindGroup.modelData)
                    delegate: SettingCard {
                        required property var modelData
                        iconName: page.kindOf(modelData.type)[1]
                        title: modelData.id
                        subtitle: {
                            const parts = [];
                            if (modelData.active) parts.push(i18n("Connected"));
                            if (modelData.type === "vpn" && modelData.vpnType) parts.push(modelData.vpnType);
                            if (modelData.iface) parts.push(modelData.iface);
                            if (modelData.timestamp > 0) parts.push(i18n("Last used %1", new Date(modelData.timestamp * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat)));
                            else parts.push(i18n("Never used"));
                            return parts.join(" · ");
                        }
                        onClicked: page.edit(modelData.path)
                    }
                }
            }
        }
    }

    // ---- One connection ------------------------------------------------
    NetEditor {
        id: editor
        visible: page.level === "edit"
        path: page.editPath
        onRemoved: page.level = "saved"
        onOpen: p => page.edit(p)
    }

    // ---- Details of a connection in use --------------------------------
    ColumnLayout {
        id: details
        visible: page.level === "details" && page.detail !== null
        spacing: 4
        Layout.fillWidth: true

        // transfer rates from the byte counters
        property real rx: 0
        property real tx: 0
        property real lastRx: -1
        property real lastTx: -1
        Timer {
            interval: 2000
            repeat: true
            triggeredOnStart: true
            running: details.visible
            onTriggered: {
                const d = page.detail;
                if (!d) return;
                networks.setDeviceStatisticsRefreshRateMs(d.DevicePath, 2000);
                if (details.lastRx >= 0) {
                    details.rx = Math.max(0, (d.RxBytes - details.lastRx) / 2);
                    details.tx = Math.max(0, (d.TxBytes - details.lastTx) / 2);
                }
                details.lastRx = d.RxBytes;
                details.lastTx = d.TxBytes;
            }
        }
        onVisibleChanged: { lastRx = -1; lastTx = -1; rx = 0; tx = 0; qr.code = ""; }
        function speed(bytes) {
            return i18n("%1/s", Qt.locale().formattedDataSize(Math.round(bytes), 1, Locale.DataSizeSIFormat));
        }

        SectionLabel { first: true; text: i18n("Transfer") }
        Card {
            Layout.fillWidth: true
            InfoRow { label: i18n("Download"); value: details.speed(details.rx) }
            InfoRow { label: i18n("Upload"); value: details.speed(details.tx) }
            InfoRow {
                label: i18n("Total")
                value: page.detail ? i18n("%1 received, %2 sent", Qt.locale().formattedDataSize(page.detail.RxBytes, 1, Locale.DataSizeSIFormat),
                                          Qt.locale().formattedDataSize(page.detail.TxBytes, 1, Locale.DataSizeSIFormat)) : ""
            }
        }
        SectionLabel { text: i18n("Details") }
        Card {
            Layout.fillWidth: true
            Repeater {
                model: page.detail ? page.detail.ConnectionDetailsModel : null
                delegate: Loader {
                    required property bool isSection
                    required property string sectionTitle
                    required property string detailLabel
                    required property string detailValue
                    Layout.fillWidth: true
                    sourceComponent: isSection ? sectionRow : valueRow
                    Component {
                        id: sectionRow
                        QQC2.Label {
                            text: sectionTitle
                            font.weight: Font.DemiBold
                            topPadding: Kirigami.Units.smallSpacing
                        }
                    }
                    Component {
                        id: valueRow
                        InfoRow { label: detailLabel; value: detailValue }
                    }
                }
            }
        }
        SettingCard {
            visible: page.detail !== null && page.detail.Type === PlasmaNM.Enums.Wireless
            iconName: "view-barcode-qr"
            title: i18n("Share this Wi-Fi")
            subtitle: i18n("Other devices join by scanning a QR code")
            chevron: false
            QQC2.Button {
                text: i18n("Show QR code")
                onClicked: handler.requestWifiCode(page.detail.ConnectionPath, page.detail.Ssid, page.detail.SecurityType)
            }
        }
        Connections {
            target: handler
            function onWifiCodeReceived(data, ssid) { qr.code = data; }
        }
        Card {
            id: qr
            property string code: ""
            visible: code !== ""
            Layout.fillWidth: true
            Prison.Barcode {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                Layout.preferredHeight: Kirigami.Units.gridUnit * 12
                barcodeType: Prison.Barcode.QRCode
                content: qr.code
            }
        }
        SettingCard {
            visible: page.detail !== null && page.detail.Uuid !== ""
            iconName: "configure"
            title: i18n("Settings of this connection")
            onClicked: page.edit(page.detail.ConnectionPath)
        }
    }

    // asks before something is removed
    function ask(title, text, action) {
        sure.title = title;
        sure.text = text;
        sure.action = action;
        sure.open();
    }
    ConfirmDialog {
        id: sure
        property var action: null
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (action) action()
    }
}
