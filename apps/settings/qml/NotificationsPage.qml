/*
    Own page "Notifications" (replaces kcm_notifications): do not
    disturb (by hand, automatically, a shortcut), which notifications
    show, where and how long pop-ups show, progress of apps and badges.
    Apps and system services have a level with their own settings and
    their single events (DeskNotifyApp). Everything lives in
    plasmanotifyrc (Plasma watches the file) and the apps' .notifyrc
    files, like the KDE module.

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

    // ---- Do not disturb: [DoNotDisturb] Until, a date in KConfig's form
    // "year,month,day,hour,minute,second" (older files: ISO text) ----
    property int clock: 0
    Timer { interval: 30000; running: true; repeat: true; onTriggered: page.clock++ }
    readonly property var dndUntil: {
        page.clock;
        const v = String(get("DoNotDisturb", "Until", ""));
        if (v === "") return null;
        const n = v.split(",").map(Number);
        const d = n.length >= 6 ? new Date(n[0], n[1] - 1, n[2], n[3], n[4], Math.floor(n[5])) : new Date(v);
        return isNaN(d.getTime()) ? null : d;
    }
    readonly property bool dnd: dndUntil !== null && dndUntil > new Date()
    // "until turned off" is a date far away, like Plasma's applet does
    readonly property bool dndForever: dnd && dndUntil.getTime() - Date.now() > 30 * 24 * 3600 * 1000
    function setDnd(until) {
        if (!until) { Sys.reset("plasmanotifyrc", "DoNotDisturb", "Until"); return; }
        set("DoNotDisturb", "Until", [until.getFullYear(), until.getMonth() + 1, until.getDate(), until.getHours(), until.getMinutes(), until.getSeconds()].join(","));
    }
    function dndFor(choice) {
        const d = new Date();
        if (choice === "hour") d.setHours(d.getHours() + 1);
        else if (choice === "4hours") d.setHours(d.getHours() + 4);
        else if (choice === "tomorrow") { d.setDate(d.getDate() + 1); d.setHours(7, 0, 0, 0); }
        else d.setFullYear(d.getFullYear() + 100);
        setDnd(d);
    }

    property int keysTick: 0
    readonly property var dndShortcut: { page.keysTick; return DeskShortcuts.actions().find(a => a.component === "plasmashell" && a.action === "toggle do not disturb") || null; }

    // ---- Levels: "" the page, "apps" all apps, "app" one app --------------------
    property string level: ""
    property var source: null
    trail: level === "apps" ? [i18n("Apps and services")] : level === "app" && source ? [i18n("Apps and services"), source.name] : []
    function goToLevel(index) {
        if (index === 0) level = "";
        else if (index === 1) level = "apps";
    }
    onLevelChanged: contentItem.contentY = 0
    readonly property var sources: level !== "" ? DeskTools.notificationSources() : []

    // ---- The page ----------------------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Do not disturb") }
        ExpanderCard {
            iconName: page.dnd ? "notifications-disabled" : "notifications"
            title: i18n("Do not disturb")
            subtitle: !page.dnd ? i18n("Off") : page.dndForever ? i18n("On until you turn it off")
                                                             : i18n("On until %1", page.dndUntil.toLocaleString(Qt.locale(), Locale.ShortFormat))
            switchable: true
            isOn: page.dnd
            onSwitched: on => on ? page.dndFor("off") : page.setDnd(null)
            SettingCard {
                title: i18n("Turn it on for a while")
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Button { text: i18n("1 hour"); onClicked: page.dndFor("hour") }
                    QQC2.Button { text: i18n("4 hours"); onClicked: page.dndFor("4hours") }
                    QQC2.Button { text: i18n("Until tomorrow"); onClicked: page.dndFor("tomorrow") }
                }
            }
            SwitchCard {
                title: i18n("Show urgent notifications anyway")
                isOn: page.get("Notifications", "CriticalInDndMode", true) === true
                onSwitched: on => page.set("Notifications", "CriticalInDndMode", on)
            }
            DeskShortcutRow {
                visible: page.dndShortcut !== null
                shortcut: page.dndShortcut || ({ component: "", action: "", name: "", keys: [], defaults: [] })
                title: i18n("Shortcut to turn it on and off")
                onKeysChosen: keys => { DeskShortcuts.setKeys("plasmashell", "toggle do not disturb", keys); page.keysTick++; }
            }
        }
        SectionLabel { text: i18n("Turn it on automatically") }
        SwitchCard {
            iconName: "monitor"
            title: i18n("While screens are mirrored")
            isOn: page.get("DoNotDisturb", "WhenScreensMirrored", true) === true
            onSwitched: on => page.set("DoNotDisturb", "WhenScreensMirrored", on)
        }
        SwitchCard {
            iconName: "krfb"
            title: i18n("While the screen is shared")
            isOn: page.get("DoNotDisturb", "WhenScreenSharing", true) === true
            onSwitched: on => page.set("DoNotDisturb", "WhenScreenSharing", on)
        }
        SwitchCard {
            iconName: "view-fullscreen"
            title: i18n("While an app is in full screen")
            subtitle: i18n("For example games and videos")
            isOn: page.get("DoNotDisturb", "WhenFullscreen", true) === true
            onSwitched: on => page.set("DoNotDisturb", "WhenFullscreen", on)
        }
        SwitchCard {
            iconName: "audio-volume-muted"
            title: i18n("Mute notification sounds")
            subtitle: i18n("While do not disturb is on, notifications make no sound either")
            isOn: page.get("DoNotDisturb", "NotificationSoundsMuted", false) === true
            onSwitched: on => page.set("DoNotDisturb", "NotificationSoundsMuted", on)
        }

        SectionLabel { text: i18n("Less important notifications") }
        SwitchCard {
            iconName: "view-list-text"
            title: i18n("Show them as pop-ups")
            subtitle: i18n("For example a finished download")
            isOn: page.get("Notifications", "LowPriorityPopups", true) === true
            onSwitched: on => page.set("Notifications", "LowPriorityPopups", on)
        }
        SwitchCard {
            iconName: "view-history"
            title: i18n("Keep them in the history")
            isOn: page.get("Notifications", "LowPriorityHistory", false) === true
            onSwitched: on => page.set("Notifications", "LowPriorityHistory", on)
        }

        SectionLabel { text: i18n("Pop-ups") }
        ComboCard {
            iconName: "window"
            title: i18n("Position")
            model: [
                { value: "CloseToWidget", text: i18n("Near the notification icon") },
                { value: "TopLeft", text: i18n("Top left") },
                { value: "TopCenter", text: i18n("Top centre") },
                { value: "TopRight", text: i18n("Top right") },
                { value: "BottomLeft", text: i18n("Bottom left") },
                { value: "BottomCenter", text: i18n("Bottom centre") },
                { value: "BottomRight", text: i18n("Bottom right") }
            ]
            value: String(page.get("Notifications", "PopupPosition", "CloseToWidget"))
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => page.set("Notifications", "PopupPosition", v)
        }
        ComboCard {
            iconName: "chronometer"
            title: i18n("Hide pop-ups after")
            readonly property int current: Number(page.get("Notifications", "PopupTimeout", 5000))
            // the KDE module allows 1 to 120 seconds; a value set elsewhere stays in the list
            model: {
                const list = [2, 3, 5, 7, 10, 15, 20, 30, 45, 60, 90, 120].map(s => s * 1000);
                if (list.indexOf(current) < 0) list.push(current);
                return list.sort((a, b) => a - b).map(ms => ({ value: ms, text: i18np("%1 second", "%1 seconds", Math.round(ms / 1000)) }));
            }
            value: current
            onActivated: v => page.set("Notifications", "PopupTimeout", v)
        }
        SwitchCard {
            iconName: "view-refresh"
            title: i18n("Show the time left on pop-ups")
            subtitle: i18n("A thin bar that runs down")
            isOn: page.get("Notifications", "ShowPopupTimeout", true) === true
            onSwitched: on => page.set("Notifications", "ShowPopupTimeout", on)
        }

        SectionLabel { text: i18n("Progress and badges") }
        ExpanderCard {
            iconName: "download"
            title: i18n("Show the progress of apps in notifications")
            subtitle: i18n("For example copying files or downloads")
            switchable: true
            isOn: page.get("Jobs", "InNotifications", true) === true
            expanded: isOn
            onSwitched: on => page.set("Jobs", "InNotifications", on)
            SwitchCard {
                title: i18n("Keep the pop-up open until it is done")
                enabled: page.get("Jobs", "InNotifications", true) === true
                isOn: page.get("Jobs", "PermanentPopups", true) === true
                onSwitched: on => page.set("Jobs", "PermanentPopups", on)
            }
        }
        SwitchCard {
            iconName: "games-config-board"
            title: i18n("Show badges on the taskbar")
            subtitle: i18n("Number of unread messages on app icons")
            isOn: page.get("Badges", "InTaskManager", true) === true
            onSwitched: on => page.set("Badges", "InTaskManager", on)
        }

        SectionLabel { text: i18n("Apps and services") }
        SettingCard {
            iconName: "applications-all"
            title: i18n("Settings per app")
            subtitle: i18n("Pop-ups, history, badges, sounds and single events")
            onClicked: page.level = "apps"
        }
        SettingCard {
            iconName: "preferences-desktop-notification"
            title: i18n("System notifications")
            subtitle: i18n("Events of Plasma itself")
            onClicked: {
                const s = DeskTools.notificationSources().find(x => x.notifyRc === "plasma_workspace");
                if (s) { page.source = s; page.level = "app"; }
            }
        }
    }

    // ---- All apps ------------------------------------------------------------------
    ColumnLayout {
        visible: page.level === "apps"
        spacing: 4
        Layout.fillWidth: true

        SearchField {
            id: appSearch
            Layout.fillWidth: true
            placeholderText: i18n("Search for an app or service")
        }
        Repeater {
            model: [["app", i18n("Apps")], ["service", i18n("System services")]]
            delegate: ColumnLayout {
                id: part
                required property var modelData
                readonly property var items: {
                    const q = appSearch.text.trim().toLowerCase();
                    return page.sources.filter(s => s.type === modelData[0] && (q === "" || s.name.toLowerCase().indexOf(q) >= 0));
                }
                visible: items.length > 0
                spacing: 4
                Layout.fillWidth: true
                SectionLabel { text: part.modelData[1] }
                Repeater {
                    model: part.items
                    delegate: SettingCard {
                        required property var modelData
                        readonly property string group: modelData.type === "app" ? "Applications/" + modelData.desktopEntry : "Services/" + modelData.notifyRc
                        iconName: modelData.icon || "preferences-desktop-notification"
                        maskIcon: false
                        title: modelData.name
                        subtitle: {
                            const parts = [];
                            if (page.get(group, "ShowPopups", true) !== true) parts.push(i18n("No pop-ups"));
                            else if (page.get(group, "ShowPopupsInDndMode", false) === true) parts.push(i18n("Pop-ups also in do not disturb mode"));
                            if (page.get(group, "ShowInHistory", true) !== true) parts.push(i18n("Not in the history"));
                            return parts.join(" · ");
                        }
                        onClicked: { page.source = modelData; page.level = "app"; }
                    }
                }
            }
        }
    }

    // ---- One app --------------------------------------------------------------------
    DeskNotifyApp {
        visible: page.level === "app"
        source: page.level === "app" ? page.source : null
    }
}
