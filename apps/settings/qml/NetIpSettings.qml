/*
    IPv4 or IPv6 of a connection in the network editor: how the address
    is got, fixed addresses with gateway, DNS servers and search domains,
    own routes and the finer switches (only for its own network, required,
    DHCP client ID, IPv6 privacy).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ExpanderCard {
    id: ip
    property var editor
    property int family: 4
    readonly property string g: family === 4 ? "ipv4" : "ipv6"
    function v(key, fallback) { return editor.v(g, key, fallback); }
    function put(key, value) { editor.put(g, key, value); }

    // "Manual" is chosen before the first address exists: NetworkManager
    // refuses it without one, so it is only held here until then
    property bool wantManual: false
    readonly property string method: wantManual ? "manual" : v("method", "auto")
    readonly property var methods: family === 4 ? [
        { value: "auto", text: i18n("Automatic (DHCP)") },
        { value: "manual", text: i18n("Manual") },
        { value: "link-local", text: i18n("Link-local only") },
        { value: "shared", text: i18n("Share this computer's connection") },
        { value: "disabled", text: i18n("Off") }
    ] : [
        { value: "auto", text: i18n("Automatic") },
        { value: "dhcp", text: i18n("Automatic, addresses only (DHCPv6)") },
        { value: "manual", text: i18n("Manual") },
        { value: "link-local", text: i18n("Link-local only") },
        { value: "shared", text: i18n("Share this computer's connection") },
        { value: "ignore", text: i18n("Ignore") },
        { value: "disabled", text: i18n("Off") }
    ]
    readonly property bool on: method !== "disabled" && method !== "ignore"
    readonly property bool automatic: method === "auto" || method === "dhcp"
    readonly property var addresses: Array.from(v("address-data", []) || []).filter(a => a && a.address !== undefined)
    readonly property var routes: v("route-data", [])

    // "192.168.1.5/24" → {address, prefix}
    function parseAddress(text) {
        const m = String(text).trim().match(/^([0-9A-Fa-f.:]+)(?:\/(\d+))?$/);
        if (!m) return null;
        const max = family === 4 ? 32 : 128;
        const prefix = m[2] !== undefined ? Number(m[2]) : (family === 4 ? 24 : 64);
        if (prefix > max || (family === 4 && !/^\d+\.\d+\.\d+\.\d+$/.test(m[1])) || (family === 6 && m[1].indexOf(":") < 0)) return null;
        return { address: m[1], prefix: prefix };
    }
    function listText(list) { return (list || []).join(", "); }
    function splitList(text) { return text.split(/[,\s]+/).map(t => t.trim()).filter(t => t !== ""); }

    iconName: "network-server"
    title: family === 4 ? i18n("IPv4") : i18n("IPv6")
    subtitle: {
        const m = methods.find(x => x.value === method);
        const a = addresses.map(x => x.address + "/" + x.prefix);
        return (m ? m.text : method) + (a.length > 0 ? " · " + a.join(", ") : "");
    }

    ComboCard {
        title: i18n("Address")
        comboWidth: Kirigami.Units.gridUnit * 15
        model: ip.methods
        value: ip.method
        onActivated: val => {
            if (val === "manual" && ip.addresses.length === 0) { ip.wantManual = true; return; }
            ip.wantManual = false;
            const c = { method: val };
            // a fixed address is needed for "manual"; keep what there is
            if (val !== "manual" && val !== "auto" && val !== "dhcp") { c["address-data"] = []; c.gateway = null; }
            const ch = {};
            ch[ip.g] = c;
            ip.editor.apply(ch);
        }
    }
    QQC2.Label {
        visible: ip.method === "manual" && ip.addresses.length === 0
        text: i18n("Add at least one address.")
        color: Style.negative
        Layout.leftMargin: Kirigami.Units.gridUnit * 2
    }

    // ---- Fixed addresses ---------------------------------------------------
    Repeater {
        model: ip.on && ip.method !== "link-local" && ip.method !== "shared" ? ip.addresses : []
        delegate: SettingCard {
            id: addrRow
            required property var modelData
            required property int index
            nested: true
            title: index === 0 ? i18n("Fixed address") : i18n("Another address")
            subtitle: ip.automatic ? i18n("In addition to the automatic one") : ""
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                    text: addrRow.modelData.address + "/" + addrRow.modelData.prefix
                    placeholderText: ip.family === 4 ? "192.168.1.10/24" : "fd00::10/64"
                    color: ip.parseAddress(text) ? Kirigami.Theme.textColor : Style.negative
                    onEditingFinished: {
                        const a = ip.parseAddress(text);
                        if (!a || (a.address === addrRow.modelData.address && a.prefix === addrRow.modelData.prefix)) return;
                        const list = ip.addresses.slice();
                        list[addrRow.index] = a;
                        ip.put("address-data", list);
                    }
                    Accessible.name: addrRow.title
                }
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    onClicked: {
                        const list = ip.addresses.slice();
                        list.splice(addrRow.index, 1);
                        ip.put("address-data", list);
                    }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        visible: ip.on && ip.method !== "link-local" && ip.method !== "shared"
        title: i18n("Add an address")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.TextField {
                id: newAddress
                Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                placeholderText: ip.family === 4 ? "192.168.1.10/24" : "fd00::10/64"
                onAccepted: addButton.clicked()
                Accessible.name: i18n("Add an address")
            }
            QQC2.Button {
                id: addButton
                icon.name: "list-add"
                text: i18n("Add")
                enabled: ip.parseAddress(newAddress.text) !== null
                onClicked: {
                    // Enter in the field comes here also with a wrong address
                    const a = ip.parseAddress(newAddress.text);
                    if (!a) return;
                    const c = {};
                    c["address-data"] = ip.addresses.concat([a]);
                    if (ip.wantManual || (ip.method !== "manual" && !ip.automatic)) c.method = "manual";
                    const ch = {};
                    ch[ip.g] = c;
                    ip.wantManual = false;
                    ip.editor.apply(ch);
                    newAddress.text = "";
                }
            }
        }
    }
    TextCard {
        visible: ip.on && (ip.method === "manual" || ip.addresses.length > 0)
        title: i18n("Gateway")
        placeholder: ip.family === 4 ? "192.168.1.1" : "fe80::1"
        text: ip.v("gateway", "")
        onAccepted: t => ip.put("gateway", t.trim() === "" ? null : t.trim())
    }

    // ---- DNS -------------------------------------------------------------
    SwitchCard {
        visible: ip.automatic
        title: i18n("Automatic DNS servers")
        subtitle: i18n("Off: only the servers below")
        isOn: ip.v("ignore-auto-dns", false) !== true
        onSwitched: on => ip.put("ignore-auto-dns", !on)
    }
    TextCard {
        visible: ip.on
        title: i18n("DNS servers")
        subtitle: i18n("Separated by commas")
        placeholder: ip.family === 4 ? "1.1.1.1, 9.9.9.9" : "2606:4700:4700::1111"
        text: ip.listText(ip.v("dns-data", []))
        onAccepted: t => ip.put("dns-data", ip.splitList(t))
    }
    TextCard {
        visible: ip.on
        title: i18n("Search domains")
        subtitle: i18n("Separated by commas")
        placeholder: "example.lan"
        text: ip.listText(ip.v("dns-search", []))
        onAccepted: t => ip.put("dns-search", ip.splitList(t))
    }

    // ---- Routes ----------------------------------------------------------
    SwitchCard {
        visible: ip.automatic
        title: i18n("Automatic routes")
        isOn: ip.v("ignore-auto-routes", false) !== true
        onSwitched: on => ip.put("ignore-auto-routes", !on)
    }
    Repeater {
        model: ip.on ? ip.routes : []
        delegate: SettingCard {
            id: routeRow
            required property var modelData
            required property int index
            nested: true
            title: i18n("Route")
            chevron: false
            function change(key, value) {
                const list = ip.routes.slice();
                const r = Object.assign({}, list[routeRow.index]);
                if (value === "" || value === null) delete r[key];
                else r[key] = value;
                list[routeRow.index] = r;
                ip.put("route-data", list);
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    text: routeRow.modelData.dest + "/" + routeRow.modelData.prefix
                    placeholderText: i18n("Network")
                    onEditingFinished: {
                        const a = ip.parseAddress(text);
                        if (!a) return;
                        const list = ip.routes.slice();
                        list[routeRow.index] = Object.assign({}, list[routeRow.index], { dest: a.address, prefix: a.prefix });
                        ip.put("route-data", list);
                    }
                    Accessible.name: i18n("Network")
                }
                QQC2.TextField {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                    text: routeRow.modelData["next-hop"] || ""
                    placeholderText: i18n("Via")
                    onEditingFinished: routeRow.change("next-hop", text.trim())
                    Accessible.name: i18n("Via")
                }
                QQC2.TextField {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                    text: routeRow.modelData.metric !== undefined ? String(routeRow.modelData.metric) : ""
                    placeholderText: i18n("Metric")
                    validator: IntValidator { bottom: 0 }
                    onEditingFinished: routeRow.change("metric", text === "" ? null : Number(text))
                    Accessible.name: i18n("Metric")
                }
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    onClicked: {
                        const list = ip.routes.slice();
                        list.splice(routeRow.index, 1);
                        ip.put("route-data", list);
                    }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        visible: ip.on
        title: i18n("Add a route")
        subtitle: i18n("Network/prefix, then the gateway")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.TextField {
                id: routeDest
                Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                placeholderText: ip.family === 4 ? "10.0.0.0/8" : "fd00::/8"
                Accessible.name: i18n("Network")
            }
            QQC2.TextField {
                id: routeVia
                Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                placeholderText: i18n("Via")
                Accessible.name: i18n("Via")
            }
            QQC2.Button {
                icon.name: "list-add"
                text: i18n("Add")
                enabled: ip.parseAddress(routeDest.text) !== null
                onClicked: {
                    const a = ip.parseAddress(routeDest.text);
                    const r = { dest: a.address, prefix: a.prefix };
                    if (routeVia.text.trim() !== "") r["next-hop"] = routeVia.text.trim();
                    ip.put("route-data", ip.routes.concat([r]));
                    routeDest.text = "";
                    routeVia.text = "";
                }
            }
        }
    }
    SwitchCard {
        visible: ip.on
        title: i18n("Only for its own network")
        subtitle: i18n("Never the default route to the internet")
        isOn: ip.v("never-default", false) === true
        onSwitched: on => ip.put("never-default", on)
    }
    SwitchCard {
        visible: ip.on
        title: ip.family === 4 ? i18n("IPv4 is required") : i18n("IPv6 is required")
        subtitle: i18n("The connection fails without it")
        isOn: ip.v("may-fail", true) === false
        onSwitched: on => ip.put("may-fail", !on)
    }
    TextCard {
        visible: ip.family === 4 && ip.automatic
        title: i18n("DHCP client ID")
        placeholder: i18n("Default")
        text: ip.v("dhcp-client-id", "")
        onAccepted: t => ip.put("dhcp-client-id", t.trim() === "" ? null : t.trim())
    }
    TextCard {
        visible: ip.automatic
        title: i18n("Host name sent to DHCP")
        placeholder: i18n("This computer's name")
        text: ip.v("dhcp-hostname", "")
        onAccepted: t => ip.put("dhcp-hostname", t.trim() === "" ? null : t.trim())
    }
    ComboCard {
        visible: ip.family === 6 && ip.on
        title: i18n("Privacy extensions")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: [
            { value: -1, text: i18n("Default") },
            { value: 0, text: i18n("Off") },
            { value: 1, text: i18n("On, prefer the fixed address") },
            { value: 2, text: i18n("On, prefer temporary addresses") }
        ]
        value: Number(ip.v("ip6-privacy", -1))
        onActivated: val => ip.put("ip6-privacy", val)
    }
    ComboCard {
        visible: ip.family === 6 && ip.on
        title: i18n("Address generation")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: [
            { value: 3, text: i18n("Default") },
            { value: 1, text: i18n("Stable privacy") },
            { value: 0, text: i18n("From the hardware address (EUI-64)") }
        ]
        value: { const m = Number(ip.v("addr-gen-mode", 3)); return m === 2 ? 3 : m; }
        onActivated: val => ip.put("addr-gen-mode", val)
    }
}
