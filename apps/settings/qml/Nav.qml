/*
    The structure of the app: areas (left navigation) with their entries,
    ordered from the everyday to the special. An entry is either an own page
    ("@display"), with its QML file. Every KDE settings module has an own
    page that replaces it (replaced), so no KDE module is ever shown.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import ReBreeze.Settings

QtObject {
    id: nav

    // own pages: id → [title, description, icon, KDE module it replaces, QML file]
    readonly property var own: ({
        "@display": [i18n("Display"), i18n("Resolution, scale, refresh rate, HDR"), "monitor", "kcm_kscreen", "DisplayPage"],
        "@sound": [i18n("Sound"), i18n("Volume, output, input, apps"), "audio-volume-high", "kcm_pulseaudio", "SoundPage"],
        "@notifications": [i18n("Notifications"), i18n("Do not disturb, pop-ups, apps"), "notifications", "kcm_notifications", "NotificationsPage"],
        "@power": [i18n("Power"), i18n("Screen off, sleep, power mode"), "system-suspend", "kcm_powerdevilprofilesconfig", "PowerPage"],
        "@nightlight": [i18n("Night light"), i18n("Warmer colours in the evening"), "redshift-status-on", "kcm_nightlight", "NightLightPage"],
        "@multitasking": [i18n("Multitasking"), i18n("Virtual desktops, snapping, task switcher"), "virtual-desktops", "kcm_kwin_virtualdesktops", "MultitaskingPage"],
        "@about": [i18n("About"), i18n("Device name, hardware, versions"), "help-about", "", "AboutPage"],
        "@bluetooth": [i18n("Bluetooth"), i18n("Pair and connect devices"), "network-bluetooth", "kcm_bluetooth", "BluetoothPage"],
        "@mouse": [i18n("Mouse & touchpad"), i18n("Pointer speed, buttons, scrolling"), "input-mouse", "kcm_mouse", "MousePage"],
        "@keyboard": [i18n("Keyboard"), i18n("Layouts, key repeat, Num Lock"), "input-keyboard", "kcm_keyboard", "KeyboardPage"],
        "@controller": [i18n("Game controllers"), i18n("Battery, live test, use as pointer"), "input-gamepad", "kcm_gamecontroller", "ControllerPage"],
        "@network": [i18n("Network"), i18n("Wi-Fi, Ethernet, VPN"), "network-wired", "kcm_networkmanagement", "NetworkPage"],
        "@lockscreen": [i18n("Lock screen"), i18n("When the screen locks"), "system-lock-screen", "kcm_screenlocker", "LockScreenPage"],
        "@account": [i18n("Your account"), i18n("Name, picture, password"), "im-user", "kcm_users", "AccountPage"],
        "@datetime": [i18n("Date & time"), i18n("Time zone, automatic time"), "clock", "kcm_clock", "DateTimePage"],
        "@themes": [i18n("Themes"), i18n("Colours, icons, pointer, global theme"), "games-config-theme", "kcm_colors", "ThemesPage"],
        "@defaultapps": [i18n("Default apps"), i18n("Browser, mail, files, media, terminal"), "application-menu", "kcm_componentchooser", "DefaultAppsPage"],
        "@autostart": [i18n("Autostart"), i18n("Apps that start at login"), "system-run", "kcm_autostart", "AutostartPage"],
        "@wallpaper": [i18n("Background"), i18n("Desktop picture, fit, lock screen"), "edit-image", "kcm_wallpaper", "WallpaperPage"],
        "@fonts": [i18n("Fonts"), i18n("Font, text size, smoothing"), "font", "kcm_fonts", "FontsPage"],
        "@accessibility": [i18n("Accessibility"), i18n("Zoom, colour filters, keyboard aids"), "preferences-desktop-accessibility-symbolic", "kcm_access", "AccessibilityPage"],
        "@printers": [i18n("Printers"), i18n("Add printers, queue, print defaults"), "printer", "kcm_printer_manager", "PrintersPage"],
        "@shortcuts": [i18n("Keyboard shortcuts"), i18n("Search, change and reset shortcuts"), "input-keyboard", "kcm_keys", "ShortcutsPage"],
        "@kwinscripts": [i18n("Window scripts"), i18n("Add-ons for window behaviour"), "code-context", "kcm_kwin_scripts", "KWinScriptsPage"],
        "@filetypes": [i18n("File types"), i18n("Which app opens which file"), "document-open", "kcm_filetypes", "FileTypesPage"],
        "@windowrules": [i18n("Window rules"), i18n("Special settings for certain windows"), "window", "kcm_kwinrules", "WindowRulesPage"],
        "@region": [i18n("Language & region"), i18n("Language, formats, spell checking"), "globe", "kcm_regionandlang", "RegionPage"],
        "@behavior": [i18n("General behaviour"), i18n("Clicking, animations, scroll bars"), "configure", "kcm_workspace", "BehaviorPage"],
        "@windows": [i18n("Window behaviour"), i18n("Focus, title bar, where windows open"), "window", "kcm_kwinoptions", "WindowsPage"],
        "@screenedges": [i18n("Screen edges"), i18n("Corners and edges of the screen"), "transform-move", "kcm_kwinscreenedges", "ScreenEdgesPage"],
        "@search": [i18n("Search"), i18n("Where the search looks"), "search", "kcm_plasmasearch", "SearchSettingsPage"],
        "@session": [i18n("Sign in and out"), i18n("Restore apps, confirm signing out"), "system-log-out", "kcm_smserver", "SessionPage"],
        "@updates": [i18n("Update"), i18n("Automatic updates, restarts, history"), "system-software-update", "kcm_updates", "UpdatesPage"],
        "@history": [i18n("Activity history"), i18n("Recently used files and apps"), "document-open-recent", "kcm_recentFiles", "HistoryPage"],
        "@sounds": [i18n("System sounds"), i18n("Sound theme, sounds on or off"), "audio-volume-high", "kcm_soundtheme", "SoundThemePage"],
        "@effects": [i18n("Desktop effects"), i18n("Window animations, blur, wobbly windows"), "draw-brush", "kcm_kwin_effects", "EffectsPage"],
        "@daynight": [i18n("Day and night"), i18n("Light and dark by itself, times of day"), "weather-clear-night", "kcm_nighttime", "DayNightPage"],
        "@splash": [i18n("Start screen"), i18n("Shown while the desktop starts"), "view-grid", "kcm_splashscreen", "SplashPage"],
        "@services": [i18n("Background services"), i18n("Services that run with the desktop"), "system-run", "kcm_kded", "ServicesPage"],
        "@wallet": [i18n("Password wallet"), i18n("Keep passwords of apps safe"), "wallet-open", "kcm_kwallet5", "WalletPage"],
        "@activities": [i18n("Activities"), i18n("Separate sets of windows and widgets"), "activities", "kcm_activities", "ActivitiesPage"],
        "@proxy": [i18n("Proxy"), i18n("Connect through a proxy server"), "network-connect", "kcm_proxy", "ProxyPage"],
        "@media": [i18n("Removable media"), i18n("Mount USB sticks and drives by themselves"), "drive-removable-media-usb", "kcm_device_automounter", "MediaPage"],
        "@folders": [i18n("Folders"), i18n("Desktop, downloads, documents, pictures"), "folder", "kcm_desktoppaths", "FoldersPage"],
        "@webshortcuts": [i18n("Web search keywords"), i18n("Search sites with keywords like wp:"), "internet-web-browser", "kcm_webshortcuts", "WebShortcutsPage"],
        "@virtualkeyboard": [i18n("On-screen keyboard"), i18n("Keyboard on the screen for touch input"), "input-keyboard-virtual", "kcm_virtualkeyboard", "VirtualKeyboardPage"],
        "@remotedesktop": [i18n("Remote desktop"), i18n("Control this desktop from another computer"), "krfb", "kcm_krdpserver", "RemoteDesktopPage"],
        "@feedback": [i18n("Feedback"), i18n("Anonymous usage information for KDE"), "cloud-upload", "kcm_feedback", "FeedbackPage"],
        "@filesearch": [i18n("File search"), i18n("Index files and their contents"), "edit-find", "kcm_baloofile", "FileSearchPage"],
        "@tablet": [i18n("Drawing tablet"), i18n("Pen buttons, pressure, screen area"), "input-tablet", "kcm_tablet", "TabletPage"],
        "@touchscreen": [i18n("Touch screen"), i18n("Which screen a touch screen belongs to"), "input-touchscreen", "kcm_touchscreen", "TouchscreenPage"],
        "@thunderbolt": [i18n("Thunderbolt"), i18n("Allow Thunderbolt devices"), "preferences-desktop-thunderbolt", "kcm_bolt", "ThunderboltPage"],
        "@cameras": [i18n("Cameras"), i18n("Digital cameras on USB"), "camera-photo", "kcm_kamera", "CamerasPage"],
        "@colorprofiles": [i18n("Colour profiles"), i18n("Colour calibration of screens and printers"), "color-management", "kcm_colord", "ColorProfilesPage"],
        "@disks": [i18n("Drive health"), i18n("Warnings when a drive is about to fail"), "drive-harddisk", "kcm_disks", "DisksPage"],
        "@deviceactions": [i18n("Device actions"), i18n("What happens when a device is plugged in"), "document-open", "kcm_solid_actions", "DeviceActionsPage"],
        "@audiocd": [i18n("Audio CDs"), i18n("Ripping, encoders, track names"), "media-optical", "kcm_audiocd", "AudioCdPage"],
        "@hotspot": [i18n("Mobile hotspot"), i18n("Share the internet connection over Wi-Fi"), "network-wireless", "kcm_mobile_hotspot", "HotspotPage"],
        "@cellular": [i18n("Mobile network"), i18n("SIM, data, roaming, access points"), "network-mobile-100", "kcm_cellular_network", "CellularPage"],
        "@connection": [i18n("Connection preferences"), i18n("Uploads, FTP and timeouts for network folders"), "network-connect", "kcm_netpref", "ConnectionPrefsPage"],
        "@fontmanagement": [i18n("Font management"), i18n("Install, remove, turn on and off, preview"), "font", "kcm_fontinst", "FontManagementPage"],
        "@loginscreen": [i18n("Login screen"), i18n("Look and behaviour of the login screen"), "system-lock-screen", "kcm_sddm", "LoginScreenPage"],
        "@permissions": [i18n("App permissions"), i18n("What Flatpak and Snap apps may access"), "object-locked", "kcm_app-permissions", "AppPermissionsPage"],
        "@xwayland": [i18n("Legacy X11 apps"), i18n("Keys and windows older apps may see"), "window", "kcm_kwinxwayland", "LegacyAppsPage"],
        "@rendering": [i18n("Rendering"), i18n("How Qt Quick apps draw"), "configure", "kcm_qtquicksettings", "RenderingPage"],
        "@onlineaccounts": [i18n("Online accounts"), i18n("Accounts of web services for apps"), "cloud-upload", "kcm_kaccounts", "OnlineAccountsPage"],
        "@pushnotifications": [i18n("Push notifications"), i18n("Messages from servers to apps"), "notifications", "kcm_push_notifications", "PushNotificationsPage"],
        "@trash": [i18n("Trash"), i18n("Size limit and emptying the trash"), "user-trash", "kcm_trash", "TrashPage"]
    })

    readonly property var areas: [
        { id: "system", name: i18n("System"), icon: "computer", entries: [
            ["", "@display", "@sound", "@notifications", "@power", "@nightlight", "@multitasking"],
            [i18n("More"), "@remotedesktop", "@services", "@session", "@folders", "@about"]
        ]},
        { id: "devices", name: i18n("Bluetooth & devices"), icon: "network-bluetooth", entries: [
            ["", "@bluetooth", "@mouse", "@keyboard", "@controller", "@printers"],
            [i18n("More devices"), "@tablet", "@touchscreen", "@thunderbolt", "@cameras", "@colorprofiles"],
            [i18n("Drives and media"), "@media", "@deviceactions", "@disks", "@audiocd"]
        ]},
        { id: "network", name: i18n("Network & internet"), icon: "network-wireless", entries: [
            ["", "@network", "@proxy", "@hotspot", "@cellular", "@connection"]
        ]},
        { id: "appearance", name: i18n("Personalization"), icon: "draw-brush", entries: [
            [i18n("Look"), "@wallpaper", "@themes"],
            [i18n("Symbols and text"), "@fonts", "@fontmanagement"],
            [i18n("Start and lock"), "@lockscreen", "@splash", "@loginscreen", "@sounds"],
            [i18n("Effects"), "@effects"]
        ]},
        { id: "apps", name: i18n("Apps"), icon: "view-app-grid", entries: [
            ["", "@defaultapps", "@autostart", "@filetypes", "@permissions", "@webshortcuts"],
            [i18n("Windows"), "@windowrules", "@xwayland", "@rendering"]
        ]},
        { id: "accounts", name: i18n("Accounts"), icon: "user", entries: [
            ["", "@account", "@onlineaccounts", "@wallet"]
        ]},
        { id: "time", name: i18n("Time & language"), icon: "globe", entries: [
            ["", "@datetime", "@region", "@daynight"]
        ]},
        { id: "workspace", name: i18n("Desktop & windows"), icon: "user-desktop", entries: [
            ["", "@behavior", "@windows", "@screenedges", "@search"],
            [i18n("More"), "@shortcuts", "@activities", "@kwinscripts"]
        ]},
        { id: "accessibility", name: i18n("Accessibility"), icon: "preferences-desktop-accessibility-symbolic", entries: [
            ["", "@accessibility", "@virtualkeyboard"]
        ]},
        { id: "privacy", name: i18n("Privacy & security"), icon: "object-locked", entries: [
            ["", "@filesearch", "@history", "@feedback", "@pushnotifications", "@trash"]
        ]},
        { id: "update", name: i18n("Update"), icon: "update-none", entries: [
            ["", "@updates"]
        ]}
    ]

    // more words that find a page in the search (besides title and description)
    readonly property var keywords: ({
        "@display": i18n("monitor screen resolution refresh rate rotation orientation scaling brightness hdr night"),
        "@sound": i18n("audio speaker microphone volume headphones output input"),
        "@notifications": i18n("popups do not disturb alerts"),
        "@power": i18n("battery sleep suspend hibernate screen off energy saver performance"),
        "@nightlight": i18n("blue light colour temperature evening"),
        "@multitasking": i18n("virtual desktops snap tiling alt tab hot corners"),
        "@mouse": i18n("touchpad trackpad cursor scroll click acceleration pointer"),
        "@keyboard": i18n("layout language repeat caps lock num lock shortcuts typing"),
        "@network": i18n("wifi wi-fi ethernet vpn internet connection wireless"),
        "@bluetooth": i18n("wireless pair headphones devices"),
        "@printers": i18n("print scanner cups"),
        "@themes": i18n("dark mode light mode colours icons cursor style appearance accent"),
        "@wallpaper": i18n("background picture image slideshow desktop"),
        "@lockscreen": i18n("password sleep timeout screen saver"),
        "@account": i18n("user password avatar picture fingerprint login"),
        "@datetime": i18n("clock timezone time zone ntp calendar"),
        "@region": i18n("language locale format currency keyboard spelling"),
        "@fonts": i18n("typeface text size font smoothing antialiasing dpi"),
        "@accessibility": i18n("screen reader magnifier zoom contrast sticky keys bell"),
        "@updates": i18n("software upgrade packages firmware"),
        "@autostart": i18n("startup login boot apps scripts"),
        "@defaultapps": i18n("browser email mail music video terminal file manager open with"),
        "@shortcuts": i18n("hotkeys keybinding global shortcut"),
        "@windowrules": i18n("force size position window class"),
        "@about": i18n("computer name hostname version kernel memory processor graphics"),
        "@remotedesktop": i18n("rdp vnc remote control share screen"),
        "@wallet": i18n("passwords secrets keyring kwallet")
    })

    // a file path as a URL (spaces, # and % encoded) and back
    function fileUrl(path) {
        return "file://" + String(path).split("/").map(encodeURIComponent).join("/");
    }
    function localPath(url) {
        const p = String(url).replace(/^file:\/\//, "");
        try { return decodeURIComponent(p); } catch (e) { return p; }
    }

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
        map["kcm_breezedecoration"] = "@themes";
        map["kcm_klassydecoration"] = "@themes";
        map["kcm_colors"] = "@themes";
        map["kcm_cddb"] = "@audiocd";
        map["kcm_plasmalogin"] = "@loginscreen";
        map["kcm_animations"] = "@effects";
        map["kcm_kwintouchscreen"] = "@screenedges";
        map["kcm_plasmakeyboard"] = "@virtualkeyboard";
        map["kcm_mobile_power"] = "@power";
        map["kcm_mobile_wifi"] = "@network";
        map["kcm_mobile_wired"] = "@network";
        map["kcm_krunnersettings"] = "@search";
        map["kcm_about-distro"] = "@about";
        map["kcm_landingpage"] = "";
        return map;
    }

    // {id, title, description, icon, own, file} of an own page, or null;
    // a KDE module id ("kcm_mouse") gives the page that replaces it
    function entry(id) {
        if (!isOwn(id)) id = replaced[id] || "";
        const o = own[id];
        return o ? { id: id, title: o[0], description: o[1], icon: o[2], own: true, file: o[4] } : null;
    }
    function area(id) {
        return areas.find(a => a.id === id) || areas[0];
    }
    // [{name, entries: [entry]}] of an area
    function sections(areaId) {
        const a = area(areaId);
        const out = a.entries.map(list => ({
            name: list[0],
            entries: list.slice(1).map(entry).filter(e => e !== null)
        }));
        return out.filter(s => s.entries.length > 0);
    }
    // the area an own page (or the KDE module it replaces) belongs to
    function areaOf(id) {
        const target = isOwn(id) ? id : (replaced[id] || id);
        for (const a of areas)
            for (const list of a.entries)
                if (list.indexOf(target) > 0) return a.id;
        return "system";
    }
}
