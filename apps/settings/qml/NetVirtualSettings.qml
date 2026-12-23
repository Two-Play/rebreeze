/*
    Bridge, bond, team, VLAN and MACsec settings in the network editor,
    with the connections of the devices that are part of a bridge, bond
    or team (its "ports": own connections whose controller is this one).
    A team is configured with teamd's JSON text, like plasma-nm (edit or
    import a file), plus a choice of the runner written into it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: virt
    property var editor
    spacing: 4
    Layout.fillWidth: true

    readonly property string type: editor.type
    readonly property string iface: editor.v("connection", "interface-name", "")
    readonly property var bondOptions: editor.v("bond", "options", ({}))
    readonly property var ports: {
        NetConnections.revision;
        return NetConnections.list.filter(c => c.master !== "" && (c.master === virt.editor.uuid || c.master === virt.iface));
    }
    function setBond(key, value) {
        const o = Object.assign({}, bondOptions);
        if (value === "" || value === null) delete o[key];
        else o[key] = String(value);
        editor.put("bond", "options", o);
    }

    // ---- Bridge ------------------------------------------------------------
    ColumnLayout {
        visible: virt.type === "bridge"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Bridge") }
        ExpanderCard {
            iconName: "network-wired"
            title: i18n("Spanning tree (STP)")
            subtitle: i18n("Prevents loops between bridges")
            switchable: true
            isOn: virt.editor.v("bridge", "stp", true) === true
            onSwitched: on => virt.editor.put("bridge", "stp", on)
            SpinCard {
                title: i18n("Priority")
                from: 0
                to: 65535
                value: Number(virt.editor.v("bridge", "priority", 32768))
                onChanged: val => virt.editor.put("bridge", "priority", val)
            }
            SpinCard {
                title: i18n("Forward delay")
                suffix: " s"
                from: 2
                to: 30
                value: Number(virt.editor.v("bridge", "forward-delay", 15))
                onChanged: val => virt.editor.put("bridge", "forward-delay", val)
            }
            SpinCard {
                title: i18n("Hello time")
                suffix: " s"
                from: 1
                to: 10
                value: Number(virt.editor.v("bridge", "hello-time", 2))
                onChanged: val => virt.editor.put("bridge", "hello-time", val)
            }
            SpinCard {
                title: i18n("Maximum message age")
                suffix: " s"
                from: 6
                to: 40
                value: Number(virt.editor.v("bridge", "max-age", 20))
                onChanged: val => virt.editor.put("bridge", "max-age", val)
            }
        }
        SpinCard {
            iconName: "chronometer"
            title: i18n("Ageing time")
            subtitle: i18n("How long learned addresses are kept")
            suffix: " s"
            from: 0
            to: 1000000
            value: Number(virt.editor.v("bridge", "ageing-time", 300))
            onChanged: val => virt.editor.put("bridge", "ageing-time", val)
        }
    }

    // ---- Bond --------------------------------------------------------------
    ColumnLayout {
        visible: virt.type === "bond"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Bond") }
        ComboCard {
            iconName: "network-wired"
            title: i18n("Mode")
            comboWidth: Kirigami.Units.gridUnit * 14
            model: [
                { value: "balance-rr", text: i18n("Round-robin") },
                { value: "active-backup", text: i18n("Active backup") },
                { value: "balance-xor", text: i18n("XOR") },
                { value: "broadcast", text: i18n("Broadcast") },
                { value: "802.3ad", text: i18n("802.3ad (LACP)") },
                { value: "balance-tlb", text: i18n("Adaptive transmit load balancing") },
                { value: "balance-alb", text: i18n("Adaptive load balancing") }
            ]
            value: virt.bondOptions.mode || "balance-rr"
            onActivated: val => virt.setBond("mode", val)
        }
        TextCard {
            visible: virt.bondOptions.mode === "active-backup"
            iconName: "network-card"
            title: i18n("Primary device")
            placeholder: "eth0"
            text: virt.bondOptions.primary || ""
            onAccepted: t => virt.setBond("primary", t.trim())
        }
        ComboCard {
            iconName: "view-refresh"
            title: i18n("Link monitoring")
            model: [{ value: "mii", text: i18n("MII") }, { value: "arp", text: i18n("ARP") }]
            value: virt.bondOptions.arp_interval !== undefined && Number(virt.bondOptions.arp_interval) > 0 ? "arp" : "mii"
            onActivated: val => {
                const o = Object.assign({}, virt.bondOptions);
                if (val === "arp") { delete o.miimon; o.arp_interval = "100"; }
                else { delete o.arp_interval; delete o.arp_ip_target; o.miimon = "100"; }
                virt.editor.put("bond", "options", o);
            }
        }
        SpinCard {
            iconName: "chronometer"
            title: i18n("Monitoring interval")
            suffix: " ms"
            from: 0
            to: 100000
            readonly property bool arp: virt.bondOptions.arp_interval !== undefined && Number(virt.bondOptions.arp_interval) > 0
            value: Number(arp ? virt.bondOptions.arp_interval : (virt.bondOptions.miimon || 100))
            onChanged: val => virt.setBond(arp ? "arp_interval" : "miimon", val)
        }
        TextCard {
            visible: virt.bondOptions.arp_interval !== undefined && Number(virt.bondOptions.arp_interval) > 0
            iconName: "network-server"
            title: i18n("ARP targets")
            subtitle: i18n("Separated by commas")
            text: virt.bondOptions.arp_ip_target || ""
            onAccepted: t => virt.setBond("arp_ip_target", t.split(/[,\s]+/).filter(x => x).join(","))
        }
        ComboCard {
            visible: virt.bondOptions.mode === "802.3ad"
            iconName: "chronometer"
            title: i18n("LACP rate")
            model: [{ value: "slow", text: i18n("Slow") }, { value: "fast", text: i18n("Fast") }]
            value: virt.bondOptions.lacp_rate === "1" || virt.bondOptions.lacp_rate === "fast" ? "fast" : "slow"
            onActivated: val => virt.setBond("lacp_rate", val)
        }
    }

    // ---- Team --------------------------------------------------------------
    ColumnLayout {
        visible: virt.type === "team"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Team") }
        readonly property string config: virt.editor.v("team", "config", "")
        readonly property var parsed: { try { return config.trim() === "" ? ({}) : JSON.parse(config); } catch (e) { return null; } }
        ComboCard {
            id: teamRunner
            enabled: parent.parsed !== null
            iconName: "network-wired"
            title: i18n("Runner")
            subtitle: parent.parsed === null ? i18n("The configuration is not valid JSON") : ""
            comboWidth: Kirigami.Units.gridUnit * 14
            model: [
                { value: "roundrobin", text: i18n("Round-robin") },
                { value: "activebackup", text: i18n("Active backup") },
                { value: "loadbalance", text: i18n("Load balancing") },
                { value: "broadcast", text: i18n("Broadcast") },
                { value: "random", text: i18n("Random") },
                { value: "lacp", text: i18n("802.3ad (LACP)") }
            ]
            value: parent.parsed && parent.parsed.runner && parent.parsed.runner.name ? parent.parsed.runner.name : "roundrobin"
            onActivated: val => {
                const c = Object.assign({}, parent.parsed || {});
                c.runner = Object.assign({}, c.runner || {}, { name: val });
                virt.editor.put("team", "config", JSON.stringify(c, null, 4));
            }
        }
        ComboCard {
            enabled: parent.parsed !== null
            iconName: "view-refresh"
            title: i18n("Link monitoring")
            model: [
                { value: "ethtool", text: i18n("Link state (ethtool)") },
                { value: "arp_ping", text: i18n("ARP ping") },
                { value: "nsna_ping", text: i18n("IPv6 neighbour ping") }
            ]
            value: parent.parsed && parent.parsed.link_watch && parent.parsed.link_watch.name ? parent.parsed.link_watch.name : "ethtool"
            onActivated: val => {
                const c = Object.assign({}, parent.parsed || {});
                c.link_watch = Object.assign({}, c.link_watch || {}, { name: val });
                virt.editor.put("team", "config", JSON.stringify(c, null, 4));
            }
        }
        ExpanderCard {
            id: teamJson
            iconName: "text-x-script"
            title: i18n("Configuration (JSON)")
            subtitle: i18n("teamd's configuration; see the teamd.conf manual")
            Card {
                padding: Kirigami.Units.smallSpacing
                QQC2.TextArea {
                    id: teamText
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 8
                    font.family: "monospace"
                    wrapMode: TextEdit.Wrap
                    text: virt.editor.v("team", "config", "")
                    Accessible.name: teamJson.title
                }
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Label {
                        Layout.fillWidth: true
                        readonly property bool valid: { try { if (teamText.text.trim() !== "") JSON.parse(teamText.text); return true; } catch (e) { return false; } }
                        text: valid ? "" : i18n("Not valid JSON")
                        color: Style.negative
                    }
                    QQC2.Button {
                        text: i18n("Import…")
                        icon.name: "document-import"
                        onClicked: teamFile.open()
                    }
                    QQC2.Button {
                        text: i18n("Save")
                        icon.name: "document-save"
                        enabled: teamText.text !== virt.editor.v("team", "config", "")
                        onClicked: {
                            try { if (teamText.text.trim() !== "") JSON.parse(teamText.text); } catch (e) { return; }
                            virt.editor.put("team", "config", teamText.text.trim() === "" ? null : teamText.text);
                        }
                    }
                }
            }
        }
        FileDialog {
            id: teamFile
            title: i18n("Import a team configuration")
            nameFilters: [i18n("JSON files (*.json *.conf)"), i18n("All files (*)")]
            onAccepted: teamText.text = Sys.readFile(Nav.localPath(selectedFile))
        }
    }

    // ---- MACsec ------------------------------------------------------------
    ColumnLayout {
        visible: virt.type === "macsec"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("MACsec") }
        readonly property bool eap: Number(virt.editor.v("macsec", "mode", 0)) === 1
        ComboCard {
            iconName: "network-card"
            title: i18n("Parent device")
            model: virt.editor.deviceNames([1, 10, 13, 15], virt.editor.v("macsec", "parent", "")).filter(d => d.value !== "")
            value: virt.editor.v("macsec", "parent", "")
            onActivated: val => virt.editor.put("macsec", "parent", val)
        }
        ComboCard {
            iconName: "security-high"
            title: i18n("Mode")
            model: [{ value: 0, text: i18n("Pre-shared key (PSK)") }, { value: 1, text: i18n("802.1X sign-in (EAP)") }]
            value: Number(virt.editor.v("macsec", "mode", 0))
            onActivated: val => {
                const c = { macsec: { mode: val } };
                if (val === 1 && !virt.editor.has("802-1x")) c["802-1x"] = { eap: ["peap"], "phase2-auth": "mschapv2" };
                if (val === 0) c["802-1x"] = null;
                virt.editor.apply(c);
            }
        }
        NetPasswordCard {
            visible: !parent.eap
            iconName: "lock"
            title: i18n("Connectivity association key (CAK)")
            subtitle: value !== "" && !/^[0-9A-Fa-f]{32}$/.test(value) ? i18n("32 hexadecimal digits") : ""
            value: virt.editor.v("macsec", "mka-cak", "")
            onAccepted: t => { if (/^[0-9A-Fa-f]{32}$/.test(t)) virt.editor.put("macsec", "mka-cak", t); else virt.editor.reject(i18n("The key needs 32 hexadecimal digits.")); }
        }
        ComboCard {
            visible: !parent.eap
            iconName: "document-encrypt"
            title: i18n("Keep the key")
            model: [
                { value: 0, text: i18n("For all users") },
                { value: 1, text: i18n("Only for me") },
                { value: 2, text: i18n("Ask every time") }
            ]
            value: Number(virt.editor.v("macsec", "mka-cak-flags", 0))
            onActivated: val => virt.editor.put("macsec", "mka-cak-flags", val)
        }
        TextCard {
            visible: !parent.eap
            iconName: "tag"
            title: i18n("Connectivity association key name (CKN)")
            subtitle: i18n("2 to 64 hexadecimal digits, an even number")
            text: virt.editor.v("macsec", "mka-ckn", "")
            onAccepted: t => { if (/^([0-9A-Fa-f]{2}){1,32}$/.test(t.trim())) virt.editor.put("macsec", "mka-ckn", t.trim()); else virt.editor.reject(i18n("The key name needs 2 to 64 hexadecimal digits, an even number.")); }
        }
        SpinCard {
            iconName: "network-connect"
            title: i18n("Port")
            from: 1
            to: 65534
            value: Number(virt.editor.v("macsec", "port", 1))
            onChanged: val => virt.editor.put("macsec", "port", val)
        }
        ComboCard {
            iconName: "dialog-ok"
            title: i18n("Check received frames")
            model: [
                { value: 0, text: i18n("Off") },
                { value: 1, text: i18n("Check, keep invalid ones") },
                { value: 2, text: i18n("Strict, drop invalid ones") }
            ]
            value: Number(virt.editor.v("macsec", "validation", 2))
            onActivated: val => virt.editor.put("macsec", "validation", val)
        }
        SwitchCard {
            iconName: "document-encrypt"
            title: i18n("Encrypt")
            subtitle: i18n("Off: frames are only signed")
            isOn: virt.editor.v("macsec", "encrypt", true) === true
            onSwitched: on => virt.editor.put("macsec", "encrypt", on)
        }
        SwitchCard {
            iconName: "tag"
            title: i18n("Send the channel identifier (SCI)")
            isOn: virt.editor.v("macsec", "send-sci", true) === true
            onSwitched: on => virt.editor.put("macsec", "send-sci", on)
        }
        ComboCard {
            iconName: "cpu"
            title: i18n("Offload")
            model: [
                { value: -1, text: i18n("Default") },
                { value: 0, text: i18n("Off") },
                { value: 1, text: i18n("To the network card") },
                { value: 2, text: i18n("To the device's link layer") }
            ]
            value: Number(virt.editor.v("macsec", "offload", -1))
            onActivated: val => virt.editor.put("macsec", "offload", val)
        }
        ColumnLayout {
            visible: parent.eap
            spacing: 4
            Layout.fillWidth: true
            NetSecurity { editor: virt.editor; wifi: false }
        }
    }

    // ---- VLAN --------------------------------------------------------------
    ColumnLayout {
        visible: virt.type === "vlan"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("VLAN") }
        ComboCard {
            iconName: "network-card"
            title: i18n("Parent device")
            model: virt.editor.deviceNames([1, 2, 10, 13], virt.editor.v("vlan", "parent", "")).filter(d => d.value !== "")
            value: virt.editor.v("vlan", "parent", "")
            onActivated: val => virt.editor.put("vlan", "parent", val)
        }
        SpinCard {
            iconName: "tag"
            title: i18n("VLAN ID")
            from: 0
            to: 4094
            value: Number(virt.editor.v("vlan", "id", 0))
            onChanged: val => virt.editor.put("vlan", "id", val)
        }
        SwitchCard {
            iconName: "network-wired"
            title: i18n("Follow the parent's state")
            subtitle: i18n("The VLAN goes down when its parent does")
            isOn: (Number(virt.editor.v("vlan", "flags", 1)) & 4) !== 0
            onSwitched: on => {
                const f = Number(virt.editor.v("vlan", "flags", 1));
                virt.editor.put("vlan", "flags", on ? (f | 4) : (f & ~4));
            }
        }
    }

    // ---- Ports of a bridge or bond -------------------------------------
    ColumnLayout {
        visible: virt.type === "bridge" || virt.type === "bond" || virt.type === "team"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Devices in it") }
        QQC2.Label {
            visible: virt.ports.length === 0
            text: i18n("No device is part of it yet.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: virt.ports
            delegate: SettingCard {
                required property var modelData
                iconName: "network-wired"
                title: modelData.id
                subtitle: (modelData.iface || i18n("Any device")) + (modelData.active ? " · " + i18n("Connected") : "")
                onClicked: virt.editor.open(modelData.path)
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: virt.ask(i18n("Remove \"%1\"?", modelData.id), i18n("The connection is deleted."), () => NetConnections.remove(modelData.path))
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a device")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.ComboBox {
                    id: portDevice
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    model: NetConnections.devices.filter(d => d.type === 1).map(d => d.iface)
                    Accessible.name: i18n("Device")
                }
                QQC2.Button {
                    icon.name: "list-add"
                    text: i18n("Add")
                    enabled: portDevice.currentText !== ""
                    onClicked: {
                        const dev = portDevice.currentText;
                        NetConnections.add({
                            connection: { id: virt.editor.name + " – " + dev, type: "802-3-ethernet",
                                          "interface-name": dev, master: virt.editor.uuid, "slave-type": virt.type, autoconnect: true },
                            "802-3-ethernet": {}
                        });
                    }
                }
            }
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
