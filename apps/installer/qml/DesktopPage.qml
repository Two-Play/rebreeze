/*
    The desktop: the ReBreeze taskbar, start menu, quick settings and
    icons, and – only when wanted – the centred panel that replaces all
    panels. Each card says what it finds now.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "desktopPage"
    readonly property var sys: Installer.system

    // what a card says about the widget in the panel now
    function found(state, ours, kde, none) {
        if (win.replacePanels) return i18n("Part of the new panel");
        return state === "rebreeze" ? ours : state === "kde" ? kde : none;
    }

    PageTitle {
        title: i18n("Desktop")
        subtitle: i18n("Your panels stay as they are – only the widgets in them are swapped.")
    }

    SectionLabel { text: i18n("Panel"); first: true }
    SwitchCard {
        objectName: "taskbarCard"
        iconName: "view-list-icons"
        title: i18n("Animated taskbar")
        subtitle: page.found(page.sys.taskbar, i18n("Already in your panel"),
                             i18n("Gliding active pill, live window previews, jump lists, progress and badges"),
                             i18n("No taskbar found in your panels"))
        enabled: win.replacePanels || page.sys.taskbar !== "none"
        isOn: win.taskbar && enabled
        onSwitched: on => win.taskbar = on
    }
    SwitchCard {
        objectName: "startMenuCard"
        iconName: "start-here-kde"
        title: i18n("Start menu")
        subtitle: page.found(page.sys.startMenu, i18n("Already in your panel"),
                             i18n("Search, pinned apps, all apps, recent files and power in one menu"),
                             i18n("No app launcher found in your panels"))
        enabled: win.replacePanels || page.sys.startMenu !== "none"
        isOn: win.startMenu && enabled
        onSwitched: on => win.startMenu = on
    }
    SwitchCard {
        objectName: "quickSettingsCard"
        iconName: "configure"
        title: i18n("Quick settings")
        subtitle: page.found(page.sys.quickSettings, i18n("Already in your panel"),
                             i18n("One tray button for Wi-Fi, Bluetooth, volume, brightness and power"),
                             i18n("No system tray found in your panels"))
        enabled: win.replacePanels || page.sys.quickSettings !== "none"
        isOn: win.quickSettings && enabled
        onSwitched: on => win.quickSettings = on
    }

    SectionLabel { text: i18n("Icons") }
    SwitchCard {
        objectName: "iconsCard"
        iconName: "preferences-desktop-icons"
        title: i18n("ReBreeze Fluent icons")
        subtitle: page.sys.iconsFluent ? i18n("In use now – updated to the new accent colour")
            : i18n("Outline symbols, folders in the accent colour, app tiles. Off: Breeze with accent folders")
        isOn: win.iconsFluent
        onSwitched: on => win.iconsFluent = on
    }

    SectionLabel { text: i18n("Layout") }
    SwitchCard {
        objectName: "layoutCard"
        iconName: "preferences-desktop-display"
        title: i18n("New centred panel")
        subtitle: i18n("One floating panel at the bottom with the apps in the centre")
        isOn: win.replacePanels
        onSwitched: on => win.replacePanels = on
    }
    Notice {
        objectName: "layoutWarning"
        visible: win.replacePanels
        type: "warning"
        title: i18n("All panels are replaced")
        text: i18n("Your panels, pinned apps, widgets and the wallpaper are reset to the ReBreeze defaults. A copy of the old settings is kept for removing ReBreeze.")
    }

    Notice {
        type: "info"
        text: i18n("For the taskbar, start menu and quick settings Plasma restarts briefly; the screen may flicker.")
        visible: win.taskbar || win.startMenu || win.quickSettings
    }
    SettingCard {
        iconName: "system-lock-screen"
        title: i18n("Sign-in screen")
        subtitle: page.sys.sddm ? i18n("Installed. It needs administrator rights: change it with ./sddm.sh in a terminal.")
            : i18n("Needs administrator rights, so it is not part of this setup: run ./sddm.sh --test in a terminal to try it.")
        chevron: false
        enabled: false
        opacity: 1
    }
}
