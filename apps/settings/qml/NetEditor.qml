/*
    Editor of one saved network connection (the inner level of the
    "Network" page): general settings, then what fits the kind of
    connection (Wi-Fi, security, Ethernet, VPN, WireGuard, bridge, bond,
    VLAN, DSL, mobile broadband) and IPv4/IPv6. Every change is saved at
    once through NetConnections (NetworkManager's Update), like the other
    pages; NetworkManager uses it the next time the connection starts.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: ed
    spacing: 4
    Layout.fillWidth: true

    property string path
    // the settings in plain values: {setting: {key: value}}
    property var s: ({})
    property string error: ""
    signal removed()
    // another connection to edit (a device of a bridge or bond)
    signal open(string path)

    onPathChanged: reload()
    function reload() {
        error = "";
        s = path !== "" ? NetConnections.load(path) : ({});
    }
    function v(setting, key, fallback) {
        const g = s[setting];
        return g && g[key] !== undefined && g[key] !== null ? g[key] : fallback;
    }
    function has(setting) { return s[setting] !== undefined; }
    // several changes at once: {setting: {key: value}} (null removes)
    function apply(changes) {
        const n = Object.assign({}, s);
        for (const setting in changes) {
            const c = changes[setting];
            if (c === null) { delete n[setting]; continue; }
            n[setting] = c.__replace ? {} : Object.assign({}, n[setting] || {});
            for (const k in c) {
                if (k === "__replace") continue;
                if (c[k] === null) delete n[setting][k];
                else n[setting][k] = c[k];
            }
        }
        s = n;
        NetConnections.update(path, changes);
    }
    // what was typed and refused (the field shows the stored value again)
    property string inputError: ""
    function reject(message) { inputError = message; }
    function put(setting, key, value) {
        inputError = "";
        const c = {};
        c[setting] = {};
        c[setting][key] = value;
        apply(c);
    }

    readonly property string type: v("connection", "type", "")
    readonly property string uuid: v("connection", "uuid", "")
    readonly property string name: v("connection", "id", "")
    readonly property bool isPort: v("connection", "master", v("connection", "controller", "")) !== ""
    readonly property var info: { NetConnections.revision; return NetConnections.list.find(c => c.path === ed.path) || {}; }
    readonly property bool hasIp: !isPort && ["802-11-wireless", "802-3-ethernet", "vpn", "wireguard", "bridge", "bond", "vlan", "team", "macsec", "infiniband", "gsm", "cdma", "pppoe", "bluetooth"].indexOf(type) >= 0

    Connections {
        target: NetConnections
        function onFinished(op, ok, detail) {
            if (op === "update" && detail === ed.path && !ok) {
                ed.reload();
                ed.error = NetConnections.lastError;
            } else if (op === "update" && ok) {
                ed.error = "";
            }
        }
    }

    // ---- helpers for the sections -------------------------------------
    // hardware addresses of devices of a NetworkManager device type
    function deviceMacs(devType, current) {
        const out = [{ value: "", text: i18n("Any device") }];
        for (const d of NetConnections.devices)
            if (d.type === devType && d.hw) out.push({ value: String(d.hw).toUpperCase(), text: d.iface + " (" + d.hw + ")" });
        if (current && !out.some(o => o.value === current)) out.push({ value: current, text: current });
        return out;
    }
    function deviceNames(devTypes, current) {
        const out = [{ value: "", text: i18n("Any device") }];
        for (const d of NetConnections.devices)
            if (devTypes.indexOf(d.type) >= 0) out.push({ value: d.iface, text: d.iface });
        if (current && !out.some(o => o.value === current)) out.push({ value: current, text: current });
        return out;
    }
    readonly property var clonedModes: [
        { value: "", text: i18n("Default") },
        { value: "permanent", text: i18n("Its own address") },
        { value: "preserve", text: i18n("Leave unchanged") },
        { value: "random", text: i18n("Random each time") },
        { value: "stable", text: i18n("Random, stable per network") },
        { value: "custom", text: i18n("Custom address") }
    ]
    function isMac(text) { return /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(text); }

    Notice {
        visible: ed.error !== ""
        type: "error"
        text: i18n("The change was not saved: %1", ed.error)
        Layout.fillWidth: true
    }

    // ---- Status and actions -------------------------------------------
    SettingCard {
        iconName: "network-connect"
        title: ed.info.active ? i18n("Connected") : i18n("Not connected")
        subtitle: ed.info.timestamp > 0 ? i18n("Last used %1", new Date(ed.info.timestamp * 1000).toLocaleString(Qt.locale(), Locale.ShortFormat)) : ""
        chevron: false
        visible: !ed.isPort
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                text: ed.info.active ? i18n("Disconnect") : i18n("Connect")
                onClicked: ed.info.active ? NetConnections.deactivate(ed.path) : NetConnections.activate(ed.path)
            }
            QQC2.Button {
                visible: ed.type === "vpn" || ed.type === "wireguard"
                text: i18n("Export…")
                icon.name: "document-export"
                onClicked: exportDialog.open()
            }
            QQC2.Button {
                text: i18n("Remove")
                icon.name: "edit-delete"
                onClicked: removeDialog.open()
            }
        }
    }
    FileDialog {
        id: exportDialog
        fileMode: FileDialog.SaveFile
        currentFile: Nav.fileUrl(Sys.homePath()) + "/" + ed.name.replace(/[^A-Za-z0-9_.-]+/g, "_") + (ed.type === "wireguard" ? ".conf" : ".ovpn")
        onAccepted: {
            const err = NetConnections.exportTo(ed.path, String(selectedFile));
            ed.error = err;
        }
    }
    FormDialog {
        id: removeDialog
        title: i18n("Remove connection?")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: { NetConnections.remove(ed.path); ed.removed(); }
        QQC2.Label {
            textFormat: Text.PlainText
            text: i18n("“%1” and its settings and passwords are removed.", ed.name)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    // ---- General ------------------------------------------------------
    Notice {
        visible: ed.inputError !== ""
        Layout.fillWidth: true
        type: "warning"
        text: ed.inputError
    }
    SectionLabel { text: i18n("General") }
    TextCard {
        iconName: "edit-rename"
        title: i18n("Name")
        text: ed.name
        onAccepted: t => { if (t.trim() !== "") ed.put("connection", "id", t.trim()); else ed.reject(i18n("The name cannot be empty.")); }
    }
    ExpanderCard {
        visible: !ed.isPort
        iconName: "view-refresh"
        title: i18n("Connect automatically")
        subtitle: i18n("When the network is in reach")
        switchable: true
        isOn: ed.v("connection", "autoconnect", true) === true
        onSwitched: on => ed.put("connection", "autoconnect", on)
        SpinCard {
            title: i18n("Priority")
            subtitle: i18n("Higher numbers are preferred")
            from: -999
            to: 999
            value: Number(ed.v("connection", "autoconnect-priority", 0))
            onChanged: val => ed.put("connection", "autoconnect-priority", val)
        }
        SpinCard {
            title: i18n("Attempts")
            subtitle: i18n("0 = keep trying, -1 = default")
            from: -1
            to: 100
            value: Number(ed.v("connection", "autoconnect-retries", -1))
            onChanged: val => ed.put("connection", "autoconnect-retries", val)
        }
    }
    SwitchCard {
        visible: !ed.isPort
        iconName: "system-users"
        title: i18n("All users may use it")
        subtitle: i18n("Otherwise only you")
        isOn: ed.v("connection", "permissions", []).length === 0
        onSwitched: on => ed.put("connection", "permissions", on ? [] : ["user:" + NetConnections.userName() + ":"])
    }
    ComboCard {
        visible: !ed.isPort
        iconName: "network-mobile-100"
        title: i18n("Metered connection")
        subtitle: i18n("Apps avoid large downloads on metered connections")
        model: [
            { value: 0, text: i18n("Decide automatically") },
            { value: 1, text: i18n("Yes") },
            { value: 2, text: i18n("No") }
        ]
        value: { const m = Number(ed.v("connection", "metered", 0)); return m > 2 ? 0 : m; }
        onActivated: val => ed.put("connection", "metered", val)
    }
    ComboCard {
        visible: !ed.isPort && ed.type !== "vpn" && ed.type !== "wireguard"
        iconName: "network-vpn"
        title: i18n("Also connect a VPN")
        model: {
            const out = [{ value: "", text: i18n("None") }];
            for (const c of NetConnections.list)
                if (c.type === "vpn" || c.type === "wireguard") out.push({ value: c.uuid, text: c.id });
            return out;
        }
        value: ed.v("connection", "secondaries", [])[0] || ""
        onActivated: val => ed.put("connection", "secondaries", val === "" ? [] : [val])
    }
    ComboCard {
        visible: ["802-11-wireless", "802-3-ethernet", "pppoe", "infiniband"].indexOf(ed.type) >= 0
        iconName: "network-card"
        title: i18n("Only on this device")
        model: ed.deviceNames(ed.type === "802-11-wireless" ? [2] : ed.type === "infiniband" ? [9] : [1], ed.v("connection", "interface-name", ""))
        value: ed.v("connection", "interface-name", "")
        onActivated: val => ed.put("connection", "interface-name", val === "" ? null : val)
    }
    TextCard {
        visible: ["bridge", "bond", "vlan", "wireguard", "team", "macsec"].indexOf(ed.type) >= 0
        iconName: "network-card"
        title: i18n("Interface name")
        subtitle: i18n("The name of the network interface this connection creates")
        text: ed.v("connection", "interface-name", "")
        onAccepted: t => { if (t.trim() !== "") ed.put("connection", "interface-name", t.trim()); else ed.reject(i18n("The interface name cannot be empty.")); }
    }
    TextCard {
        visible: !ed.isPort
        iconName: "security-high"
        title: i18n("Firewall zone")
        placeholder: i18n("Default")
        text: ed.v("connection", "zone", "")
        onAccepted: t => ed.put("connection", "zone", t.trim() === "" ? null : t.trim())
    }

    // ---- Wi-Fi ---------------------------------------------------------
    ColumnLayout {
        visible: ed.type === "802-11-wireless"
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Wi-Fi") }
        TextCard {
            iconName: "network-wireless"
            title: i18n("Network name (SSID)")
            text: ed.v("802-11-wireless", "ssid", "")
            onAccepted: t => { if (t !== "") ed.put("802-11-wireless", "ssid", t); }
        }
        ComboCard {
            iconName: "network-wireless-hotspot"
            title: i18n("Mode")
            model: [
                { value: "infrastructure", text: i18n("Join a network") },
                { value: "ap", text: i18n("Hotspot (access point)") },
                { value: "adhoc", text: i18n("Ad-hoc") }
            ]
            value: ed.v("802-11-wireless", "mode", "infrastructure")
            onActivated: val => ed.put("802-11-wireless", "mode", val)
        }
        ExpanderCard {
            iconName: "network-wireless-symbolic"
            title: i18n("Band and channel")
            subtitle: { const b = ed.v("802-11-wireless", "band", ""); return b === "a" ? i18n("5 GHz") : b === "bg" ? i18n("2.4 GHz") : i18n("Automatic"); }
            ComboCard {
                title: i18n("Band")
                model: [
                    { value: "", text: i18n("Automatic") },
                    { value: "a", text: i18n("5 GHz") },
                    { value: "bg", text: i18n("2.4 GHz") }
                ]
                value: ed.v("802-11-wireless", "band", "")
                onActivated: val => ed.apply({ "802-11-wireless": val === "" ? { band: null, channel: null } : { band: val } })
            }
            SpinCard {
                enabled: ed.v("802-11-wireless", "band", "") !== ""
                title: i18n("Channel")
                subtitle: i18n("0 = automatic")
                from: 0
                to: 196
                value: Number(ed.v("802-11-wireless", "channel", 0))
                onChanged: val => ed.put("802-11-wireless", "channel", val)
            }
        }
        SwitchCard {
            iconName: "view-hidden"
            title: i18n("Hidden network")
            subtitle: i18n("The network does not announce its name")
            isOn: ed.v("802-11-wireless", "hidden", false) === true
            onSwitched: on => ed.put("802-11-wireless", "hidden", on)
        }
        ExpanderCard {
            iconName: "network-card"
            title: i18n("Hardware")
            subtitle: i18n("Access point, device, address, MTU")
            TextCard {
                title: i18n("Only this access point (BSSID)")
                placeholder: "AA:BB:CC:DD:EE:FF"
                text: ed.v("802-11-wireless", "bssid", "")
                onAccepted: t => { if (t === "" || ed.isMac(t)) ed.put("802-11-wireless", "bssid", t === "" ? null : t); else ed.reject(i18n("“%1” is not a hardware address like AA:BB:CC:DD:EE:FF.", t)); }
            }
            ComboCard {
                title: i18n("Device")
                model: ed.deviceMacs(2, ed.v("802-11-wireless", "mac-address", ""))
                value: ed.v("802-11-wireless", "mac-address", "")
                comboWidth: Kirigami.Units.gridUnit * 14
                onActivated: val => ed.put("802-11-wireless", "mac-address", val === "" ? null : val)
            }
            ComboCard {
                id: wifiCloned
                title: i18n("Address shown to the network")
                readonly property string current: ed.v("802-11-wireless", "assigned-mac-address", "")
                model: ed.clonedModes
                value: ed.isMac(current) ? "custom" : current
                onActivated: val => ed.put("802-11-wireless", "assigned-mac-address", val === "" ? null : val === "custom" ? "02:00:00:00:00:01" : val)
            }
            TextCard {
                visible: ed.isMac(wifiCloned.current)
                title: i18n("Custom address")
                text: wifiCloned.current
                onAccepted: t => { if (ed.isMac(t)) ed.put("802-11-wireless", "assigned-mac-address", t); else ed.reject(i18n("“%1” is not a hardware address like AA:BB:CC:DD:EE:FF.", t)); }
            }
            SpinCard {
                title: i18n("MTU")
                subtitle: i18n("0 = automatic")
                from: 0
                to: 10000
                value: Number(ed.v("802-11-wireless", "mtu", 0))
                onChanged: val => ed.put("802-11-wireless", "mtu", val)
            }
        }

        SectionLabel { text: i18n("Security") }
        NetSecurity { editor: ed; wifi: true }
    }

    // ---- Ethernet ------------------------------------------------------
    ColumnLayout {
        visible: ed.type === "802-3-ethernet" || ed.type === "pppoe"
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Ethernet") }
        ComboCard {
            iconName: "network-card"
            title: i18n("Device")
            model: ed.deviceMacs(1, ed.v("802-3-ethernet", "mac-address", ""))
            value: ed.v("802-3-ethernet", "mac-address", "")
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: val => ed.put("802-3-ethernet", "mac-address", val === "" ? null : val)
        }
        ComboCard {
            id: ethCloned
            iconName: "network-wired"
            title: i18n("Address shown to the network")
            readonly property string current: ed.v("802-3-ethernet", "assigned-mac-address", "")
            model: ed.clonedModes
            value: ed.isMac(current) ? "custom" : current
            onActivated: val => ed.put("802-3-ethernet", "assigned-mac-address", val === "" ? null : val === "custom" ? "02:00:00:00:00:01" : val)
        }
        TextCard {
            visible: ed.isMac(ethCloned.current)
            title: i18n("Custom address")
            text: ethCloned.current
            onAccepted: t => { if (ed.isMac(t)) ed.put("802-3-ethernet", "assigned-mac-address", t); }
        }
        SpinCard {
            iconName: "transform-scale"
            title: i18n("MTU")
            subtitle: i18n("0 = automatic")
            from: 0
            to: 10000
            value: Number(ed.v("802-3-ethernet", "mtu", 0))
            onChanged: val => ed.put("802-3-ethernet", "mtu", val)
        }
        ExpanderCard {
            iconName: "network-wired-activated"
            title: i18n("Negotiate the speed")
            subtitle: i18n("Off: a fixed speed and duplex")
            switchable: true
            isOn: ed.v("802-3-ethernet", "auto-negotiate", true) === true || Number(ed.v("802-3-ethernet", "speed", 0)) === 0
            onSwitched: on => ed.apply({ "802-3-ethernet": on ? { "auto-negotiate": true, speed: null, duplex: null } : { "auto-negotiate": false, speed: 1000, duplex: "full" } })
            ComboCard {
                title: i18n("Speed")
                model: [10, 100, 1000, 2500, 5000, 10000].map(x => ({ value: x, text: i18n("%1 Mbit/s", x) }))
                value: Number(ed.v("802-3-ethernet", "speed", 0))
                onActivated: val => ed.apply({ "802-3-ethernet": { "auto-negotiate": false, speed: val, duplex: ed.v("802-3-ethernet", "duplex", "full") } })
            }
            ComboCard {
                title: i18n("Duplex")
                model: [{ value: "full", text: i18n("Full") }, { value: "half", text: i18n("Half") }]
                value: ed.v("802-3-ethernet", "duplex", "full")
                onActivated: val => ed.put("802-3-ethernet", "duplex", val)
            }
        }
        ComboCard {
            iconName: "system-suspend"
            title: i18n("Wake on LAN")
            model: [
                { value: 1, text: i18n("Default") },
                { value: 64, text: i18n("Magic packet") },
                { value: 0, text: i18n("Off") }
            ]
            value: Number(ed.v("802-3-ethernet", "wake-on-lan", 1))
            onActivated: val => ed.put("802-3-ethernet", "wake-on-lan", val)
        }
        ColumnLayout {
            visible: ed.type === "802-3-ethernet"
            spacing: 4
            Layout.fillWidth: true
            SectionLabel { text: i18n("Security") }
            NetSecurity { editor: ed; wifi: false }
        }
    }

    // ---- DSL -------------------------------------------------------------
    ColumnLayout {
        visible: ed.type === "pppoe"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("DSL") }
        TextCard {
            iconName: "user"
            title: i18n("User name")
            text: ed.v("pppoe", "username", "")
            onAccepted: t => ed.put("pppoe", "username", t)
        }
        NetPasswordCard {
            iconName: "lock"
            title: i18n("Password")
            value: ed.v("pppoe", "password", "")
            onAccepted: t => ed.put("pppoe", "password", t)
        }
        TextCard {
            iconName: "network-server"
            title: i18n("Service")
            placeholder: i18n("Optional")
            text: ed.v("pppoe", "service", "")
            onAccepted: t => ed.put("pppoe", "service", t === "" ? null : t)
        }
        ComboCard {
            iconName: "network-card"
            title: i18n("Modem device")
            model: ed.deviceNames([1], ed.v("pppoe", "parent", ""))
            value: ed.v("pppoe", "parent", "")
            onActivated: val => ed.put("pppoe", "parent", val === "" ? null : val)
        }
    }

    // ---- Mobile broadband --------------------------------------------
    ColumnLayout {
        visible: ed.type === "gsm"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Mobile broadband") }
        TextCard {
            iconName: "network-mobile-100"
            title: i18n("Access point (APN)")
            text: ed.v("gsm", "apn", "")
            onAccepted: t => ed.put("gsm", "apn", t)
        }
        TextCard {
            iconName: "user"
            title: i18n("User name")
            text: ed.v("gsm", "username", "")
            onAccepted: t => ed.put("gsm", "username", t === "" ? null : t)
        }
        NetPasswordCard {
            iconName: "lock"
            title: i18n("Password")
            value: ed.v("gsm", "password", "")
            onAccepted: t => ed.put("gsm", "password", t === "" ? null : t)
        }
        TextCard {
            iconName: "call-start"
            title: i18n("Number")
            placeholder: "*99#"
            text: ed.v("gsm", "number", "")
            onAccepted: t => ed.put("gsm", "number", t === "" ? null : t)
        }
        TextCard {
            iconName: "network-mobile-100"
            title: i18n("Network ID")
            placeholder: i18n("Any network")
            text: ed.v("gsm", "network-id", "")
            onAccepted: t => ed.put("gsm", "network-id", t === "" ? null : t)
        }
        SwitchCard {
            iconName: "globe"
            title: i18n("Allow roaming")
            isOn: ed.v("gsm", "home-only", false) !== true
            onSwitched: on => ed.put("gsm", "home-only", !on)
        }
    }

    // ---- PPP (DSL and mobile broadband), like plasma-nm's PPP tab ------------
    ColumnLayout {
        objectName: "pppOptions"
        visible: ["pppoe", "gsm", "cdma"].indexOf(ed.type) >= 0
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("PPP") }
        ExpanderCard {
            iconName: "dialog-password"
            title: i18n("Sign-in methods")
            subtitle: i18n("The ways the other side may ask for the password")
            Repeater {
                model: [["refuse-eap", "EAP"], ["refuse-pap", "PAP"], ["refuse-chap", "CHAP"], ["refuse-mschap", "MSCHAP"], ["refuse-mschapv2", "MSCHAPv2"]]
                delegate: SwitchCard {
                    required property var modelData
                    title: modelData[1]
                    isOn: ed.v("ppp", modelData[0], false) !== true
                    onSwitched: on => ed.put("ppp", modelData[0], on ? null : true)
                }
            }
        }
        ExpanderCard {
            iconName: "document-encrypt"
            title: i18n("Use MPPE encryption")
            switchable: true
            isOn: ed.v("ppp", "require-mppe", false) === true
            onSwitched: on => ed.put("ppp", "require-mppe", on ? true : null)
            SwitchCard {
                title: i18n("Only 128-bit encryption")
                isOn: ed.v("ppp", "require-mppe-128", false) === true
                onSwitched: on => ed.put("ppp", "require-mppe-128", on ? true : null)
            }
            SwitchCard {
                title: i18n("Stateful encryption")
                isOn: ed.v("ppp", "mppe-stateful", false) === true
                onSwitched: on => ed.put("ppp", "mppe-stateful", on ? true : null)
            }
        }
        ExpanderCard {
            iconName: "package-x-generic"
            title: i18n("Compression")
            Repeater {
                model: [["nobsdcomp", i18n("BSD compression")], ["nodeflate", i18n("Deflate compression")], ["no-vj-comp", i18n("TCP header compression")]]
                delegate: SwitchCard {
                    required property var modelData
                    title: modelData[1]
                    isOn: ed.v("ppp", modelData[0], false) !== true
                    onSwitched: on => ed.put("ppp", modelData[0], on ? null : true)
                }
            }
        }
        ExpanderCard {
            iconName: "network-connect"
            title: i18n("Send PPP echo packets")
            subtitle: i18n("Notices a broken connection")
            switchable: true
            isOn: Number(ed.v("ppp", "lcp-echo-interval", 0)) > 0
            onSwitched: on => ed.apply({ ppp: on ? { "lcp-echo-interval": 30, "lcp-echo-failure": 5 } : { "lcp-echo-interval": null, "lcp-echo-failure": null } })
            SpinCard {
                title: i18n("Every")
                from: 1
                to: 3600
                suffix: " s"
                value: Number(ed.v("ppp", "lcp-echo-interval", 30))
                onChanged: val => ed.put("ppp", "lcp-echo-interval", val)
            }
            SpinCard {
                title: i18n("Give up after missed answers")
                from: 1
                to: 100
                value: Number(ed.v("ppp", "lcp-echo-failure", 5))
                onChanged: val => ed.put("ppp", "lcp-echo-failure", val)
            }
        }
    }

    // ---- VPN, WireGuard, bridge, bond, VLAN -----------------------------
    NetVpnSettings {
        visible: ed.type === "vpn" || ed.type === "wireguard"
        editor: ed
    }
    NetVirtualSettings {
        visible: ["bridge", "bond", "vlan", "team", "macsec"].indexOf(ed.type) >= 0
        editor: ed
    }

    // ---- InfiniBand --------------------------------------------------------
    ColumnLayout {
        visible: ed.type === "infiniband"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("InfiniBand") }
        ComboCard {
            iconName: "network-wired"
            title: i18n("Transport mode")
            model: [{ value: "datagram", text: i18n("Datagram") }, { value: "connected", text: i18n("Connected") }]
            value: ed.v("infiniband", "transport-mode", "datagram")
            onActivated: val => ed.put("infiniband", "transport-mode", val)
        }
        ComboCard {
            iconName: "network-card"
            title: i18n("Device")
            subtitle: i18n("Only on the device with this address")
            model: ed.deviceMacs(9, ed.v("infiniband", "mac-address", ""))
            value: ed.v("infiniband", "mac-address", "")
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: val => ed.put("infiniband", "mac-address", val === "" ? null : val)
        }
        SpinCard {
            iconName: "transform-scale"
            title: i18n("MTU")
            subtitle: i18n("0 = automatic")
            from: 0
            to: 65520
            value: Number(ed.v("infiniband", "mtu", 0))
            onChanged: val => ed.put("infiniband", "mtu", val)
        }
        ExpanderCard {
            iconName: "tag"
            title: i18n("Partition (P_Key)")
            subtitle: i18n("Creates a partition interface on a parent device")
            switchable: true
            isOn: Number(ed.v("infiniband", "p-key", -1)) >= 0
            onSwitched: on => ed.apply({ infiniband: on ? { "p-key": 32769, parent: ed.v("infiniband", "parent", "ib0") } : { "p-key": null, parent: null } })
            TextCard {
                title: i18n("P_Key")
                subtitle: i18n("Hexadecimal, for example 0x8001")
                text: "0x" + Number(ed.v("infiniband", "p-key", 32769)).toString(16)
                onAccepted: t => {
                    const n = parseInt(t.trim(), t.trim().toLowerCase().startsWith("0x") ? 16 : 10);
                    if (n >= 0 && n <= 0xffff) ed.put("infiniband", "p-key", n);
                    else ed.reject(i18n("The P_Key must be between 0x0 and 0xFFFF."));
                }
            }
            ComboCard {
                title: i18n("Parent device")
                model: ed.deviceNames([9], ed.v("infiniband", "parent", "")).filter(d => d.value !== "")
                value: ed.v("infiniband", "parent", "")
                onActivated: val => ed.put("infiniband", "parent", val)
            }
        }
    }

    // ---- IP --------------------------------------------------------------
    ColumnLayout {
        visible: ed.hasIp
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Addresses") }
        NetIpSettings { editor: ed; family: 4 }
        NetIpSettings { editor: ed; family: 6 }
    }
}
