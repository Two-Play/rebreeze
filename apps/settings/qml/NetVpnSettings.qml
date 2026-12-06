/*
    VPN and WireGuard settings in the network editor. A VPN keeps its
    plugin's settings as names and values (vpn.data, passwords in
    vpn.secrets); the common ones get readable labels, all of them can be
    changed, added and removed. WireGuard: own key, port, and its peers.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ColumnLayout {
    id: vpn
    property var editor
    spacing: 4
    Layout.fillWidth: true

    readonly property bool wg: editor.type === "wireguard"
    readonly property var vpnData: editor.v("vpn", "data", ({}))
    readonly property var secrets: editor.v("vpn", "secrets", ({}))
    readonly property string service: editor.v("vpn", "service-type", "")
    readonly property var peers: editor.v("wireguard", "peers", [])

    // readable names of common plugin settings (OpenVPN, OpenConnect,
    // vpnc, PPTP, L2TP, strongSwan, libreswan)
    readonly property var labels: ({
        "remote": i18n("Server"),
        "gateway": i18n("Server"),
        "IPSec gateway": i18n("Server"),
        "address": i18n("Server"),
        "right": i18n("Server"),
        "port": i18n("Port"),
        "connection-type": i18n("Kind of sign-in"),
        "username": i18n("User name"),
        "user": i18n("User name"),
        "Xauth username": i18n("User name"),
        "ca": i18n("CA certificate"),
        "cacert": i18n("CA certificate"),
        "certificate": i18n("Certificate"),
        "cert": i18n("Your certificate"),
        "usercert": i18n("Your certificate"),
        "key": i18n("Private key"),
        "userkey": i18n("Private key"),
        "ta": i18n("TLS authentication key"),
        "ta-dir": i18n("Key direction"),
        "tls-crypt": i18n("TLS encryption key"),
        "static-key": i18n("Static key"),
        "cipher": i18n("Cipher"),
        "data-ciphers": i18n("Data ciphers"),
        "auth": i18n("HMAC authentication"),
        "proto-tcp": i18n("Use TCP"),
        "dev-type": i18n("Device type"),
        "compress": i18n("Compression"),
        "comp-lzo": i18n("LZO compression"),
        "protocol": i18n("Protocol"),
        "IPSec ID": i18n("Group name"),
        "domain": i18n("Domain"),
        "password-flags": i18n("Keep the password"),
        "cert-pass-flags": i18n("Keep the key password"),
        "password": i18n("Password"),
        "cert-pass": i18n("Key password"),
        "IPSec secret": i18n("Group password"),
        "Xauth password": i18n("Password")
    })
    function label(key) { return labels[key] || key; }
    function setData(key, value) {
        const d = Object.assign({}, vpnData);
        if (value === null) delete d[key];
        else d[key] = value;
        editor.put("vpn", "data", d);
    }
    function setSecret(key, value) {
        const d = Object.assign({}, secrets);
        if (value === null) delete d[key];
        else d[key] = value;
        editor.put("vpn", "secrets", d);
    }

    // ---- VPN -------------------------------------------------------------
    ColumnLayout {
        visible: !vpn.wg
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("VPN") }
        SettingCard {
            iconName: "network-vpn"
            title: i18n("Kind")
            subtitle: vpn.service.split(".").pop()
            chevron: false
        }
        TextCard {
            iconName: "user"
            title: i18n("User name for the VPN")
            placeholder: i18n("Optional")
            text: vpn.editor.v("vpn", "user-name", "")
            onAccepted: t => vpn.editor.put("vpn", "user-name", t === "" ? null : t)
        }
        SwitchCard {
            iconName: "view-refresh"
            title: i18n("Stay connected")
            subtitle: i18n("Reconnect when the connection drops")
            isOn: vpn.editor.v("vpn", "persistent", false) === true
            onSwitched: on => vpn.editor.put("vpn", "persistent", on)
        }
        SpinCard {
            iconName: "chronometer"
            title: i18n("Time limit for connecting")
            subtitle: i18n("0 = default")
            suffix: " s"
            from: 0
            to: 600
            value: Number(vpn.editor.v("vpn", "timeout", 0))
            onChanged: val => vpn.editor.put("vpn", "timeout", val)
        }

        ExpanderCard {
            expanded: true
            iconName: "configure"
            title: i18n("Settings of the VPN")
            subtitle: i18np("%1 setting", "%1 settings", Object.keys(vpn.vpnData).length)
            Repeater {
                model: Object.keys(vpn.vpnData).sort()
                delegate: SettingCard {
                    id: dataRow
                    required property string modelData
                    nested: true
                    title: vpn.label(modelData)
                    subtitle: vpn.labels[modelData] ? modelData : ""
                    chevron: false
                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        QQC2.TextField {
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                            text: String(vpn.vpnData[dataRow.modelData])
                            onEditingFinished: if (text !== String(vpn.vpnData[dataRow.modelData])) vpn.setData(dataRow.modelData, text)
                            Accessible.name: dataRow.title
                        }
                        QQC2.ToolButton {
                            icon.name: "list-remove"
                            onClicked: vpn.setData(dataRow.modelData, null)
                            QQC2.ToolTip.text: i18n("Remove")
                            QQC2.ToolTip.visible: hovered
                            Accessible.name: QQC2.ToolTip.text
                        }
                    }
                }
            }
            Repeater {
                model: Object.keys(vpn.secrets).sort()
                delegate: SettingCard {
                    id: secretRow
                    required property string modelData
                    nested: true
                    title: vpn.label(modelData)
                    subtitle: i18n("Password")
                    chevron: false
                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Kirigami.PasswordField {
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                            text: String(vpn.secrets[secretRow.modelData])
                            onEditingFinished: if (text !== String(vpn.secrets[secretRow.modelData])) vpn.setSecret(secretRow.modelData, text)
                            Accessible.name: secretRow.title
                        }
                        QQC2.ToolButton {
                            icon.name: "list-remove"
                            onClicked: vpn.setSecret(secretRow.modelData, null)
                            QQC2.ToolTip.text: i18n("Remove")
                            QQC2.ToolTip.visible: hovered
                            Accessible.name: QQC2.ToolTip.text
                        }
                    }
                }
            }
            SettingCard {
                title: i18n("Add a setting")
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        id: newKey
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                        placeholderText: i18n("Name")
                        Accessible.name: i18n("Name")
                    }
                    QQC2.TextField {
                        id: newValue
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                        placeholderText: i18n("Value")
                        echoMode: newSecret.checked ? TextInput.Password : TextInput.Normal
                        Accessible.name: i18n("Value")
                    }
                    QQC2.CheckBox {
                        id: newSecret
                        text: i18n("Password")
                    }
                    QQC2.Button {
                        icon.name: "list-add"
                        text: i18n("Add")
                        enabled: newKey.text.trim() !== ""
                        onClicked: {
                            if (newSecret.checked) vpn.setSecret(newKey.text.trim(), newValue.text);
                            else vpn.setData(newKey.text.trim(), newValue.text);
                            newKey.text = "";
                            newValue.text = "";
                        }
                    }
                }
            }
        }
    }

    // ---- WireGuard -------------------------------------------------------
    ColumnLayout {
        visible: vpn.wg
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("WireGuard") }
        NetPasswordCard {
            iconName: "lock"
            title: i18n("Private key")
            value: vpn.editor.v("wireguard", "private-key", "")
            onAccepted: t => vpn.editor.put("wireguard", "private-key", t.trim())
        }
        ComboCard {
            iconName: "document-save"
            title: i18n("Keep the private key")
            model: [
                { value: 0, text: i18n("For all users") },
                { value: 1, text: i18n("Only for me") },
                { value: 2, text: i18n("Ask every time") }
            ]
            value: Number(vpn.editor.v("wireguard", "private-key-flags", 0))
            onActivated: val => vpn.editor.put("wireguard", "private-key-flags", val)
        }
        SpinCard {
            iconName: "network-connect"
            title: i18n("Listening port")
            subtitle: i18n("0 = chosen by itself")
            from: 0
            to: 65535
            value: Number(vpn.editor.v("wireguard", "listen-port", 0))
            onChanged: val => vpn.editor.put("wireguard", "listen-port", val)
        }
        SpinCard {
            iconName: "tag"
            title: i18n("Firewall mark")
            subtitle: i18n("0 = none")
            from: 0
            to: 2147483647
            value: Number(vpn.editor.v("wireguard", "fwmark", 0))
            onChanged: val => vpn.editor.put("wireguard", "fwmark", val)
        }
        SpinCard {
            iconName: "transform-scale"
            title: i18n("MTU")
            subtitle: i18n("0 = automatic")
            from: 0
            to: 10000
            value: Number(vpn.editor.v("wireguard", "mtu", 0))
            onChanged: val => vpn.editor.put("wireguard", "mtu", val)
        }
        SwitchCard {
            iconName: "routeplanning"
            title: i18n("Routes from the allowed addresses")
            subtitle: i18n("Send traffic for the peers' allowed addresses through the tunnel")
            isOn: vpn.editor.v("wireguard", "peer-routes", true) === true
            onSwitched: on => vpn.editor.put("wireguard", "peer-routes", on)
        }

        SectionLabel { text: i18n("Peers") }
        Repeater {
            model: vpn.peers
            delegate: ExpanderCard {
                id: peer
                required property var modelData
                required property int index
                iconName: "network-server"
                title: modelData.endpoint || i18n("Peer %1", index + 1)
                subtitle: (modelData["allowed-ips"] || []).join(", ")
                function change(key, value) {
                    const list = vpn.peers.slice();
                    const p = Object.assign({}, list[peer.index]);
                    if (value === "" || value === null || (Array.isArray(value) && value.length === 0)) delete p[key];
                    else p[key] = value;
                    list[peer.index] = p;
                    vpn.editor.put("wireguard", "peers", list);
                }
                TextCard {
                    title: i18n("Public key")
                    text: peer.modelData["public-key"] || ""
                    onAccepted: t => { if (t.trim() !== "") peer.change("public-key", t.trim()); }
                }
                TextCard {
                    title: i18n("Endpoint")
                    placeholder: "vpn.example.org:51820"
                    text: peer.modelData.endpoint || ""
                    onAccepted: t => peer.change("endpoint", t.trim())
                }
                TextCard {
                    title: i18n("Allowed addresses")
                    subtitle: i18n("Separated by commas")
                    placeholder: "0.0.0.0/0, ::/0"
                    text: (peer.modelData["allowed-ips"] || []).join(", ")
                    onAccepted: t => peer.change("allowed-ips", t.split(/[,\s]+/).filter(x => x !== ""))
                }
                NetPasswordCard {
                    title: i18n("Pre-shared key")
                    placeholder: i18n("Optional")
                    value: peer.modelData["preshared-key"] || ""
                    onAccepted: t => peer.change("preshared-key", t.trim())
                }
                SpinCard {
                    title: i18n("Keep alive every")
                    subtitle: i18n("0 = off")
                    suffix: " s"
                    from: 0
                    to: 65535
                    value: Number(peer.modelData["persistent-keepalive"] || 0)
                    onChanged: val => peer.change("persistent-keepalive", val === 0 ? null : val)
                }
                SettingCard {
                    title: i18n("Remove this peer")
                    chevron: false
                    QQC2.Button {
                        icon.name: "edit-delete"
                        text: i18n("Remove")
                        onClicked: {
                            const list = vpn.peers.slice();
                            list.splice(peer.index, 1);
                            vpn.editor.put("wireguard", "peers", list);
                        }
                    }
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a peer")
            subtitle: i18n("Its public key")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    id: newPeer
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                    placeholderText: i18n("Public key")
                    Accessible.name: i18n("Public key")
                }
                QQC2.Button {
                    icon.name: "list-add"
                    text: i18n("Add")
                    // a WireGuard key is 32 bytes in base64
                    enabled: /^[A-Za-z0-9+\/]{42}[AEIMQUYcgkosw480]=$/.test(newPeer.text.trim())
                    onClicked: {
                        vpn.editor.put("wireguard", "peers", vpn.peers.concat([{ "public-key": newPeer.text.trim(), "allowed-ips": ["0.0.0.0/0", "::/0"] }]));
                        newPeer.text = "";
                    }
                }
            }
        }
    }
}
