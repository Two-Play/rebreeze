/*
    Own page "Remote desktop": let other computers see and control this
    desktop over RDP (KRdp). Starting, starting with the desktop, signing
    in with the own account, port and quality; krdpserverrc and the
    systemd user service like the KDE module, which keeps own users and
    their passwords.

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
    area: "system"
    title: i18n("Remote desktop")

    readonly property string rc: "krdpserverrc"
    readonly property string unit: "app-org.kde.krdpserver.service"
    property int tick: 0
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, "General", key, fallback);
    }
    readonly property bool running: { page.tick; return Sys.run("systemctl", ["--user", "is-active", unit]).trim() === "active"; }
    readonly property bool installed: Sys.hasProgram("krdpserver")
    readonly property bool canSignIn: get("SystemUserEnabled", false) === true || String(get("Users", "")) !== ""
    function systemctl(args) {
        Sys.run("systemctl", ["--user"].concat(args));
        page.tick++;
    }
    function restartIfRunning() {
        if (running) systemctl(["restart", unit]);
    }

    QQC2.Label {
        visible: !page.installed
        text: i18n("KRdp is not installed.")
        color: Style.subText
    }
    SwitchCard {
        enabled: page.installed && page.canSignIn
        iconName: "krfb"
        title: i18n("Remote desktop")
        subtitle: page.running ? i18n("On · reachable on port %1", Number(page.get("ListenPort", 3389))) : page.canSignIn ? i18n("Off") : i18n("Allow signing in first")
        isOn: page.running
        onSwitched: on => page.systemctl([on ? "start" : "stop", page.unit])
    }
    SwitchCard {
        enabled: page.installed
        iconName: "system-run"
        title: i18n("Start with the desktop")
        isOn: page.get("Autostart", false) === true
        onSwitched: on => { Sys.write(page.rc, "General", "Autostart", on); page.systemctl([on ? "enable" : "disable", page.unit]); }
    }

    SectionLabel { text: i18n("Sign in") }
    SwitchCard {
        iconName: "im-user"
        title: i18n("Sign in with your own account")
        subtitle: i18n("Your user name and password on this computer")
        isOn: page.get("SystemUserEnabled", false) === true
        onSwitched: on => { Sys.write(page.rc, "General", "SystemUserEnabled", on); page.restartIfRunning(); }
    }
    SettingCard {
        iconName: "list-add-user"
        title: i18n("Other users")
        subtitle: i18n("Extra names with their own password, in the complete KDE module")
        onClicked: page.moduleClicked("kcm_krdpserver")
    }

    SectionLabel { text: i18n("Connection") }
    SettingCard {
        iconName: "network-connect"
        title: i18n("Port")
        chevron: false
        QQC2.SpinBox {
            wheelEnabled: false
            from: 1024
            to: 65535
            editable: true
            textFromValue: (v, l) => String(v)
            valueFromText: (t, l) => Number(t)
            value: Number(page.get("ListenPort", 3389))
            onValueModified: { Sys.write(page.rc, "General", "ListenPort", value); page.restartIfRunning(); }
            Accessible.name: i18n("Port")
        }
    }
    ComboCard {
        iconName: "video-display"
        title: i18n("Picture quality")
        model: [
            { value: -1, text: i18n("Adapt to the connection") },
            { value: 50, text: i18n("Fast") },
            { value: 75, text: i18n("Balanced") },
            { value: 100, text: i18n("Best") }
        ]
        value: page.get("AdaptiveQuality", true) === true ? -1 : Number(page.get("Quality", 75))
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => {
            Sys.write(page.rc, "General", "AdaptiveQuality", v === -1);
            if (v !== -1) Sys.write(page.rc, "General", "Quality", v);
            page.restartIfRunning();
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Certificates, own users and the complete KDE module")
        onClicked: page.moduleClicked("kcm_krdpserver")
    }
}
