/*
    Own page "Sign in and out": which apps come back after signing in,
    asking before signing out, and apps that should never be restored.
    ksmserverrc like in the KDE module.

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

    SectionLabel { first: true; text: i18n("When you sign in") }
    ExpanderCard {
        iconName: "system-run"
        title: i18n("Open apps")
        subtitle: ({ restorePreviousLogout: i18n("The ones open when you signed out"), restoreSavedSession: i18n("A saved set of apps"), emptySession: i18n("None, start empty") })[page.mode]
        expanded: true
        ComboCard {
            title: i18n("Which apps open")
            model: [
                { value: "restorePreviousLogout", text: i18n("The ones open when you signed out") },
                { value: "restoreSavedSession", text: i18n("A saved set of apps") },
                { value: "emptySession", text: i18n("None, start empty") }
            ]
            value: page.mode
            comboWidth: Kirigami.Units.gridUnit * 15
            onActivated: v => Sys.write("ksmserverrc", "General", "loginMode", v)
        }
        SettingCard {
            visible: page.mode === "restoreSavedSession"
            title: i18n("Save the apps open now")
            subtitle: i18n("They open again at every sign-in")
            chevron: false
            QQC2.Button {
                text: i18n("Save")
                onClicked: Sys.call("session", "org.kde.ksmserver", "/KSMServer", "org.kde.KSMServerInterface", "saveCurrentSession")
            }
        }
        SettingCard {
            title: i18n("Never restore these apps")
            subtitle: i18n("Program names, separated by commas")
            chevron: false
            QQC2.TextField {
                width: Kirigami.Units.gridUnit * 14
                text: String(page.get("excludeApps", ""))
                placeholderText: "xterm, konsole"
                onEditingFinished: Sys.write("ksmserverrc", "General", "excludeApps", text.split(",").map(s => s.trim()).filter(s => s).join(","))
                Accessible.name: i18n("Never restore these apps")
            }
        }
    }

    SectionLabel { text: i18n("When you sign out") }
    SwitchCard {
        iconName: "system-log-out"
        title: i18n("Ask before signing out, restarting or shutting down")
        isOn: page.get("confirmLogout", true) === true
        onSwitched: on => Sys.write("ksmserverrc", "General", "confirmLogout", on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Start into the firmware setup and the complete KDE module")
        onClicked: page.moduleClicked("kcm_smserver")
    }
}
