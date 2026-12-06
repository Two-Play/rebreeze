/*
    Own page "Sign in and out" (replaces kcm_smserver): asking before
    signing out, which apps come back after signing in, apps that are
    never restored (ksmserverrc like in the KDE module) and starting the
    firmware setup at the next restart (logind, like the KDE module).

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
    title: i18n("Sign in and out")

    function get(key, fallback) {
        Sys.revision;
        return Sys.read("ksmserverrc", "General", key, fallback);
    }
    // Fedora ships "default", which ksmserver treats like an empty session
    readonly property string mode: {
        const v = String(get("loginMode", "restorePreviousLogout"));
        return ["restorePreviousLogout", "restoreSavedSession"].indexOf(v) >= 0 ? v : "emptySession";
    }

    // ---- Firmware setup (logind) ----
    readonly property string login1: "org.freedesktop.login1"
    readonly property bool isUefi: Sys.exists("/sys/firmware/efi")
    readonly property bool canFirmware: {
        const v = String(Sys.call("system", login1, "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "CanRebootToFirmwareSetup") || "na");
        return v === "yes" || v === "challenge";
    }
    property int firmwareTick: 0
    readonly property bool firmwareNext: { firmwareTick; return Sys.prop("system", login1, "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "RebootToFirmwareSetup") === true; }
    Timer {
        // the answer comes after a possible password prompt
        id: firmwareRecheck
        interval: 1500
        repeat: true
        property int left: 0
        onTriggered: { page.firmwareTick++; if (--left <= 0) stop(); }
    }

    SectionLabel { first: true; text: i18n("When you sign out") }
    SwitchCard {
        iconName: "system-log-out"
        title: i18n("Ask before signing out, restarting or shutting down")
        isOn: page.get("confirmLogout", true) === true
        onSwitched: on => Sys.write("ksmserverrc", "General", "confirmLogout", on)
    }

    SectionLabel { text: i18n("When you sign in") }
    RadioCard {
        iconName: "system-run"
        title: i18n("Which apps open")
        model: [
            { value: "restorePreviousLogout", text: i18n("The ones open when you last signed out") },
            { value: "restoreSavedSession", text: i18n("The ones you saved by hand") },
            { value: "emptySession", text: i18n("None, start empty") }
        ]
        value: page.mode
        onActivated: v => Sys.write("ksmserverrc", "General", "loginMode", v)
    }
    SettingCard {
        visible: page.mode === "restoreSavedSession"
        iconName: "document-save"
        title: i18n("Save the apps open now")
        subtitle: i18n("They open again at every sign-in. The start menu also offers this.")
        chevron: false
        QQC2.Button {
            text: i18n("Save")
            onClicked: Sys.call("session", "org.kde.ksmserver", "/KSMServer", "org.kde.KSMServerInterface", "saveCurrentSession")
        }
    }
    SettingCard {
        iconName: "process-stop"
        title: i18n("Never restore these apps")
        subtitle: i18n("App ids like org.kde.konsole.desktop or program names, separated by commas")
        chevron: false
        QQC2.TextField {
            width: Kirigami.Units.gridUnit * 14
            text: String(page.get("excludeApps", ""))
            placeholderText: "xterm, org.kde.konsole.desktop"
            // ksmserver takes commas and colons
            onEditingFinished: Sys.write("ksmserverrc", "General", "excludeApps", text.split(/[,:]/).map(s => s.trim()).filter(s => s).join(","))
            Accessible.name: i18n("Never restore these apps")
        }
    }

    SectionLabel {
        visible: page.canFirmware
        text: i18n("Firmware")
    }
    SwitchCard {
        visible: page.canFirmware
        iconName: "cpu"
        title: page.isUefi ? i18n("At the next restart, open the UEFI settings") : i18n("At the next restart, open the firmware setup")
        subtitle: i18n("Only once; may ask for your password")
        isOn: page.firmwareNext
        onSwitched: on => {
            Sys.callAsync("system", page.login1, "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "SetRebootToFirmwareSetup", [on]);
            firmwareRecheck.left = 20;
            firmwareRecheck.restart();
        }
    }
    Notice {
        visible: page.canFirmware && page.firmwareNext
        text: page.isUefi ? i18n("The computer opens its UEFI settings at the next restart.") : i18n("The computer opens its firmware setup at the next restart.")
        actionText: i18n("Restart now")
        onAction: Sys.call("session", "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", "promptReboot")
    }
}
