/*
    Own page "Notifications": do not disturb, where and how long pop-ups
    show, and pop-ups per app. Everything lives in plasmanotifyrc; Plasma
    watches the file and applies changes at once.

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
    title: i18n("Notifications")

    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("plasmanotifyrc", group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("plasmanotifyrc", group, key, value);
    }
    readonly property bool dnd: {
        const until = get("DoNotDisturb", "Until", "");
        return until !== "" && new Date(until) > new Date();
    }
    // apps that have sent notifications (Plasma remembers them)
    readonly property var apps: {
        Sys.revision;
        return Sys.groups("plasmanotifyrc", "Applications")
            .map(id => Object.assign({ id: id }, Sys.appInfo(id)))
            .filter(a => a.found)
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    SwitchCard {
        iconName: "notifications"
        title: i18n("Notifications")
        subtitle: i18n("Show pop-ups from apps and the system")
        isOn: !page.dnd
        onSwitched: on => {
            if (on) Sys.reset("plasmanotifyrc", "DoNotDisturb", "Until");
            else page.set("DoNotDisturb", "Until", "2100-01-01T00:00:00");
        }
    }

    // ---- Do not disturb ------------------------------------------------
    SectionLabel { text: i18n("Do not disturb") }
    SwitchCard {
        iconName: "notifications-disabled"
        title: i18n("Do not disturb")
        subtitle: page.dnd ? i18n("On: only urgent notifications show") : i18n("Off")
        isOn: page.dnd
        onSwitched: on => {
            if (on) page.set("DoNotDisturb", "Until", "2100-01-01T00:00:00");
            else Sys.reset("plasmanotifyrc", "DoNotDisturb", "Until");
        }
    }
    SwitchCard {
        iconName: "view-fullscreen"
        title: i18n("Turn it on automatically for full-screen apps")
        subtitle: i18n("For example games and videos")
        isOn: page.get("DoNotDisturb", "WhenFullscreen", true)
        onSwitched: on => page.set("DoNotDisturb", "WhenFullscreen", on)
    }
    SwitchCard {
        iconName: "monitor"
        title: i18n("Turn it on automatically while sharing the screen")
        subtitle: i18n("Mirrored screens and screen sharing")
        isOn: page.get("DoNotDisturb", "WhenScreenSharing", true)
        onSwitched: on => {
            page.set("DoNotDisturb", "WhenScreenSharing", on);
            page.set("DoNotDisturb", "WhenScreensMirrored", on);
        }
    }
    SwitchCard {
        iconName: "dialog-warning"
        title: i18n("Show urgent notifications anyway")
        isOn: page.get("Notifications", "CriticalInDndMode", true)
        onSwitched: on => page.set("Notifications", "CriticalInDndMode", on)
    }

    // ---- Pop-ups -------------------------------------------------------
    SectionLabel { text: i18n("Pop-ups") }
    ComboCard {
        iconName: "window"
        title: i18n("Position")
        model: [
            { value: "CloseToWidget", text: i18n("Near the clock") },
            { value: "TopLeft", text: i18n("Top left") },
            { value: "TopCenter", text: i18n("Top centre") },
            { value: "TopRight", text: i18n("Top right") },
            { value: "BottomLeft", text: i18n("Bottom left") },
            { value: "BottomCenter", text: i18n("Bottom centre") },
            { value: "BottomRight", text: i18n("Bottom right") }
        ]
        value: page.get("Notifications", "PopupPosition", "CloseToWidget")
        onActivated: v => page.set("Notifications", "PopupPosition", v)
    }
    ComboCard {
        iconName: "chronometer"
        title: i18n("Hide pop-ups after")
        model: [3000, 5000, 7000, 10000, 15000, 30000].map(ms => ({ value: ms, text: i18np("%1 second", "%1 seconds", ms / 1000) }))
        value: page.get("Notifications", "PopupTimeout", 5000)
        onActivated: v => page.set("Notifications", "PopupTimeout", v)
    }
    SwitchCard {
        iconName: "view-list-text"
        title: i18n("Show less important notifications")
        subtitle: i18n("For example a finished download")
        isOn: page.get("Notifications", "LowPriorityPopups", true)
        onSwitched: on => page.set("Notifications", "LowPriorityPopups", on)
    }
    SwitchCard {
        iconName: "download"
        title: i18n("Show progress of file transfers")
        isOn: page.get("Jobs", "InNotifications", true)
        onSwitched: on => page.set("Jobs", "InNotifications", on)
    }
    SwitchCard {
        iconName: "games-config-board"
        title: i18n("Show badges on the taskbar")
        subtitle: i18n("Number of unread messages on app icons")
        isOn: page.get("Badges", "InTaskManager", true)
        onSwitched: on => page.set("Badges", "InTaskManager", on)
    }

    // ---- Apps ----------------------------------------------------------
    SectionLabel {
        visible: page.apps.length > 0
        text: i18n("Notifications from apps")
    }
    Repeater {
        model: page.apps
        delegate: SwitchCard {
            required property var modelData
            iconName: modelData.icon
            maskIcon: false
            title: modelData.name
            subtitle: checked ? i18n("Pop-ups on") : i18n("Only in the history")
            isOn: page.get("Applications/" + modelData.id, "ShowPopups", true)
            onSwitched: on => page.set("Applications/" + modelData.id, "ShowPopups", on)
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Sounds and events per app and the complete KDE module")
        onClicked: page.moduleClicked("kcm_notifications")
    }
}
