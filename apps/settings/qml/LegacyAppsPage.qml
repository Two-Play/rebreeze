/*
    Own page "Legacy X11 apps": everything of KDE's module "Legacy X11 app
    support" (kcm_kwinxwayland) – which keys and mouse buttons X11 apps
    may listen to while in the background, whether they may control the
    pointer and keyboard without asking (and the apps allowed to) – and
    the scaling choice for these apps that KDE keeps on its display page.
    kwinrc [Xwayland] like in KDE; the change takes effect after signing
    in again, which the page offers like KDE's module.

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
    area: "apps"
    title: i18n("Legacy X11 apps")

    property bool changed: false
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", "Xwayland", key, fallback);
    }
    function set(key, value) {
        Sys.write("kwinrc", "Xwayland", key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
        changed = true;
    }
    readonly property string eavesdrops: String(get("XwaylandEavesdrops", "Combinations"))
    readonly property bool noPrompt: get("XwaylandEisNoPrompt", false) === true
    // a list in KConfig: comma separated
    readonly property var allowedApps: String(get("XwaylandEisNoPromptApps", "")).split(",").filter(a => a !== "")

    QQC2.Label {
        text: i18n("Older X11 apps with global shortcuts or other features used from the background need to see keys pressed in other windows. Choose the balance of security and compatibility you want.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Notice {
        visible: page.changed
        type: "info"
        text: i18n("The changes take effect after you sign in again.")
        actionText: i18n("Sign out")
        onAction: Sys.callAsync("session", "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", "promptLogout")
    }

    SectionLabel { text: i18n("Keys") }
    RadioCard {
        iconName: "input-keyboard"
        title: i18n("X11 apps may see keys pressed in other apps")
        model: [
            { value: "None", text: i18n("Never"), subtitle: i18n("Most secure; global shortcuts of X11 apps do not work") },
            { value: "Modifiers", text: i18n("Only Meta, Ctrl, Alt and Shift"), subtitle: i18n("Push-to-talk and other shortcuts of only these keys work") },
            { value: "Combinations", text: i18n("Also keys pressed together with Ctrl, Alt or Meta"), subtitle: i18n("All global shortcuts of X11 apps work") },
            { value: "All", text: i18n("All keys"), subtitle: i18n("Least secure; X11 apps can see everything you type") }
        ]
        value: ["None", "Modifiers", "Combinations", "All"].indexOf(page.eavesdrops) >= 0 ? page.eavesdrops : "Combinations"
        onActivated: v => page.set("XwaylandEavesdrops", v)
    }
    Notice {
        visible: page.eavesdrops === "All"
        type: "warning"
        text: i18n("Any X11 app – also a harmful one – can read passwords and everything else you type.")
    }
    SwitchCard {
        iconName: "input-mouse"
        title: i18n("X11 apps may see mouse buttons pressed in other apps")
        subtitle: i18n("Needed for global shortcuts with mouse buttons")
        isOn: page.get("XwaylandEavesdropsMouse", false) === true
        onSwitched: on => page.set("XwaylandEavesdropsMouse", on)
    }

    SectionLabel { text: i18n("Control of pointer and keyboard") }
    RadioCard {
        iconName: "input-mouse"
        title: i18n("When an X11 app wants to control the pointer and keyboard")
        model: [
            { value: false, text: i18n("Ask, except for the allowed apps"), subtitle: i18n("Apps pretending to be one of them could take control") },
            { value: true, text: i18n("Allow without asking"), subtitle: i18n("Least secure; every X11 app can take control of the computer") }
        ]
        value: page.noPrompt
        onActivated: v => page.set("XwaylandEisNoPrompt", v)
    }
    Notice {
        visible: page.noPrompt
        type: "warning"
        text: i18n("Any X11 app – also a harmful one – can take full control of the pointer and keyboard.")
    }
    ExpanderCard {
        visible: !page.noPrompt
        iconName: "dialog-ok-apply"
        title: i18n("Allowed apps")
        subtitle: page.allowedApps.length === 0 ? i18n("None yet; apps are added when you allow them") : i18np("%1 app", "%1 apps", page.allowedApps.length)
        Repeater {
            model: page.allowedApps
            delegate: SettingCard {
                required property string modelData
                title: modelData
                chevron: false
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: page.set("XwaylandEisNoPromptApps", page.allowedApps.filter(a => a !== modelData).join(","))
                    QQC2.ToolTip.text: i18n("Ask again for %1", modelData)
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SectionLabel { text: i18n("Scaling") }
    RadioCard {
        iconName: "zoom-fit-best"
        title: i18n("X11 apps on scaled screens")
        model: [
            { value: true, text: i18n("The apps scale themselves"), subtitle: i18n("Sharp, but some apps look too small") },
            { value: false, text: i18n("The system scales them"), subtitle: i18n("Right size, but blurry") }
        ]
        value: page.get("XwaylandClientsScale", true) === true
        onActivated: v => page.set("XwaylandClientsScale", v)
    }
}
