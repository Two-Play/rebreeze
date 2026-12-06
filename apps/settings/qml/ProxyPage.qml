/*
    Own page "Proxy": everything of KDE's proxy module. No proxy, found by
    itself (WPAD), a setup script (PAC), the proxy of the session
    (environment variables, with their names per protocol) or one entered
    by hand (HTTP, HTTPS, FTP, SOCKS, one for all, exceptions or only for
    the exceptions). Kept in kioslaverc like the KDE module; apps using
    KIO reload it at once.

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
    area: "network"
    title: i18n("Proxy")

    readonly property string rc: "kioslaverc"
    readonly property string grp: "Proxy Settings"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, grp, key, fallback);
    }
    function set(key, value) {
        Sys.write(rc, grp, key, value);
        Sys.emitSignal("/KIO/Scheduler", "org.kde.KIO.Scheduler", "reparseSlaveConfiguration", [""]);
    }
    // 0 none, 1 manual, 2 script, 3 found by itself, 4 environment
    readonly property int type: Number(get("ProxyType", 0))
    // "http://host port" → [host, port]
    function split(key) {
        const v = String(get(key, "")).trim();
        const i = v.lastIndexOf(" ");
        return i > 0 ? [v.slice(0, i), v.slice(i + 1)] : [v, ""];
    }
    // the protocols: [key, label, scheme added to a bare host, variables
    // the KDE module looks for, in this order]
    readonly property var protocols: [
        ["httpProxy", i18n("HTTP proxy"), "http://", ["HTTP_PROXY", "http_proxy", "HTTPPROXY", "httpproxy", "PROXY", "proxy"]],
        ["httpsProxy", i18n("HTTPS proxy"), "http://", ["HTTPS_PROXY", "https_proxy", "HTTPSPROXY", "httpsproxy", "PROXY", "proxy"]],
        ["ftpProxy", i18n("FTP proxy"), "http://", ["FTP_PROXY", "ftp_proxy", "FTPPROXY", "ftpproxy", "PROXY", "proxy"]],
        ["socksProxy", i18n("SOCKS proxy"), "socks://", ["SOCKS_PROXY", "socks_proxy", "SOCKSPROXY", "socksproxy", "PROXY", "proxy"]]
    ]
    readonly property var noProxyVars: ["NO_PROXY", "no_proxy"]

    // a host without scheme gets the usual one (like the KDE module)
    function setManual(key, host, port) {
        let h = host.trim();
        const proto = protocols.find(p => p[0] === key);
        if (h !== "" && h.indexOf("://") < 0 && proto) h = proto[2] + h;
        set(key, h === "" ? "" : h + (port.trim() !== "" ? " " + port.trim() : ""));
        if (key === "httpProxy" && sameForAll) {
            for (const k of ["httpsProxy", "ftpProxy"]) set(k, String(get("httpProxy", "")));
        }
    }
    // one proxy for HTTP, HTTPS and FTP
    readonly property bool sameForAll: {
        const h = String(get("httpProxy", ""));
        return h !== "" && h === String(get("httpsProxy", "")) && h === String(get("ftpProxy", ""));
    }
    // environment variable names are stored in the same keys as the
    // manual proxies; one kind must not be read as the other
    function isVarName(v) { return /^[A-Za-z_][A-Za-z0-9_]*$/.test(String(v)); }
    function env(name) { return name === "" ? "" : Sys.run("printenv", [name]).trim(); }
    function detectVars() {
        for (const p of protocols) set(p[0], p[3].find(n => env(n) !== "") || p[3][0]);
        set("NoProxyFor", noProxyVars.find(n => env(n) !== "") || noProxyVars[0]);
    }

    description: i18n("Use a proxy server for Ethernet or Wi-Fi connections. These settings apply to KDE apps and do not apply to VPN connections.")

    // like Windows: automatic set-up first, then the manual proxy; turning
    // one on turns the others off (kioslaverc knows one ProxyType)
    function toggle(kind, on) {
        if (!on) {
            if (type === kind) set("ProxyType", 0);
            return;
        }
        const keys = protocols.map(p => p[0]).concat(["NoProxyFor"]);
        if (kind === 4) {
            if (!keys.every(k => isVarName(get(k, "")))) detectVars();
        } else if (kind === 1 && type === 4) {
            for (const k of keys)
                if (isVarName(get(k, ""))) set(k, "");
        }
        set("ProxyType", kind);
    }

    SectionLabel { first: true; text: i18n("Automatic proxy setup") }
    SwitchCard {
        iconName: "view-refresh"
        title: i18n("Detect settings automatically")
        subtitle: i18n("Looks for a setup script on the network (WPAD)")
        isOn: page.type === 3
        onSwitched: on => page.toggle(3, on)
    }
    ExpanderCard {
        iconName: "text-x-script"
        title: i18n("Use a setup script")
        subtitle: page.type === 2 ? String(page.get("Proxy Config Script", "")) : i18n("Off")
        expanded: page.type === 2
        switchable: true
        isOn: page.type === 2
        onSwitched: on => page.toggle(2, on)
        SettingCard {
            title: i18n("Script address")
            chevron: false
            QQC2.TextField {
                width: Kirigami.Units.gridUnit * 16
                text: String(page.get("Proxy Config Script", ""))
                placeholderText: "http://wpad.example/proxy.pac"
                onEditingFinished: page.set("Proxy Config Script", text.trim())
                Accessible.name: i18n("Script address")
            }
        }
    }

    SectionLabel { text: i18n("Manual proxy setup") }
    ExpanderCard {
        iconName: "network-connect"
        title: i18n("Use a proxy server")
        subtitle: page.type === 1 ? (page.split("httpProxy")[0] || i18n("On")) : i18n("Off")
        expanded: page.type === 1
        switchable: true
        isOn: page.type === 1
        onSwitched: on => page.toggle(1, on)
        Repeater {
            model: page.protocols
            delegate: SettingCard {
                id: row
                required property var modelData
                required property int index
                readonly property var parts: page.type === 1 ? page.split(modelData[0]) : ["", ""]
                nested: true
                enabled: page.type === 1 && (index === 0 || index === 3 || !page.sameForAll)
                title: modelData[1]
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        id: hostField
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        text: row.parts[0]
                        placeholderText: i18n("Address")
                        onEditingFinished: if (text !== row.parts[0]) page.setManual(row.modelData[0], text, portField.text)
                        Accessible.name: row.title
                    }
                    QQC2.TextField {
                        id: portField
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                        text: row.parts[1]
                        placeholderText: i18n("Port")
                        validator: IntValidator { bottom: 1; top: 65535 }
                        onEditingFinished: if (text !== row.parts[1]) page.setManual(row.modelData[0], hostField.text, text)
                        Accessible.name: i18n("Port")
                    }
                }
            }
        }
        SwitchCard {
            enabled: page.type === 1
            title: i18n("Use the HTTP proxy for all protocols")
            subtitle: i18n("Also for HTTPS and FTP")
            isOn: page.sameForAll
            onSwitched: on => {
                const h = String(page.get("httpProxy", ""));
                for (const k of ["httpsProxy", "ftpProxy"]) page.set(k, on ? h : "");
            }
        }
        SettingCard {
            enabled: page.type === 1
            title: i18n("Exceptions")
            subtitle: i18n("Addresses separated by commas")
            chevron: false
            QQC2.TextField {
                width: Kirigami.Units.gridUnit * 16
                text: page.type === 1 ? String(page.get("NoProxyFor", "")) : ""
                placeholderText: "localhost, 127.0.0.1, .local"
                onEditingFinished: page.set("NoProxyFor", text.split(",").map(s => s.trim()).filter(s => s).join(","))
                Accessible.name: i18n("Exceptions")
            }
        }
        SwitchCard {
            enabled: page.type === 1
            title: i18n("Use the proxy only for the exceptions")
            subtitle: i18n("Turns the list around: only these addresses go through the proxy")
            isOn: page.get("ReversedException", false) === true
            onSwitched: on => page.set("ReversedException", on)
        }
    }

    SectionLabel { text: i18n("Proxy of the session") }
    ExpanderCard {
        iconName: "code-context"
        title: i18n("Use the proxy of the session")
        subtitle: i18n("From environment variables like http_proxy and no_proxy")
        expanded: page.type === 4
        switchable: true
        isOn: page.type === 4
        onSwitched: on => page.toggle(4, on)
        Repeater {
            model: page.protocols.concat([["NoProxyFor", i18n("Exceptions"), "", page.noProxyVars]])
            delegate: SettingCard {
                id: varRow
                required property var modelData
                readonly property string name: page.type === 4 ? String(page.get(modelData[0], "")) : ""
                nested: true
                enabled: page.type === 4
                title: modelData[1]
                subtitle: name === "" ? "" : (page.env(name) !== "" ? i18n("Now: %1", page.env(name)) : i18n("Not set in this session"))
                chevron: false
                QQC2.TextField {
                    width: Kirigami.Units.gridUnit * 10
                    text: varRow.name
                    placeholderText: varRow.modelData[3][0]
                    onEditingFinished: if (text !== varRow.name) page.set(varRow.modelData[0], text.trim())
                    Accessible.name: i18n("Variable for %1", varRow.title)
                }
            }
        }
        SettingCard {
            enabled: page.type === 4
            title: i18n("Find the variables")
            subtitle: i18n("Picks the variables that are set in this session")
            chevron: false
            QQC2.Button {
                text: i18n("Detect")
                icon.name: "edit-find"
                onClicked: page.detectVars()
            }
        }
    }
}
