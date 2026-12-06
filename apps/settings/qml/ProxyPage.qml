/*
    Own page "Proxy": no proxy, the system's (environment), found by
    itself, a configuration script or one entered by hand. Kept in
    kioslaverc like the KDE module; apps using KIO reload it at once.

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
    readonly property int type: Number(get("ProxyType", 0))
    // "http://host port" → [host, port]
    function split(key) {
        const v = String(get(key, "")).trim();
        const i = v.lastIndexOf(" ");
        return i > 0 ? [v.slice(0, i), v.slice(i + 1)] : [v, ""];
    }
    function setManual(key, host, port) {
        const h = host.trim();
        set(key, h === "" ? "" : h + (port.trim() !== "" ? " " + port.trim() : ""));
    }

    description: i18n("Use a proxy server for Ethernet or Wi-Fi connections. These settings apply to KDE apps and do not apply to VPN connections.")

    // like Windows: automatic set-up first, then the manual proxy; turning
    // one on turns the others off (kioslaverc knows one ProxyType)
    function toggle(kind, on) {
        if (on) set("ProxyType", kind);
        else if (type === kind) set("ProxyType", 0);
    }

    SectionLabel { first: true; text: i18n("Automatic proxy setup") }
    SwitchCard {
        iconName: "view-refresh"
        title: i18n("Detect settings automatically")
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
            model: [
                ["httpProxy", i18n("HTTP proxy")],
                ["httpsProxy", i18n("HTTPS proxy")],
                ["ftpProxy", i18n("FTP proxy")],
                ["socksProxy", i18n("SOCKS proxy")]
            ]
            delegate: SettingCard {
                id: row
                required property var modelData
                readonly property var parts: page.split(modelData[0])
                nested: true
                enabled: page.type === 1
                title: modelData[1]
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        id: hostField
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        text: row.parts[0]
                        placeholderText: i18n("Address")
                        onEditingFinished: page.setManual(row.modelData[0], text, portField.text)
                        Accessible.name: row.title
                    }
                    QQC2.TextField {
                        id: portField
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                        text: row.parts[1]
                        placeholderText: i18n("Port")
                        validator: IntValidator { bottom: 1; top: 65535 }
                        onEditingFinished: page.setManual(row.modelData[0], hostField.text, text)
                        Accessible.name: i18n("Port")
                    }
                }
            }
        }
        SettingCard {
            enabled: page.type === 1
            title: i18n("No proxy for")
            subtitle: i18n("Addresses separated by commas")
            chevron: false
            QQC2.TextField {
                width: Kirigami.Units.gridUnit * 16
                text: String(page.get("NoProxyFor", ""))
                placeholderText: "localhost, 127.0.0.1, .local"
                onEditingFinished: page.set("NoProxyFor", text.split(",").map(s => s.trim()).filter(s => s).join(","))
                Accessible.name: i18n("No proxy for")
            }
        }
    }
    SwitchCard {
        iconName: "code-context"
        title: i18n("Use the proxy of the session")
        subtitle: i18n("From the variables http_proxy, https_proxy and no_proxy")
        isOn: page.type === 4
        onSwitched: on => page.toggle(4, on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Other variable names and the complete KDE module")
        onClicked: page.moduleClicked("kcm_proxy")
    }
}
