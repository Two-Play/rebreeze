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

    SectionLabel { first: true; text: i18n("Connection") }
    ComboCard {
        iconName: "network-connect"
        title: i18n("Use a proxy")
        model: [
            { value: 0, text: i18n("No proxy") },
            { value: 4, text: i18n("As set in the system") },
            { value: 3, text: i18n("Find it by itself") },
            { value: 2, text: i18n("Configuration script") },
            { value: 1, text: i18n("Set by hand") }
        ]
        value: page.type
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => page.set("ProxyType", v)
    }
    SettingCard {
        visible: page.type === 2
        iconName: "text-x-script"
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

    Repeater {
        model: page.type === 1 ? [
            ["httpProxy", i18n("HTTP proxy"), "network-server"],
            ["httpsProxy", i18n("HTTPS proxy"), "security-high"],
            ["ftpProxy", i18n("FTP proxy"), "folder-remote"],
            ["socksProxy", i18n("SOCKS proxy"), "network-wired"]
        ] : []
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property var parts: page.split(modelData[0])
            iconName: modelData[2]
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
        visible: page.type === 1
        iconName: "list-remove"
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
    QQC2.Label {
        visible: page.type === 4
        text: i18n("The proxy comes from the variables http_proxy, https_proxy and no_proxy of the session.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Other variable names and the complete KDE module")
        onClicked: page.moduleClicked("kcm_proxy")
    }
}
