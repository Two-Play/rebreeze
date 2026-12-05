/*
    The structure of the app: areas (left navigation) with their entries,
    ordered like the Windows 11 settings. An entry is either an own page
    ("@display") or a KDE module ("kcm_fonts"); KDE modules that are not
    installed are left out, and installed modules that are not listed
    here end up under System › More, so nothing gets lost.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import ReBreeze.Settings

QtObject {
    id: nav

    // own pages: id → [title, description, icon, KDE module it replaces]
    readonly property var own: ({
        "@display": [i18n("Display"), i18n("Resolution, scale, refresh rate, HDR"), "monitor", "kcm_kscreen"],
        "@sound": [i18n("Sound"), i18n("Volume, output, input, apps"), "audio-volume-high", "kcm_pulseaudio"],
        "@notifications": [i18n("Notifications"), i18n("Do not disturb, pop-ups, apps"), "notifications", "kcm_notifications"],
        "@power": [i18n("Power"), i18n("Screen off, sleep, power mode"), "system-suspend", "kcm_powerdevilprofilesconfig"],
        "@nightlight": [i18n("Night light"), i18n("Warmer colours in the evening"), "redshift-status-on", "kcm_nightlight"],
        "@multitasking": [i18n("Multitasking"), i18n("Virtual desktops, snapping, task switcher"), "virtual-desktops", "kcm_kwin_virtualdesktops"],
        "@about": [i18n("About"), i18n("Device name, hardware, versions"), "help-about", ""],
        "@bluetooth": [i18n("Bluetooth"), i18n("Pair and connect devices"), "network-bluetooth", "kcm_bluetooth"],
        "@mouse": [i18n("Mouse & touchpad"), i18n("Pointer speed, buttons, scrolling"), "input-mouse", "kcm_mouse"],
        "@keyboard": [i18n("Keyboard"), i18n("Layouts, key repeat, Num Lock"), "input-keyboard", "kcm_keyboard"],
        "@controller": [i18n("Game controllers"), i18n("Battery and live test"), "input-gamepad", "kcm_gamecontroller"],
        "@network": [i18n("Network"), i18n("Wi-Fi, Ethernet, VPN"), "network-wired", "kcm_networkmanagement"],
        "@lockscreen": [i18n("Lock screen"), i18n("When the screen locks"), "system-lock-screen", "kcm_screenlocker"],
        "@account": [i18n("Your account"), i18n("Name, picture, password"), "im-user", "kcm_users"],
        "@datetime": [i18n("Date & time"), i18n("Time zone, automatic time"), "clock", "kcm_clock"],
        "@themes": [i18n("Themes"), i18n("Colours, icons, pointer, global theme"), "games-config-theme", "kcm_colors"],
        "@defaultapps": [i18n("Default apps"), i18n("Browser, mail, files, media, terminal"), "application-menu", "kcm_componentchooser"],
        "@autostart": [i18n("Autostart"), i18n("Apps that start at login"), "system-run", "kcm_autostart"],
        "@wallpaper": [i18n("Background"), i18n("Desktop picture, fit, lock screen"), "edit-image", "kcm_wallpaper"],
        "@fonts": [i18n("Fonts"), i18n("Font, text size, smoothing"), "font", "kcm_fonts"],
        "@accessibility": [i18n("Accessibility"), i18n("Zoom, colour filters, keyboard aids"), "preferences-desktop-accessibility-symbolic", "kcm_access"],
        "@printers": [i18n("Printers"), i18n("Default printer, queue, test page"), "printer", "kcm_printer_manager"],
        "@shortcuts": [i18n("Keyboard shortcuts"), i18n("Search, change and reset shortcuts"), "input-keyboard", "kcm_keys"],
        "@kwinscripts": [i18n("Window scripts"), i18n("Add-ons for window behaviour"), "code-context", "kcm_kwin_scripts"],
        "@filetypes": [i18n("File types"), i18n("Which app opens which file"), "document-open", "kcm_filetypes"],
        "@windowrules": [i18n("Window rules"), i18n("Special settings for certain windows"), "window", "kcm_kwinrules"],
        "@region": [i18n("Language & region"), i18n("Language, formats, spell checking"), "globe", "kcm_regionandlang"],
        "@behavior": [i18n("General behaviour"), i18n("Clicking, animations, scroll bars"), "configure", "kcm_workspace"],
        "@windows": [i18n("Window behaviour"), i18n("Focus, title bar, where windows open"), "window", "kcm_kwinoptions"],
        "@screenedges": [i18n("Screen edges"), i18n("Corners and edges of the screen"), "transform-move", "kcm_kwinscreenedges"],
        "@search": [i18n("Search"), i18n("Where the search looks"), "search", "kcm_plasmasearch"],
        "@session": [i18n("Sign in and out"), i18n("Restore apps, confirm signing out"), "system-log-out", "kcm_smserver"],
        "@updates": [i18n("Update"), i18n("Automatic updates, reminders"), "system-software-update", "kcm_updates"],
        "@history": [i18n("Activity history"), i18n("Recently used files and apps"), "document-open-recent", "kcm_recentFiles"],
        "@sounds": [i18n("System sounds"), i18n("Sound theme, sounds on or off"), "audio-volume-high", "kcm_soundtheme"],
        "@effects": [i18n("Desktop effects"), i18n("Window animations, blur, wobbly windows"), "draw-brush", "kcm_kwin_effects"],
        "@daynight": [i18n("Day and night"), i18n("Light and dark by itself, times of day"), "weather-clear-night", "kcm_nighttime"],
        "@splash": [i18n("Start screen"), i18n("Shown while the desktop starts"), "view-grid", "kcm_splashscreen"],
        "@services": [i18n("Background services"), i18n("Services that run with the desktop"), "system-run", "kcm_kded"],
        "@wallet": [i18n("Password wallet"), i18n("Keep passwords of apps safe"), "wallet-open", "kcm_kwallet5"],
        "@activities": [i18n("Activities"), i18n("Separate sets of windows and widgets"), "activities", "kcm_activities"],
        "@proxy": [i18n("Proxy"), i18n("Connect through a proxy server"), "network-connect", "kcm_proxy"],
        "@media": [i18n("Removable media"), i18n("Mount USB sticks and drives by themselves"), "drive-removable-media-usb", "kcm_device_automounter"],
        "@folders": [i18n("Folders"), i18n("Desktop, downloads, documents, pictures"), "folder", "kcm_desktoppaths"],
        "@webshortcuts": [i18n("Web search keywords"), i18n("Search sites with keywords like wp:"), "edit-web-search", "kcm_webshortcuts"],
        "@virtualkeyboard": [i18n("On-screen keyboard"), i18n("Keyboard on the screen for touch input"), "input-keyboard-virtual", "kcm_virtualkeyboard"],
        "@remotedesktop": [i18n("Remote desktop"), i18n("Control this desktop from another computer"), "krfb", "kcm_krdpserver"],
        "@feedback": [i18n("Feedback"), i18n("Anonymous usage information for KDE"), "cloud-upload", "kcm_feedback"],
        "@filesearch": [i18n("File search"), i18n("Index files and their contents"), "edit-find", "kcm_baloofile"]
    })

    readonly property var areas: [
        { id: "system", name: i18n("System"), icon: "computer", entries: [
            ["", "@display", "@sound", "@notifications", "@power", "@nightlight", "@multitasking"],
            [i18n("More"), "@remotedesktop", "@services", "@session", "@folders", "@about"]
        ]},
        { id: "devices", name: i18n("Bluetooth & devices"), icon: "network-bluetooth", entries: [
            ["", "@bluetooth", "@mouse", "@keyboard", "@controller", "@printers"],
            [i18n("More devices"), "kcm_tablet", "kcm_touchscreen", "kcm_bolt", "kcm_kamera", "kcm_colord"],
            [i18n("Drives and media"), "@media", "kcm_solid_actions", "kcm_audiocd", "kcm_cddb"]
        ]},
        { id: "network", name: i18n("Network & internet"), icon: "network-wireless", entries: [
            ["", "@network", "@proxy", "kcm_mobile_hotspot", "kcm_cellular_network", "kcm_netpref", "kcm_kdeconnect"]
        ]},
        { id: "appearance", name: i18n("Personalization"), icon: "draw-brush", entries: [
            [i18n("Look"), "@wallpaper", "@themes"],
            [i18n("Symbols and text"), "@fonts", "kcm_fontinst"],
            [i18n("Start and lock"), "@lockscreen", "@splash", "kcm_plasmalogin", "kcm_sddm", "@sounds"],
            [i18n("Effects"), "@effects", "kcm_animations"]
        ]},
        { id: "apps", name: i18n("Apps"), icon: "view-app-grid", entries: [
            ["", "@defaultapps", "@autostart", "@filetypes", "kcm_app-permissions", "@webshortcuts"],
            [i18n("Windows"), "@windowrules", "kcm_kwinxwayland", "kcm_qtquicksettings"]
        ]},
        { id: "accounts", name: i18n("Accounts"), icon: "user", entries: [
            ["", "@account", "kcm_kaccounts", "@wallet"]
        ]},
        { id: "time", name: i18n("Time & language"), icon: "globe", entries: [
            ["", "@datetime", "@region", "@daynight"]
        ]},
        { id: "workspace", name: i18n("Desktop & windows"), icon: "user-desktop", entries: [
            ["", "@behavior", "@windows", "@screenedges", "@search", "kcm_kwintouchscreen"],
            [i18n("More"), "@shortcuts", "@activities", "@kwinscripts"]
        ]},
        { id: "accessibility", name: i18n("Accessibility"), icon: "preferences-desktop-accessibility-symbolic", entries: [
            ["", "@accessibility", "@virtualkeyboard", "kcm_plasmakeyboard"]
        ]},
        { id: "privacy", name: i18n("Privacy & security"), icon: "object-locked", entries: [
            ["", "@filesearch", "@history", "@feedback", "kcm_push_notifications"]
        ]},
        { id: "update", name: i18n("Update"), icon: "update-none", entries: [
            ["", "@updates"]
        ]}
    ]

    // calm single-colour symbols for the KDE modules (their own icons are
    // colourful and do not fit the cards)
    readonly property var icons: ({
        "kcm_krdpserver": "network-connect", "kcm_kded": "system-run", "kcm_smserver": "system-log-out",
        "kcm_desktoppaths": "folder", "kcm_printer_manager": "printer", "kcm_tablet": "input-tablet",
        "kcm_touchscreen": "input-tablet", "kcm_bolt": "drive-removable-media", "kcm_kamera": "camera-photo",
        "kcm_colord": "color-management", "kcm_device_automounter": "drive-removable-media",
        "kcm_solid_actions": "document-open", "kcm_audiocd": "media-optical", "kcm_cddb": "media-optical",
        "kcm_proxy": "internet-services", "kcm_mobile_hotspot": "network-wireless", "kcm_cellular_network": "network-wireless",
        "kcm_netpref": "network-connect", "kcm_kdeconnect": "computer-laptop",
        "kcm_wallpaper": "edit-image", "kcm_colors": "color-picker", "kcm_lookandfeel": "games-config-theme",
        "kcm_desktoptheme": "user-desktop", "kcm_style": "window", "kcm_kwindecoration": "window-duplicate",
        "kcm_icons": "view-list-icons", "kcm_cursortheme": "input-mouse", "kcm_fonts": "font", "kcm_fontinst": "font",
        "kcm_splashscreen": "view-grid", "kcm_plasmalogin": "system-lock-screen", "kcm_sddm": "system-lock-screen",
        "kcm_soundtheme": "audio-volume-high", "kcm_animations": "transform-move", "kcm_kwin_effects": "draw-brush",
        "kcm_componentchooser": "application-menu", "kcm_autostart": "system-run", "kcm_filetypes": "document-open",
        "kcm_app-permissions": "object-locked", "kcm_webshortcuts": "internet-services", "kcm_kwinrules": "window",
        "kcm_kwinxwayland": "window", "kcm_qtquicksettings": "configure", "kcm_kaccounts": "cloud-upload",
        "kcm_kwallet5": "wallet-open", "kcm_regionandlang": "globe", "kcm_spellchecking": "tools-check-spelling",
        "kcm_nighttime": "redshift-status-on", "kcm_workspace": "user-desktop", "kcm_kwinoptions": "window",
        "kcm_kwintabbox": "window-duplicate", "kcm_kwinscreenedges": "transform-move", "kcm_kwintouchscreen": "input-tablet",
        "kcm_keys": "input-keyboard", "kcm_activities": "activities", "kcm_plasmasearch": "edit-find",
        "kcm_kwin_scripts": "configure", "kcm_access": "preferences-desktop-accessibility-symbolic",
        "kcm_virtualkeyboard": "input-keyboard-virtual", "kcm_plasmakeyboard": "input-keyboard-virtual",
        "kcm_baloofile": "edit-find", "kcm_recentFiles": "document-open-recent", "kcm_feedback": "cloud-upload",
        "kcm_push_notifications": "notifications", "kcm_updates": "system-software-update",
        "kcm_kscreen": "monitor", "kcm_pulseaudio": "audio-volume-high", "kcm_notifications": "notifications",
        "kcm_mouse": "input-mouse", "kcm_touchpad": "input-mouse", "kcm_keyboard": "input-keyboard",
        "kcm_bluetooth": "network-bluetooth", "kcm_gamecontroller": "input-gamepad", "kcm_screenlocker": "system-lock-screen",
        "kcm_users": "im-user", "kcm_clock": "clock", "kcm_nightlight": "redshift-status-on",
        "kcm_powerdevilprofilesconfig": "system-suspend", "kcm_kwin_virtualdesktops": "virtual-desktops",
        "kcm_networkmanagement": "network-wired"
    })

    function isOwn(id) {
        return id.charAt(0) === "@";
    }
    // KDE modules that have an own page: kcm → @page
    // areas that are one own page: the sidebar opens it directly
    readonly property var landing: ({ "accessibility": "@accessibility", "update": "@updates" })

    readonly property var replaced: {
        const map = {};
        for (const id in own) {
            if (own[id][3] !== "") map[own[id][3]] = id;
        }
        map["kcm_touchpad"] = "@mouse";
        map["kcm_icons"] = "@themes";
        map["kcm_cursortheme"] = "@themes";
        map["kcm_lookandfeel"] = "@themes";
        map["kcm_desktoptheme"] = "@themes";
        map["kcm_style"] = "@themes";
        map["kcm_spellchecking"] = "@region";
        map["kcm_kwintabbox"] = "@multitasking";
        map["kcm_kwindecoration"] = "@themes";
        return map;
    }

    // {id, title, description, icon, own} or null if not installed
    function entry(id) {
        if (isOwn(id)) {
            const o = own[id];
            return o ? { id: id, title: o[0], description: o[1], icon: o[2], own: true } : null;
        }
        const m = Catalog.module(id);
        return m.id ? { id: id, title: m.name, description: m.description, icon: icons[id] || "configure", own: false } : null;
    }
    function area(id) {
        return areas.find(a => a.id === id) || areas[0];
    }
    // [{name, entries: [entry]}] of an area, with the left-overs in System
    function sections(areaId) {
        const a = area(areaId);
        const out = a.entries.map(list => ({
            name: list[0],
            entries: list.slice(1).map(entry).filter(e => e !== null)
        }));
        if (areaId === "system") {
            const rest = leftovers().map(entry).filter(e => e !== null);
            if (rest.length > 0) out.push({ name: i18n("Other modules"), entries: rest });
        }
        return out.filter(s => s.entries.length > 0);
    }
    readonly property var listed: {
        const set = {};
        for (const a of areas)
            for (const list of a.entries)
                for (const id of list.slice(1)) set[id] = true;
        for (const k in replaced) set[k] = true;
        set["kcm_touchpad"] = true;
        set["kcm_icons"] = true;
        set["kcm_cursortheme"] = true;
        set["kcm_landingpage"] = true;
        return set;
    }
    function leftovers() {
        return Catalog.allModules().filter(id => !listed[id]);
    }
    // the area an entry (own page or module) belongs to
    function areaOf(id) {
        const target = replaced[id] || id;
        for (const a of areas)
            for (const list of a.entries)
                if (list.indexOf(target) > 0) return a.id;
        return "system";
    }
}
