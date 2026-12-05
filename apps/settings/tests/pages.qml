/*
    Drives the own pages like a user would (switches, lists, buttons) and
    checks that the change arrives where KDE keeps it. Run it only in a
    throw-away session (nested KWin, own D-Bus, own config folder), see
    tests/run.sh: it really changes the settings it touches. Pages that
    talk to system services (power mode, network, Bluetooth, time) are not
    driven here.

    REBREEZE_SETTINGS_TEST=…/pages.qml rebreeze-settings

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import ReBreeze.Settings

QQC2.ApplicationWindow {
    id: win
    width: 1200
    height: 800
    visible: true

    property int failed: 0
    property int passed: 0
    property var steps: []
    property var page: null

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    // the first item below root with this title (cards) or object name
    function find(root, title) {
        if (!root) return null;
        if (root.title === title && (root.switched || root.activated || root.clicked)) return root;
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        for (const k of kids) {
            const r = find(k, title);
            if (r) return r;
        }
        return null;
    }
    function open(file) {
        if (page) page.destroy();
        const c = Qt.createComponent("qrc:/qml/" + file);
        if (c.status !== Component.Ready) {
            check("load " + file, false, c.errorString());
            page = null;
            return null;
        }
        page = c.createObject(win.contentItem, { width: 1100, height: 760 });
        return page;
    }
    function card(title) {
        const c = find(page, title);
        if (!c) check("find card " + title, false);
        return c;
    }
    function screens() {
        return JSON.parse(Sys.run("kscreen-doctor", ["-j"]) || "{}").outputs.filter(o => o.enabled);
    }
    // the page loaded in a main window (an own page or a module page)
    function findLoaded(root) {
        if (!root) return null;
        const stack = [root.contentItem];
        while (stack.length > 0) {
            const it = stack.pop();
            if (it && it.objectName === "pageLoader") return it.item;
            for (let i = 0; it && i < it.children.length; ++i) stack.push(it.children[i]);
        }
        return null;
    }
    function vdm(prop) {
        return Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", "org.kde.KWin.VirtualDesktopManager", prop);
    }

    // steps run one after the other, each after a short pause so pages,
    // KWin and the config files can settle
    Timer {
        id: runner
        interval: 900
        repeat: true
        running: true
        property int index: 0
        onTriggered: {
            if (index >= win.steps.length) {
                stop();
                console.warn("RESULT", win.passed, "passed,", win.failed, "failed");
                Qt.exit(win.failed > 0 ? 1 : 0);
                return;
            }
            try {
                win.steps[index]();
            } catch (e) {
                win.check("step " + index, false, String(e));
            }
            index++;
        }
    }

    Component.onCompleted: steps = [
        // ---- Night light --------------------------------------------------
        () => { open("NightLightPage.qml"); card("Night light").switched(true); },
        () => {
            check("night light: config", Sys.read("kwinrc", "NightColor", "Active", false) === true);
            check("night light: KWin", Sys.prop("session", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.kde.KWin.NightLight", "enabled") === true);
            card("Schedule").activated("Times");
        },
        () => {
            check("night light: schedule", Sys.read("kwinrc", "NightColor", "Mode", "") === "Times");
            check("night light: hour cards shown", card("Turn on").visible === true);
            card("Turn on").activated("2000");
        },
        () => {
            check("night light: start time", String(Sys.read("kwinrc", "NightColor", "EveningBeginFixed", "")) === "2000");
            card("Night light").switched(false);
        },
        () => check("night light: off", Sys.read("kwinrc", "NightColor", "Active", true) === false),

        // ---- Notifications ------------------------------------------------
        () => { open("NotificationsPage.qml"); card("Do not disturb").switched(true); },
        () => {
            check("dnd on: config", Sys.read("plasmanotifyrc", "DoNotDisturb", "Until", "") !== "");
            check("dnd on: page", page.dnd === true);
            card("Position").activated("TopRight");
        },
        () => {
            check("popup position", Sys.read("plasmanotifyrc", "Notifications", "PopupPosition", "") === "TopRight");
            card("Hide pop-ups after").activated(10000);
            card("Do not disturb").switched(false);
        },
        () => {
            check("popup timeout", Sys.read("plasmanotifyrc", "Notifications", "PopupTimeout", 0) === 10000);
            check("dnd off", Sys.read("plasmanotifyrc", "DoNotDisturb", "Until", "") === "" && page.dnd === false);
        },

        // ---- Multitasking -------------------------------------------------
        () => {
            open("MultitaskingPage.qml");
            win.desktopsBefore = Number(vdm("count"));
            card("Add a desktop").clicked();
        },
        () => {
            check("desktop added", Number(vdm("count")) === win.desktopsBefore + 1, vdm("count"));
            check("page lists it", page.desktops.length === win.desktopsBefore + 1);
            const last = page.desktops[page.desktops.length - 1];
            page.desktopCall("setDesktopName", [last[1], "Test desk"]);
        },
        () => {
            const last = page.desktops[page.desktops.length - 1];
            check("desktop renamed", last[2] === "Test desk", last);
            page.desktopCall("removeDesktop", [last[1]]);
            card("Snap windows").switched(false);
        },
        () => {
            check("desktop removed", Number(vdm("count")) === win.desktopsBefore);
            check("snapping off", Sys.read("kwinrc", "Windows", "ElectricBorderTiling", true) === false);
            card("Task switcher (Alt+Tab)").activated("big_icons");
            card("Snap windows").switched(true);
        },
        () => check("task switcher", Sys.read("kwinrc", "TabBox", "LayoutName", "") === "big_icons"),

        // ---- Display (the nested KWin's virtual screen) -------------------
        () => {
            open("DisplayPage.qml");
            win.scaleBefore = screens()[0].scale;
            card("Scale").activated(1.25);
        },
        () => {
            check("scale applied", Math.abs(screens()[0].scale - 1.25) < 0.01, screens()[0].scale);
            check("asks to keep", page.countdown > 0 && page.countdown <= 15, page.countdown);
            page.undo();
        },
        () => {
            check("scale reverted", Math.abs(screens()[0].scale - win.scaleBefore) < 0.01, screens()[0].scale);
            const sizes = page.sizes;
            win.modeBefore = page.mode.id;
            const other = sizes.find(s => s.width !== page.mode.size.width);
            win.otherSize = other ? other.width + "x" + other.height : "";
            if (other) card("Display resolution").activated(win.otherSize);
        },
        () => {
            if (win.otherSize !== "") {
                const m = page.modeOf(screens()[0]);
                check("resolution applied", m.size.width + "x" + m.size.height === win.otherSize, m.name);
                page.keep();
                check("kept", page.countdown === 0);
                page.risky(["output." + screens()[0].name + ".mode." + win.modeBefore], []);
                page.keep();
            }
        },
        () => {
            if (win.otherSize !== "") check("resolution back", screens()[0].currentModeId === win.modeBefore);
            card("Display orientation").activated(2);
        },
        () => {
            check("rotated", screens()[0].rotation === 2, screens()[0].rotation);
            // the timer runs out: undone by itself
            page.countdown = 1;
        },
        () => {},
        () => check("rotation undone after time-out", screens()[0].rotation === 1, screens()[0].rotation),

        // ---- Keyboard -----------------------------------------------------
        () => {
            open("KeyboardPage.qml");
            win.layoutsBefore = page.layouts.length;
            card("Num Lock at login").activated(1);
            page.saveLayouts(page.layouts.concat([["us", "", ""]]));
        },
        () => {},
        () => {
            check("num lock", Sys.read("kcminputrc", "Keyboard", "NumLock", -1) === 1);
            check("layout list written", String(Sys.read("kxkbrc", "Layout", "LayoutList", "")).split(",").indexOf("us") >= 0);
            check("KWin has the new layout", page.layouts.length === win.layoutsBefore + 1, page.layouts);
            card("Repeat a held key").switched(false);
        },
        () => {
            check("key repeat off", Sys.read("kcminputrc", "Keyboard", "KeyRepeat", "") === "nothing");
            check("repeat sliders hidden", card("Delay before repeating").visible === false);
            card("Repeat a held key").switched(true);
        },

        // ---- Lock screen --------------------------------------------------
        () => { open("LockScreenPage.qml"); card("Lock after").activated(10); card("Ask for the password").activated(0); },
        () => {
            check("lock timeout", Sys.read("kscreenlockerrc", "Daemon", "Timeout", 0) === 10);
            check("password at once", Sys.read("kscreenlockerrc", "Daemon", "LockGrace", -1) === 0);
            card("Lock automatically").switched(false);
        },
        () => {
            check("autolock off", Sys.read("kscreenlockerrc", "Daemon", "Autolock", true) === false);
            check("timeout hidden", card("Lock after").visible === false);
        },

        // ---- Power (only the config, not the power mode) ------------------
        () => { open("PowerPage.qml"); card("Dim the screen after").activated(0); card("Put the PC to sleep after").activated(1800); },
        () => {
            check("dim never", Sys.read("powerdevilrc", "AC/Display", "DimDisplayWhenIdle", true) === false && page.dimValue === 0);
            check("sleep 30 min", Sys.read("powerdevilrc", "AC/SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", 0) === 1800 && page.sleepValue === 1800);
            card("When I press the power button").activated(8);
        },
        () => check("power button", Sys.read("powerdevilrc", "AC/SuspendAndShutdown", "PowerButtonAction", 0) === 8),

        // ---- Autostart ----------------------------------------------------
        () => {
            const file = Sys.configPath() + "/autostart/rebreeze-test.desktop";
            Sys.write(file, "Desktop Entry", "Type", "Application");
            Sys.write(file, "Desktop Entry", "Name", "ReBreeze test entry");
            Sys.write(file, "Desktop Entry", "Exec", "true");
            open("AutostartPage.qml");
        },
        () => card("ReBreeze test entry").switched(false),
        () => {
            check("autostart off", Sys.read(Sys.configPath() + "/autostart/rebreeze-test.desktop", "Desktop Entry", "Hidden", false) === true);
            check("autostart page shows off", card("ReBreeze test entry").isOn === false);
        },

        // ---- Default apps -------------------------------------------------
        () => {
            open("DefaultAppsPage.qml");
            const apps = Sys.appsFor("text/plain");
            win.textApp = apps.length > 0 ? apps[apps.length - 1].id : "";
            if (win.textApp !== "") Sys.setDefaultApp(["text/plain"], win.textApp);
        },
        () => {
            if (win.textApp !== "")
                check("default text app", String(Sys.read("mimeapps.list", "Default Applications", "text/plain", "")).indexOf(win.textApp + ".desktop") === 0);
        },

        // ---- Themes (colour scheme, in the throw-away config) -------------
        () => {
            open("ThemesPage.qml");
            check("themes: schemes listed", page.schemes.length > 0);
            check("themes: icon themes listed", page.icons.length > 0, page.icons);
            check("themes: cursors listed", page.cursors.length > 0);
            check("themes: icon preview found", Sys.themeIcon("breeze", "folder") !== "");
            check("themes: global themes listed", page.globals.length > 0 && page.globals.some(g => g.preview !== ""));
            check("themes: plasma styles listed", page.plasmaStyles.length > 0);
            const other = page.schemes.find(s => s.id !== page.currentScheme);
            win.schemeTarget = other ? other.id : "";
            if (other) Desktop.setColorScheme(other.id);
        },
        () => {},
        () => {
            Sys.touch();
            if (win.schemeTarget !== "")
                check("colour scheme applied", Sys.read("kdeglobals", "General", "ColorScheme", "") === win.schemeTarget, Sys.read("kdeglobals", "General", "ColorScheme", ""));
        },

        // ---- Accessibility (KWin effects and kaccessrc) -------------------
        () => { open("AccessibilityPage.qml"); card("Zoom").switched(!page.effectOn("zoom")); win.zoomWas = !page.effectOn("zoom"); },
        () => {
            check("zoom effect switched", page.effectOn("zoom") === !win.zoomWas, page.loaded);
            check("zoom kept in kwinrc", Sys.read("kwinrc", "Plugins", "zoomEnabled", win.zoomWas) === !win.zoomWas);
            card("Colour filters").switched(true);
        },
        () => {
            check("colour filter on", page.effectOn("colorblindnesscorrection"), page.loaded);
            check("filter choice shown", card("Filter").visible === true);
            card("Filter").activated(2);
            card("Sticky keys").switched(true);
            card("Animations").switched(false);
        },
        () => {
            check("filter mode", Sys.read("kwinrc", "Effect-colorblindnesscorrection", "Mode", 0) === 2);
            check("sticky keys", Sys.read("kaccessrc", "Keyboard", "StickyKeys", false) === true);
            check("animations off", Number(Sys.read("kdeglobals", "KDE", "AnimationDurationFactor", 1)) === 0);
            card("Colour filters").switched(false);
            card("Animations").switched(true);
        },
        () => {
            check("colour filter off", !page.effectOn("colorblindnesscorrection"));
            check("animations back", Number(Sys.read("kdeglobals", "KDE", "AnimationDurationFactor", 1)) > 0);
        },

        // ---- Fonts (kdeglobals of the throw-away config) ------------------
        () => {
            open("FontsPage.qml");
            win.sizeBefore = Number(page.main[1]);
            page.setSize(win.sizeBefore + 2);
        },
        () => {
            check("font size", Number(page.main[1]) === win.sizeBefore + 2, page.main);
            check("fixed font moved too", Number(page.fixed[1]) >= 8);
            const other = page.families.find(f => f !== page.main[0]);
            win.familyTarget = other || "";
            if (other) page.setFamily(other);
            card("Hinting").activated("hintfull");
        },
        () => {
            if (win.familyTarget !== "") check("font family", page.main[0] === win.familyTarget && page.fontOf("WM", "activeFont", "")[0] === win.familyTarget);
            check("hinting", Sys.read("kdeglobals", "General", "XftHintStyle", "") === "hintfull");
            check("fixed-width list", page.fixedFamilies.length > 0 && page.fixedFamilies.length < page.families.length);
        },

        // ---- Background (lists only: applying needs plasmashell) ----------
        () => {
            open("WallpaperPage.qml");
            check("wallpapers listed", page.walls.length > 0);
            check("wallpaper previews exist", page.walls.every(w => Sys.exists(w.preview)));
        },

        // ---- Printers (read only) -----------------------------------------
        () => {
            open("PrintersPage.qml");
            const cups = Sys.run("env", ["LC_ALL=C", "lpstat", "-p"]).split("\n").filter(l => l.startsWith("printer ")).length;
            check("printers listed like lpstat", page.printers.length === cups, [page.printers.length, cups]);
            check("printer states readable", page.printers.every(p => page.stateText(p) !== ""));
        },
        // ---- Themes: windows ----------------------------------------------
        () => {
            open("ThemesPage.qml");
            check("app styles listed", page.widgetStyles.length > 0);
            check("window frames listed", page.decorations.length > 0 && page.currentDecoration !== "", page.decorations);
        },

        // ---- System pages, read only: they must show what the system says -
        // (nothing is switched here: these talk to the real system services)
        () => {
            open("DateTimePage.qml");
            const td = Sys.run("timedatectl", ["show", "-p", "Timezone", "-p", "NTP"]);
            check("time zone shown", td.indexOf("Timezone=" + page.zone + "\n") >= 0, [page.zone, td]);
            check("automatic time shown", td.indexOf("NTP=" + (page.ntp ? "yes" : "no")) >= 0, [page.ntp, td]);
            check("time zone list", page.zones.indexOf(page.zone) >= 0);
        },
        () => {
            open("AboutPage.qml");
            const pretty = Sys.run("hostnamectl", ["hostname", "--pretty"]).trim();
            const host = Sys.run("hostnamectl", ["hostname", "--static"]).trim();
            check("device name shown", page.deviceName === (pretty || host), [page.deviceName, pretty, host]);
        },
        () => {
            open("PowerPage.qml");
            // busctl as an independent reader of the same property
            const m = Sys.run("busctl", ["get-property", "org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles",
                                         "org.freedesktop.UPower.PowerProfiles", "ActiveProfile"]).match(/"(.*)"/);
            const ppd = m ? m[1] : "";
            check("power modes listed", ppd === "" || page.profiles.length > 0, page.profiles);
            check("power mode shown", page.activeProfile === ppd, [page.activeProfile, ppd]);
        },
        () => open("BluetoothPage.qml"),
        () => {
            const show = Sys.hasProgram("bluetoothctl") ? Sys.run("bluetoothctl", ["show"]) : "";
            const powered = /Powered: yes/.test(show);
            check("bluetooth state shown", page.on === powered, [page.on, powered]);
            open("NetworkPage.qml");
        },
        () => {},
        () => {
            const active = Sys.run("nmcli", ["-t", "-f", "NAME,TYPE", "connection", "show", "--active"]).split("\n")
                .filter(l => /:(802-3-ethernet|802-11-wireless|vpn|wireguard)$/.test(l)).map(l => l.replace(/:[^:]*$/, "").replace(/\\:/g, ":"));
            check("active connections counted", page.activeCount === active.length, [page.activeCount, active]);
            for (const name of active) check("connection card " + name, find(page, name) !== null);
        },

        // ---- Keyboard shortcuts (own kglobalaccel on the private bus) -----
        () => {
            open("ShortcutsPage.qml");
            check("shortcuts listed", page.all.length > 0 && page.components.length > 0, page.all.length);
            win.shortcut = page.all.find(s => s.keys.length > 0) || null;
            if (win.shortcut) win.shortcutBefore = win.shortcut.keys.slice();
            if (win.shortcut) page.set(win.shortcut, ["Meta+Alt+Shift+F12"]);
        },
        () => {
            if (!win.shortcut) return;
            const now = page.all.find(s => s.component === win.shortcut.component && s.action === win.shortcut.action);
            check("shortcut changed", now && now.keys[0] === "Meta+Alt+Shift+F12", now);
            page.query = "Meta+Alt+Shift+F12";
            check("search finds it by keys", page.shown.length === 1 && page.shown[0].action === win.shortcut.action, page.shown.length);
            page.query = "";
            page.set(win.shortcut, win.shortcutBefore);
        },
        () => {
            if (!win.shortcut) return;
            const now = page.all.find(s => s.component === win.shortcut.component && s.action === win.shortcut.action);
            check("shortcut back", now && now.keys.join() === win.shortcutBefore.join(), now);
            check("shortcuts kept in kglobalshortcutsrc", Sys.exists(Sys.configPath() + "/kglobalshortcutsrc"));
        },

        // ---- Window scripts (nested KWin) ---------------------------------
        () => {
            open("KWinScriptsPage.qml");
            check("window scripts listed", page.scripts.length > 0);
            win.script = page.scripts.find(s => s.id === "minimizeall") || page.scripts[0] || null;
            if (win.script) { win.scriptWas = page.isOn(win.script); page.setOn(win.script, !win.scriptWas); }
        },
        () => {
            if (!win.script) return;
            check("script switched", page.isOn(win.script) === !win.scriptWas && page.loaded(win.script) === !win.scriptWas, [page.isOn(win.script), page.loaded(win.script)]);
            page.setOn(win.script, win.scriptWas);
        },
        () => { if (win.script) check("script back", page.loaded(win.script) === win.scriptWas); },

        // ---- File types ---------------------------------------------------
        () => {
            open("FileTypesPage.qml");
            check("common file types", page.shown.length > 5 && page.shown.some(m => m.name === "application/pdf"));
            page.query = ".md";
            check("search by ending", page.shown.some(m => m.name === "text/markdown"), page.shown.map(m => m.name));
            page.query = "";
            const apps = Sys.appsFor("text/markdown");
            win.mdApp = apps.length > 0 ? apps[0].id : "";
            if (win.mdApp !== "") Sys.setDefaultApp(["text/markdown"], win.mdApp);
        },
        () => {
            if (win.mdApp !== "")
                check("file type app saved", String(Sys.read("mimeapps.list", "Default Applications", "text/markdown", "")).indexOf(win.mdApp + ".desktop") === 0);
        },

        // ---- Window rules (kwinrulesrc of the throw-away config) -----------
        () => {
            open("WindowRulesPage.qml");
            win.rulesBefore = page.ids.length;
            win.ruleId = page.addRule("Test rule", "rebreeze-test-app", [0, 2]);
        },
        () => {
            check("rule added", page.ids.length === win.rulesBefore + 1 && page.ids.indexOf(win.ruleId) >= 0, page.ids);
            check("rule effects", page.effects(win.ruleId).length === 2, page.effects(win.ruleId));
            check("KWin keeps the rule", Sys.readFile(Sys.configPath() + "/kwinrulesrc").indexOf("decorationpolicy=none") >= 0);
            check("rule card", find(page, "Test rule") !== null);
            check("rule written", Sys.read("kwinrulesrc", win.ruleId, "aboverule", 0) === 2 && Sys.read("kwinrulesrc", win.ruleId, "wmclass", "") === "rebreeze-test-app");
            page.removeRule(win.ruleId);
        },
        () => {
            check("rule removed", page.ids.length === win.rulesBefore && Sys.groups("kwinrulesrc").indexOf(win.ruleId) < 0, Sys.groups("kwinrulesrc"));
        },

        // ---- General behaviour and windows (kwinrc, kdeglobals) -----------
        () => {
            open("BehaviorPage.qml");
            card("Clicking files or folders").activated(true);
            card("Animation speed").activated(0.5);
            card("Show volume and brightness changes").switched(false);
            card("Touch mode").activated("off");
        },
        () => {
            check("single click", Sys.read("kdeglobals", "KDE", "SingleClick", false) === true);
            check("animation speed", Number(Sys.read("kdeglobals", "KDE", "AnimationDurationFactor", "1")) === 0.5 && find(page, "Animation speed").value === 0.5);
            check("OSD off", Sys.read("plasmarc", "OSD", "Enabled", true) === false);
            check("touch mode", String(Sys.read("kwinrc", "Input", "TabletMode", "")) === "off");
            card("Animation speed").activated(1);
            card("Show volume and brightness changes").switched(true);
        },
        () => {
            check("animation speed back to default", Sys.read("kdeglobals", "KDE", "AnimationDurationFactor", "unset") === "unset");
            open("WindowsPage.qml");
            card("Activate a window").activated("FocusFollowsMouse");
            card("Double click").activated("Shade");
            card("Where new windows open").activated("Centered");
        },
        () => {
            check("focus policy", String(Sys.read("kwinrc", "Windows", "FocusPolicy", "")) === "FocusFollowsMouse");
            check("titlebar double click", String(Sys.read("kwinrc", "Windows", "TitlebarDoubleClickCommand", "")) === "Shade");
            check("placement", String(Sys.read("kwinrc", "Windows", "Placement", "")) === "Centered");
            check("focus card follows", page.activation === "FocusFollowsMouse", page.activation);
        },

        // ---- Screen edges ---------------------------------------------------
        () => {
            open("ScreenEdgesPage.qml");
            page.setAction(page.corners[0], "None");
            page.setAction(page.corners[1], "Overview");
            page.setAction(page.corners[3], "ShowDesktop");
        },
        () => {
            check("overview edge moved", String(Sys.read("kwinrc", "Effect-overview", "BorderActivate", "")) === "1", Sys.read("kwinrc", "Effect-overview", "BorderActivate", ""));
            check("corner actions", page.actionOf(page.corners[0]) === "None" && page.actionOf(page.corners[1]) === "Overview" && page.actionOf(page.corners[3]) === "ShowDesktop");
            check("show desktop corner", String(Sys.read("kwinrc", "ElectricBorders", "BottomRight", "")) === "ShowDesktop");
            page.setAction(page.corners[1], "None");
        },
        () => {
            check("no overview edge", String(Sys.read("kwinrc", "Effect-overview", "BorderActivate", "")) === "9");
            page.setAction(page.corners[0], "Overview");
        },
        () => check("overview edge without the none marker", String(Sys.read("kwinrc", "Effect-overview", "BorderActivate", "")) === "7", Sys.read("kwinrc", "Effect-overview", "BorderActivate", "")),

        // ---- Search, language, session, updates, history, sounds ----------
        () => {
            open("SearchSettingsPage.qml");
            card("History").activated("Disabled");
            open("RegionPage.qml");
            page.setFormat("LC_TIME", "en_GB.UTF-8");
            open("SessionPage.qml");
            card("Which apps open").activated("restoreSavedSession");
        },
        () => {
            check("search history", String(Sys.read("krunnerrc", "General", "historyBehavior", "")) === "Disabled");
            check("time format", String(Sys.read("plasma-localerc", "Formats", "LC_TIME", "")) === "en_GB.UTF-8");
            check("login mode", page.mode === "restoreSavedSession" && String(Sys.read("ksmserverrc", "General", "loginMode", "")) === "restoreSavedSession");
            check("save card shown", card("Save the apps open now").visible === true);
            open("RegionPage.qml");
            page.setFormat("LC_TIME", "");
        },
        () => {
            check("time format like the region", Sys.read("plasma-localerc", "Formats", "LC_TIME", "unset") === "unset");
            open("UpdatesPage.qml");
            card("Remind me of updates").activated(2592000);
            card("Apply system updates when restarting").switched(true);
            open("HistoryPage.qml");
            card("Keep the history for").activated(6);
            card("Remember recently used files and apps").switched(false);
            open("SoundThemePage.qml");
            card("Play system sounds").switched(false);
        },
        () => {
            check("update reminder", Sys.read("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", 0) === 2592000);
            check("offline updates", Sys.read("discoverrc", "Software", "UseOfflineUpdates", false) === true);
            check("history kept", Sys.read("kactivitymanagerd-pluginsrc", "Plugin-org.kde.ActivityManager.Resources.Scoring", "keep-history-for", 0) === 6);
            check("history off", Sys.read("kactivitymanagerd-pluginsrc", "Plugin-org.kde.ActivityManager.Resources.Scoring", "what-to-remember", 0) === 2
                  && Sys.read("kdeglobals", "RecentDocuments", "UseRecent", true) === false);
            check("system sounds off", Sys.read("kdeglobals", "Sounds", "Enable", true) === false);
            check("sound themes listed", page.themes !== undefined && page.themes.length > 0, page.themes);
        },

        // ---- Desktop effects (nested KWin) ----------------------------------
        () => {
            open("EffectsPage.qml");
            check("effects known", page.known.length > 0 && page.single.length > 0, page.known.length);
            win.effectWas = page.loaded("wobblywindows");
            page.setOn("wobblywindows", !win.effectWas);
            win.minimiseWas = page.chosen(page.minimise);
            page.choose(page.minimise, "magiclamp");
        },
        () => {
            check("effect switched", page.loaded("wobblywindows") === !win.effectWas && Sys.read("kwinrc", "Plugins", "wobblywindowsEnabled", win.effectWas) === !win.effectWas);
            check("only one minimise effect", page.loaded("magiclamp") && !page.loaded("squash") && page.chosen(page.minimise) === "magiclamp");
            page.setOn("wobblywindows", win.effectWas);
            page.choose(page.minimise, win.minimiseWas);
        },
        () => {
            check("effect back", page.loaded("wobblywindows") === win.effectWas);
            check("minimise effect back", page.chosen(page.minimise) === win.minimiseWas, page.chosen(page.minimise));
        },

        // ---- Day and night, start screen, wallet ---------------------------
        () => {
            open("DayNightPage.qml");
            check("global themes listed", page.themes.length > 0);
            card("Switch between light and dark by itself").switched(true);
            card("When night begins").activated("Times");
        },
        () => {
            check("automatic light and dark", Sys.read("kdeglobals", "KDE", "AutomaticLookAndFeel", false) === true);
            check("night hours shown", card("Night begins").visible === true);
            card("Night begins").activated("21:30:00");
        },
        () => {
            check("night begins written", String(Sys.read("knighttimerc", "Times", "SunsetStart", "")) === "21:30:00");
            open("SplashPage.qml");
            check("start screens listed", page.themes.length > 0);
            page.choose("None");
        },
        () => {
            check("no start screen", page.current === "None" && String(Sys.read("ksplashrc", "KSplash", "Engine", "")) === "none");
            if (page.themes.length > 0) page.choose(page.themes[0].id);
        },
        () => {
            if (page.themes.length > 0) check("start screen chosen", page.current === page.themes[0].id && String(Sys.read("ksplashrc", "KSplash", "Engine", "")) === "KSplashQML");
            open("WalletPage.qml");
            card("Close the wallet when it is not used").switched(true);
            card("Close after").activated(30);
        },
        () => check("wallet closes after 30 minutes", Sys.read("kwalletrc", "Wallet", "Close When Idle", false) === true && Sys.read("kwalletrc", "Wallet", "Idle Timeout", 0) === 30),

        // ---- Background services and activities (private bus) -------------
        () => {
            open("ServicesPage.qml");
            check("background services listed", page.modules.length > 5, page.modules.length);
        },
        () => {
            open("ActivitiesPage.qml");
            win.activitiesBefore = page.activities.length;
            win.activity = win.activitiesBefore > 0 ? page.add("Test activity") : "";
        },
        () => {
            if (win.activitiesBefore === 0) return;   // no activity manager on this bus
            check("activity added", page.activities.length === win.activitiesBefore + 1 && page.activities.some(a => a.name === "Test activity"));
            page.rename(win.activity, "Renamed activity");
        },
        () => {
            if (win.activitiesBefore === 0) return;
            check("activity renamed", page.activities.some(a => a.id === win.activity && a.name === "Renamed activity"));
            page.remove(win.activity);
        },
        () => { if (win.activitiesBefore > 0) check("activity removed", page.activities.length === win.activitiesBefore); },

        // ---- Proxy, media, folders, web keywords, keyboard, feedback --------
        () => {
            open("ProxyPage.qml");
            card("Use a proxy server").switched(true);
            page.setManual("httpProxy", "http://proxy.test", "3128");
            open("MediaPage.qml");
            card("When plugged in").switched(true);
            open("WebShortcutsPage.qml");
            check("search providers listed", page.providers.length > 10, page.providers.length);
            card("Character after the keyword").activated(" ");
            open("FeedbackPage.qml");
            page.levels.length;
            Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", 16);
        },
        () => {
            check("manual proxy", Sys.read("kioslaverc", "Proxy Settings", "ProxyType", 0) === 1
                  && String(Sys.read("kioslaverc", "Proxy Settings", "httpProxy", "")) === "http://proxy.test 3128");
            check("automount on plug", Sys.read("kded_device_automounterrc", "General", "AutomountOnPlugin", false) === true
                  && Sys.read("kded_device_automounterrc", "General", "AutomountEnabled", false) === true);
            check("keyword delimiter", String(Sys.read("kuriikwsfilterrc", "General", "KeywordDelimiter", "")) === " ");
            check("feedback level shown", page.level === 16);
            open("ProxyPage.qml");
            check("proxy fields read back", page.split("httpProxy")[1] === "3128");
            card("Use a proxy server").switched(false);
            open("MediaPage.qml");
            card("When plugged in").switched(false);
        },
        () => {
            check("no proxy", Sys.read("kioslaverc", "Proxy Settings", "ProxyType", 1) === 0);
            check("automount off", Sys.read("kded_device_automounterrc", "General", "AutomountEnabled", true) === false);
            open("FoldersPage.qml");
            win.folderWas = page.path("TEMPLATES");
            page.setPath("TEMPLATES", Sys.configPath());
        },
        () => {
            check("templates folder changed", page.path("TEMPLATES") === Sys.configPath(), page.path("TEMPLATES"));
            check("kept in the throw-away config", Sys.readFile(Sys.configPath() + "/user-dirs.dirs").indexOf("XDG_TEMPLATES_DIR") >= 0);
            open("VirtualKeyboardPage.qml");
            check("on-screen keyboards listed", page.keyboards.length >= 0);
            if (page.keyboards.length > 0) page.choose(page.keyboards[0].value);
        },
        () => {
            open("VirtualKeyboardPage.qml");
            if (page.keyboards.length > 0) check("on-screen keyboard chosen", page.current === page.keyboards[0].value);
            page.choose("");
            open("RemoteDesktopPage.qml");
            // only the config: the service belongs to the real user session
            if (!page.running) card("Sign in with your own account").switched(true);
        },
        () => {
            if (!page.running) check("remote sign-in with own account", Sys.read("krdpserverrc", "General", "SystemUserEnabled", false) === true && page.canSignIn);
        },

        // ---- The main window: back and forward, modules without Apply ------
        () => {
            const c = Qt.createComponent("qrc:/qml/Main.qml");
            win.main = c.status === Component.Ready ? c.createObject(null) : null;
            check("main window", win.main !== null, c.errorString());
            if (!win.main) return;
            win.main.openCategory("devices");
            win.main.openModule("@mouse");
            win.main.openModule("@keyboard");
        },
        () => {
            const m = win.main; if (!m) return;
            check("history kept", m.page === "@keyboard" && m.history.length === 3 && m.canGoBack, m.history);
            m.goBack();
        },
        () => {
            const m = win.main; if (!m) return;
            check("back to the previous page", m.page === "@mouse" && m.canGoForward, m.page);
            m.goForward();
        },
        () => {
            const m = win.main; if (!m) return;
            check("forward again", m.page === "@keyboard" && !m.canGoForward, m.page);
            m.goBack(); m.goBack();
        },
        () => {
            const m = win.main; if (!m) return;
            check("back to the overview", m.area === "devices" && m.page === "", [m.area, m.page]);
            m.openModule("@shortcuts");
        },
        () => {
            const m = win.main; if (!m) return;
            const item = win.findLoaded(m);
            if (!item) { check("shortcuts page loaded", false); return; }
            item.component = item.components.length > 0 ? item.components[0].component : "";
            check("inner back offered", item.component === "" || (item.innerBack && m.canGoBack));
            m.goBack();
            check("inner back first", m.page === "@shortcuts" && item.component === "", [m.page, item.component]);
            m.openModule("kcm_autostart", true);
        },
        () => {
            const m = win.main; if (!m) return;
            const item = win.findLoaded(m);
            check("autostart module loaded", item && item.kcm !== null && !item.hasApply, item ? item.hasApply : null);
            if (item && item.kcm) item.kcm.needsSave = true;
            win.loadedModule = item;
        },
        () => {
            const item = win.loadedModule; if (!item || !item.kcm) return;
            check("module without Apply saves itself", item.kcm.needsSave === false && item.dirty === false);
            win.main.openModule("kcm_kwinoptions", true);
        },
        () => {
            const item = win.findLoaded(win.main);
            check("module with Apply", item && item.kcm !== null && item.hasApply);
            if (!item || !item.kcm) return;
            item.kcm.needsSave = true;
            check("Apply bar for unsaved changes", item.dirty === true);
            item.kcm.needsSave = false;
            win.main.destroy();
            win.main = null;
        },

        // ---- Every own page loads -----------------------------------------
        () => {
            for (const f of ["SoundPage.qml", "ControllerPage.qml", "MousePage.qml", "AboutPage.qml", "AccountPage.qml",
                             "DateTimePage.qml", "NetworkPage.qml", "BluetoothPage.qml", "FileSearchPage.qml", "SystemPage.qml",
                             "PersonalizationPage.qml"])
                check("loads " + f, open(f) !== null);
        }
    ]
    property int desktopsBefore: 0
    property real scaleBefore: 1
    property string modeBefore: ""
    property string otherSize: ""
    property int layoutsBefore: 0
    property string textApp: ""
    property string schemeTarget: ""
    property bool zoomWas: false
    property real sizeBefore: 10
    property string familyTarget: ""
    property var shortcut: null
    property var shortcutBefore: []
    property var script: null
    property bool scriptWas: false
    property string mdApp: ""
    property int rulesBefore: 0
    property string ruleId: ""
    property bool effectWas: false
    property string minimiseWas: ""
    property int activitiesBefore: 0
    property string activity: ""
    property string folderWas: ""
    property var main: null
    property var loadedModule: null
}
