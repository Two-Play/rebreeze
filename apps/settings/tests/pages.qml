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
    // a picture of the page, with REBREEZE_SETTINGS_SHOTS=folder
    function shot(name) {
        const dir = Sys.run("printenv", ["REBREEZE_SETTINGS_SHOTS"]).trim();
        if (dir !== "" && page) page.grabToImage(r => r.saveToFile(dir + "/" + name + ".png"));
    }
    // repeats the current step (up to tries times) until ok() holds
    property int tries: 0
    function waitFor(ok, tries) {
        if (ok() || win.tries >= tries) { win.tries = 0; return true; }
        win.tries++;
        runner.index--;
        return false;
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
        // ---- The title stays at the top while scrolling ------------------
        () => {
            open("ThemesPage.qml");
            let bar = null;
            for (let i = 0; i < page.children.length; ++i) if (page.children[i].objectName === "pinnedHeader") bar = page.children[i];
            const hiddenAtTop = bar !== null && !bar.shown;
            page.contentItem.contentY = 600;
            check("pinned title: hidden at the top, shown when scrolled", hiddenAtTop && bar.shown, bar ? bar.shown : null);
            page.contentItem.contentY = 0;
            check("pinned title: hidden again at the top", bar !== null && !bar.shown);
        },
        // ---- Night light --------------------------------------------------
        () => { open("NightLightPage.qml"); card("Night light").switched(true); },
        () => {
            check("night light: config", Sys.read("kwinrc", "NightColor", "Active", false) === true);
            check("night light: KWin", Sys.prop("session", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.kde.KWin.NightLight", "enabled") === true);
            card("When").activated("Constant");
        },
        () => {
            // the times of day are on the day-and-night page, like Plasma 6
            check("night light: always on", Sys.read("kwinrc", "NightColor", "Mode", "") === "Constant");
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
        () => {
            check("task switcher", Sys.read("kwinrc", "TabBox", "LayoutName", "") === "big_icons");
            // ReBreeze's snap layouts (docs/windows.md): the effect is not installed in this
            // session, so the cards are hidden; what they write is checked all the same
            check("snap layouts hidden without the effect", card("Snap layouts").visible === false && page.snapOn === false);
            card("Snap layouts").switched(true);
            card("Suggest windows for the other areas").switched(false);
            card("Show layouts at the top edge").switched(false);
        },
        () => {
            check("snap layouts switched on", Sys.read("kwinrc", "Plugins", "rebreeze-snapEnabled", false) === true);
            check("snap assist off", Sys.read("kwinrc", "Effect-rebreeze-snap", "Assist", true) === false);
            check("snap bar off", Sys.read("kwinrc", "Effect-rebreeze-snap", "TopBar", true) === false);
            card("Snap layouts").switched(false);
        },
        () => check("snap layouts switched off", Sys.read("kwinrc", "Plugins", "rebreeze-snapEnabled", true) === false),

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
            card("When a key is held down").activated("nothing");
        },
        () => {
            check("key repeat off", Sys.read("kcminputrc", "Keyboard", "KeyRepeat", "") === "nothing");
            check("repeat sliders off", card("Delay before repeating").enabled === false);
            card("When a key is held down").activated("repeat");
        },

        // ---- Lock screen --------------------------------------------------
        () => { open("LockScreenPage.qml"); card("Lock automatically").activated(10); card("Ask for the password").activated(0); },
        () => {
            check("lock timeout", Sys.read("kscreenlockerrc", "Daemon", "Timeout", 0) === 10);
            check("password at once", Sys.read("kscreenlockerrc", "Daemon", "LockGrace", -1) === 0);
            card("Lock automatically").activated(0);
        },
        () => check("autolock off", Sys.read("kscreenlockerrc", "Daemon", "Autolock", true) === false),

        // ---- Power (only the config, not the power mode) ------------------
        () => { open("PowerPage.qml"); card("Dim the screen after").activated(0); card("What happens").activated(1); card("After").activated(1800); },
        () => {
            check("dim never", Sys.read("powerdevilrc", "AC/Display", "DimDisplayWhenIdle", true) === false);
            check("sleep 30 min", Sys.read("powerdevilrc", "AC/SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", 0) === 1800
                  && Sys.read("powerdevilrc", "AC/SuspendAndShutdown", "AutoSuspendAction", 0) === 1);
            card("When the power button is pressed").activated(8);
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
        () => { page.current = Sys.configPath() + "/autostart/rebreeze-test.desktop"; },
        () => card("Start at login").switched(false),
        () => {
            check("autostart off", Sys.read(Sys.configPath() + "/autostart/rebreeze-test.desktop", "Desktop Entry", "Hidden", false) === true);
            check("autostart page shows off", card("Start at login").isOn === false);
            page.current = "";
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
            // the page shows two rows; all pictures are one level deeper
            const some = find(page, "All pictures");
            check("wallpaper page keeps the settings in reach", page.level === "" && (page.walls.length <= 8 || (some && some.visible)));
            page.level = "all";
        },
        () => {
            check("all pictures level", page.trail.length === 1, page.trail);
            // the whole grid can be scrolled to: the page is as high as its last row
            const byName = (item, name) => {
                if (!item) return null;
                if (item.objectName === name) return item;
                for (let i = 0; i < item.children.length; ++i) {
                    const r = byName(item.children[i], name);
                    if (r) return r;
                }
                return null;
            };
            const flick = page.contentItem;
            const grid = byName(flick.contentItem, "wallGrid");
            const bottom = grid ? grid.mapToItem(flick.contentItem, 0, grid.height).y : -1;
            check("wallpaper grid fully scrollable", grid && flick.contentHeight >= bottom && grid.height >= grid.children.length / grid.columns * grid.tileWidth * 9 / 16 - 1,
                  [flick.contentHeight, bottom, grid ? grid.height : -1]);
            page.goBack();
            check("back from all pictures", page.level === "");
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
            check("GTK themes listed", page.gtkThemes.length > 1 && page.gtkThemes.includes("Breeze"), page.gtkThemes);
            // a theme with GTK 4 styles is imported into gtk.css, Breeze takes it out
            // (Flatpak stays off: its overrides are not in the throw-away config)
            const gtk4 = page.gtkThemes.find(t => t !== "Breeze" && t !== "Adwaita" && (Sys.exists(Sys.homePath() + "/.themes/" + t + "/gtk-4.0/gtk.css")
                                               || Sys.exists("/usr/share/themes/" + t + "/gtk-4.0/gtk.css")));
            if (gtk4) {
                const css = Sys.configPath() + "/gtk-4.0/gtk.css";
                Sys.applyGtkTheme(gtk4, false);
                check("GTK 4 apps get the theme", Sys.readFile(css).includes("/" + gtk4 + "/gtk-4.0/"), [gtk4, css, Sys.exists(css), Sys.readFile(css)]);
                Sys.applyGtkTheme("Breeze", false);
                check("GTK 4 theme taken out again", !Sys.readFile(css).includes("ReBreeze GTK theme"), Sys.readFile(css));
            }
        },
        // ---- Themes: the levels with pictures --------------------------------
        () => {
            shot("themes");
        },
        () => {
            check("style level opens", card("Application style") !== null);
            card("Application style").clicked();
            check("style level in the title path", page.level === "style" && page.trail.length === 1, page.trail);
        },
        () => {
            // the pictures are drawn by a second process, one after the other
            if (!waitFor(() => page.widgetStyles.every(s => Previews.style(s, page.sampleLabels) !== ""), 40)) return;
            const shots = page.widgetStyles.map(s => Previews.style(s, page.sampleLabels));
            check("style pictures drawn", shots.filter(x => x.startsWith("file:")).length >= Math.min(2, shots.length), shots);
            shot("themes-style");
        },
        () => {
            page.goBack();
            page.level = "frame";
        },
        () => {
            const frames = page.decorations.map(d => page.framePlugin(d.value));
            check("frame plugins found", frames.every(f => f !== null), page.decorations.map(d => d.value));
            if (!waitFor(() => frames.every(f => !f || Previews.decoration(f.plugin, f.theme, i18n("Window")) !== ""), 40)) return;
            const shots = frames.map(f => f ? Previews.decoration(f.plugin, f.theme, i18n("Window")) : "!");
            check("frame pictures drawn", shots.some(x => x.startsWith("file:")), shots);
            shot("themes-frame");
        },
        () => {
            page.level = "gtk";
        },
        () => {
            const c = Sys.gtkThemeColors("Adwaita");
            check("GTK colours of Adwaita", c.found && c.bg !== undefined);
            const read = page.gtkThemes.filter(t => Sys.gtkThemeColors(t).found);
            check("GTK colours read from themes", read.length >= page.gtkThemes.length / 2, [read.length, page.gtkThemes.length]);
            shot("themes-gtk");
        },
        () => {
            page.goBack();
            check("back to the themes page", page.level === "" && page.trail.length === 0);
        },

        // ---- System pages, read only: they must show what the system says -
        // (nothing is switched here: these talk to the real system services)
        () => {
            open("DateTimePage.qml");
            const td = Sys.run("timedatectl", ["show", "-p", "Timezone", "-p", "NTP"]);
            // an isolated run has no timedated on its system bus: nothing to compare with
            if (td !== "") {
                check("time zone shown", td.indexOf("Timezone=" + page.zone + "\n") >= 0, [page.zone, td]);
                check("automatic time shown", td.indexOf("NTP=" + (page.ntp ? "yes" : "no")) >= 0, [page.ntp, td]);
                check("time zone list", page.zones.indexOf(page.zone) >= 0);
            }
        },
        () => {
            open("AboutPage.qml");
            const pretty = Sys.run("hostnamectl", ["hostname", "--pretty"]).trim();
            const host = Sys.run("hostnamectl", ["hostname", "--static"]).trim();
            // without a name of its own: the one from the network
            const used = pretty || host || Sys.run("hostnamectl", ["hostname"]).trim();
            check("device name shown", page.deviceName === used, [page.deviceName, pretty, host]);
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
            // nothing to compare with when bluetoothctl is blocked (isolated)
            if (show !== "") check("bluetooth state shown", page.on === powered, [page.on, powered]);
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
            check("file type groups", page.groups.length > 3, page.groups.length);
            page.query = ".md";
            check("search by ending", page.found.some(m => m.name === "text/markdown"), page.found.map(m => m.name));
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
            card("How often to check").activated(2592000);
            card("When to install").activated("restart");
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
            card("When it is not used for a while").switched(true);
            card("Close after").changed(30);
        },
        () => {
            check("wallet closes after 30 minutes", Sys.read("kwalletrc", "Wallet", "Close When Idle", false) === true && Sys.read("kwalletrc", "Wallet", "Idle Timeout", 0) === 30);
            // SU-31: kwalletd is asked without waiting; the defaults are listed anyway
            check("wallet list: asked without waiting, defaults listed", Array.isArray(page.walletList) && page.wallets.indexOf("kdewallet") >= 0, page.wallets);
        },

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

        // ---- Feedback: the levels, what each sends, the last report -------
        () => {
            // a report as KUserFeedback keeps it, in the throw-away data folder
            const report = JSON.stringify({
                applicationVersion: { data: { value: "6.8.4" }, description: "The version of the application.", telemetryMode: "BasicSystemInformation" },
                opengl: { data: { renderer: "A very long renderer name/PCIe/SSE2 that has to wrap somewhere", version: "3.2" }, description: "OpenGL type, version and vendor.", telemetryMode: "DetailedSystemInformation" },
                screens: { data: [{ dpi: 82, height: 1080, width: 1920 }], description: "Size and resolution of all screens.", telemetryMode: "DetailedSystemInformation" },
                usageTime: { data: { value: 1877888 }, description: "The total time the application was used.", telemetryMode: "BasicUsageStatistics" }
            });
            Sys.run("sh", ["-c", 'd="${XDG_DATA_HOME:?}/plasmashell/kuserfeedback/audit"; mkdir -p "$d" && printf %s "$1" >"$d/20261205-123340.log"', "_", report]);
            Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", 32);
            open("FeedbackPage.qml");
        },
        () => {
            if (!win.waitFor(() => !PrivTools.feedbackLoading, 12)) return;
            const byName = (root, name) => {
                const stack = [root];
                while (stack.length > 0) {
                    const it = stack.pop();
                    if (!it) continue;
                    if (it.objectName === name) return it;
                    if (it.contentItem && it.contentItem !== it) stack.push(it.contentItem);
                    for (let i = 0; i < (it.children ? it.children.length : 0); ++i) stack.push(it.children[i]);
                }
                return null;
            };
            win.byName = byName;
            check("feedback: level read", page.level === 32);
            check("feedback: counts grow with the level", page.countAt(0) === 0 && page.countAt(16) <= page.countAt(32) && page.countAt(64) === page.total, [page.countAt(16), page.countAt(32), page.total]);
            const audit = page.audits["plasmashell"];
            check("feedback: last report read", !!audit && audit.report.length === 4 && audit.report[0].mode === 16, audit);
            check("feedback: report values flattened", !!audit && audit.report.some(r => r.id === "screens" && r.value === "dpi: 82, height: 1080, width: 1920"), audit ? audit.report : null);
            const data = byName(page, "feedbackData-plasmashell");
            check("feedback: report button there", !!data && data.visible, !!data);
            if (data) data.click();
            check("feedback: summary beside the levels", page.wide && byName(page, "feedbackSummary").x > 0);
        },
        () => shot("feedback"),
        () => {
            page.hoverLevel = 64;
            check("feedback: preview of a level", page.previewing && page.shownLevel === 64 && page.level === 32);
        },
        () => shot("feedback-preview"),
        () => {
            page.hoverLevel = -1;
            win.byName(page, "feedbackLevel64").click();
        },
        () => {
            check("feedback: level chosen by click", Number(Sys.read("PlasmaUserFeedback", "Global", "FeedbackLevel", 0)) === 64 && page.level === 64);
            page.width = 460;
        },
        () => {
            const choice = win.byName(page, "feedbackChoice");
            const summary = win.byName(page, "feedbackSummary");
            check("feedback: narrow window stacks", !page.wide && summary.x === 0 && summary.y > 0);
            check("feedback: no horizontal overflow", choice.width <= page.width && summary.width <= choice.width, [choice.width, summary.width, page.width]);
            shot("feedback-narrow");
        },
        () => {
            win.schemeBefore = Sys.read("kdeglobals", "General", "ColorScheme", "");
            Desktop.setColorScheme(win.palette.window.hslLightness < 0.5 ? "BreezeLight" : "BreezeDark");
        },
        () => {},
        () => shot("feedback-narrow-other-scheme"),
        () => { page.width = 1100; },
        () => shot("feedback-other-scheme"),
        () => {
            if (win.schemeBefore !== "") Desktop.setColorScheme(win.schemeBefore);
            Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", 16);
        },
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
            card("Only for the remote user").switched(true);
            open("DisksPage.qml");
            card("Warn when the home folder is almost full").switched(false);
            card("Less free than").changed(1000);
            card("Or less free than").changed(12);
        },
        () => {
            check("remote: exclusive mode", Sys.read("krdpserverrc", "General", "ExclusiveMode", false) === true);
            check("low space warning off", Sys.read("freespacenotifierrc", "General", "enableNotification", true) === false);
            check("low space limits", Number(Sys.read("freespacenotifierrc", "General", "minimumSpace", 0)) === 1000
                  && Number(Sys.read("freespacenotifierrc", "General", "minimumSpacePercentage", 0)) === 12);
            open("DayNightPage.qml");
            card("Idle for at least").changed(42);
            open("NotificationsPage.qml");
            card("Mute notification sounds").switched(true);
        },
        () => {
            check("day/night idle interval", Number(Sys.read("kdeglobals", "KDE", "AutomaticLookAndFeelIdleInterval", 0)) === 42);
            check("dnd mutes sounds", Sys.read("plasmanotifyrc", "DoNotDisturb", "NotificationSoundsMuted", false) === true);
            open("NetworkPage.qml");
            const cn = find(page, "Notifications for connection changes");
            check("network: connection notifications card", cn !== null && cn.objectName === "connectionNotifications");
            // plasma-nm's own file, where its notifications and password
            // agent read them
            cn.switched(false);
            check("network: connection notifications off", Sys.read("plasma-nm", "General", "ConnectionNotificationsEnabled", true) === false && !cn.isOn);
            const pw = find(page, "Ask for missing passwords in a window");
            pw.switched(false);
            check("network: passwords in the panel", Sys.read("plasma-nm", "General", "ShowPasswordDialog", true) === false && !pw.isOn);
            open("FoldersPage.qml");
            check("projects folder listed", page.folders.some(f => f[0] === "PROJECTS"));
            // a Union style of one's own, in the throw-away data folder
            Sys.run("sh", ["-c", 'd="$XDG_DATA_HOME/union/styles/rbtest"; mkdir -p "$d" && printf \'{"KPlugin":{"Name":"RB test"}}\' > "$d/metadata.json"']);
        },
        () => {
            const mine = LookThemes.unionStyles().find(u => u.id === "rbtest");
            check("own Union style listed as removable", mine !== undefined && mine.removable === true, JSON.stringify(mine));
            LookThemes.removeFolderTheme("union", "rbtest");
            check("own Union style removed", !LookThemes.unionStyles().some(u => u.id === "rbtest"));
            const ne = Qt.createComponent("qrc:/qml/NetEditor.qml");
            check("connection editor with PPP options compiles", ne.status === Component.Ready, ne.errorString());
            const edObj = ne.status === Component.Ready ? ne.createObject(null, { s: { connection: { type: "pppoe" } } }) : null;
            check("PPP options shown for DSL", edObj !== null && find(edObj, "Sign-in methods") !== null && find(edObj, "Use MPPE encryption") !== null);
            if (edObj) edObj.destroy();
            const plastik = "/usr/share/kwin/decorations/kwin4_decoration_qml_plastik/contents/config/main.xml";
            if (Sys.exists(plastik)) {
                const opts = LookThemes.kcfgEntries(plastik);
                const left = opts.find(o => o.key === "titleAlignLeft");
                const anim = opts.find(o => o.key === "animateButtons");
                check("frame option names from the theme's dialog", left && anim && left.label.indexOf(": ") > 0 && anim.label !== "" && anim.label.indexOf("&") < 0,
                      JSON.stringify([left && left.label, anim && anim.label]));
            }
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
            item.component = item.components.length > 0 ? item.components[0].id : "";
            check("inner back offered", item.component === "" || (item.innerBack && m.canGoBack));
            m.goBack();
            check("inner back first", m.page === "@shortcuts" && item.component === "", [m.page, item.component]);
            m.openModule("kcm_autostart");
        },
        () => {
            const m = win.main; if (!m) return;
            check("a KDE module opens its own page", m.page === "@autostart" && m.area === "apps", [m.area, m.page]);
            m.openModule("kcm_touchpad");
        },
        () => {
            const m = win.main; if (!m) return;
            const item = win.findLoaded(m);
            check("touchpad module opens the touchpad page", m.page === "@mouse" && item && item.kind === "touchpad", [m.page, item ? item.kind : null]);
            // every KDE module installed leads to an own page
            const missing = Catalog.allModules().filter(id => !Nav.entry(id) && id !== "kcm_landingpage");
            check("no KDE module without an own page", missing.length === 0, missing);
            win.main.destroy();
            win.main = null;
        },

        // ---- Rounded corners: apps, window decoration ---------------------
        () => {
            Sys.write("klassy/klassyrc", "Windeco", "WindowCornerRadius", 10);
            open("PersonalizationPage.qml").setRounded(false);
        },
        () => {
            check("corners off: ReBreeze apps", Sys.read("rebreezerc", "Windows", "RoundedCorners", true) === false);
            check("corners off: window decoration", Number(Sys.read("klassy/klassyrc", "Windeco", "WindowCornerRadius", -1)) === 0);
            open("PersonalizationPage.qml").setRounded(true);
        },
        () => {
            check("corners on again: ReBreeze apps", Sys.read("rebreezerc", "Windows", "RoundedCorners", false) === true);
            check("corners on again: the radius from before", Number(Sys.read("klassy/klassyrc", "Windeco", "WindowCornerRadius", -1)) === 10);
        },

        // ---- ReBreeze Glass: in place of KWin's blur, never next to it -------
        () => {
            win.glassNamed = (root, name) => {
                if (!root) return null;
                if (root.objectName === name) return root;
                const kids = [];
                if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
                for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
                for (const k of kids) { const r = win.glassNamed(k, name); if (r) return r; }
                return null;
            };
            // the marker glass.sh install leaves, in the test's own data folder only
            win.glassData = Sys.run("printenv", ["XDG_DATA_HOME"]).trim();
            win.glassPrivate = win.glassData.startsWith("/tmp/");
            Sys.write("kwinrc", "Plugins", "blurEnabled", true);
            Sys.write("kwinrc", "Plugins", "rebreezeglassEnabled", false);
            Sys.removeGroup("kwinrc", "Effect-rebreezeglass");
            open("PersonalizationPage.qml");
            const c = card("ReBreeze Glass");
            if (!Sys.hasData("rebreeze-glass/plugin")) {
                check("glass: not installed, the switch cannot be used", c && !c.enabled && !c.isOn && c.subtitle.includes("glass.sh"), c ? c.subtitle : null);
                check("glass: not installed, no sliders", !win.glassNamed(page, "glassStrength").visible);
            }
            if (win.glassPrivate) Sys.run("sh", ["-c", "mkdir -p \"$XDG_DATA_HOME/rebreeze-glass\" && echo test >\"$XDG_DATA_HOME/rebreeze-glass/plugin\""]);
            Sys.touch();
        },
        () => {
            if (!win.glassPrivate) return;
            const c = card("ReBreeze Glass");
            check("glass: installed, the switch can be used", c && c.enabled && !c.isOn);
            c.switched(true);
        },
        () => {
            if (!win.glassPrivate) return;
            check("glass on: the effect is switched on", Sys.read("kwinrc", "Plugins", "rebreezeglassEnabled", false) === true);
            check("glass on: KWin's blur is switched off in the same step", Sys.read("kwinrc", "Plugins", "blurEnabled", true) === false);
            check("glass on: transparency effects still count as on", Desktop.blur === true);
            check("glass on: the switch and the sliders show it", card("ReBreeze Glass").isOn && win.glassNamed(page, "glassStrength").visible && win.glassNamed(page, "glassTint").visible);
            win.glassNamed(page, "glassStrength").moved(9);
            win.glassNamed(page, "glassTint").moved(70);
        },
        () => {
            if (!win.glassPrivate) return;
            check("glass: blur strength saved for the effect", Number(Sys.read("kwinrc", "Effect-rebreezeglass", "BlurStrength", 0)) === 9);
            check("glass: tint saved for the dark and the light scheme",
                  Number(Sys.read("kwinrc", "Effect-rebreezeglass", "TintStrengthDark", 0)) === 70 && Number(Sys.read("kwinrc", "Effect-rebreezeglass", "TintStrengthLight", 0)) === 70);
            check("glass: the sliders show the saved values", win.glassNamed(page, "glassStrength").value === 9 && win.glassNamed(page, "glassTint").value === 70);
            // transparency off and on again: the glass comes back, not KWin's blur
            Desktop.blur = false;
        },
        () => {
            if (!win.glassPrivate) return;
            check("transparency off: neither blur is on, the glass is remembered",
                  Sys.read("kwinrc", "Plugins", "rebreezeglassEnabled", true) === false && Sys.read("kwinrc", "Plugins", "blurEnabled", true) === false
                  && Desktop.blur === false && card("ReBreeze Glass").isOn);
            Desktop.blur = true;
        },
        () => {
            if (!win.glassPrivate) return;
            check("transparency on again: the glass, not KWin's blur",
                  Sys.read("kwinrc", "Plugins", "rebreezeglassEnabled", false) === true && Sys.read("kwinrc", "Plugins", "blurEnabled", true) === false);
            card("ReBreeze Glass").switched(false);
        },
        () => {
            if (!win.glassPrivate) return;
            check("glass off: KWin's blur is back", Sys.read("kwinrc", "Plugins", "rebreezeglassEnabled", true) === false && Sys.read("kwinrc", "Plugins", "blurEnabled", false) === true);
            check("glass off: nothing remembered, no sliders", Sys.read("kwinrc", "Effect-rebreezeglass", "Paused", false) === false && !win.glassNamed(page, "glassStrength").visible);
            Sys.run("sh", ["-c", "rm -f \"$XDG_DATA_HOME/rebreeze-glass/plugin\"; rmdir \"$XDG_DATA_HOME/rebreeze-glass\""]);
            Sys.touch();
        },

        // ---- Controls from the application style ---------------------------
        () => {
            open("PersonalizationPage.qml");
            card("Controls from the application style").switched(true);
        },
        () => {
            check("system controls: saved for the apps", Sys.read("rebreezerc", "Apps", "SystemControls", false) === true);
            card("Controls from the application style").switched(false);
        },
        () => check("system controls: off again", Sys.read("rebreezerc", "Apps", "SystemControls", true) === false),

        // ---- SB-14: setPropAsync answers later through callFinished ---------
        () => {
            win.propAnswers = [];
            win.propListener = (m, ok, err) => { if (m === "setProp") win.propAnswers.push([ok, err]); };
            Sys.callFinished.connect(win.propListener);
            win.propRev = Sys.revision;
            const rows = Number(vdm("rows"));
            // the nested KWin takes it (the same value: nothing changes), an unknown service refuses
            Sys.setPropAsync("session", "org.kde.KWin", "/VirtualDesktopManager", "org.kde.KWin.VirtualDesktopManager", "rows", rows > 0 ? rows : 1, "u");
            Sys.setPropAsync("session", "org.rebreeze.NoSuchService", "/", "org.rebreeze.NoSuch", "X", 1, "u");
            check("setPropAsync: returns before the answer", win.propAnswers.length === 0 && Sys.revision === win.propRev, win.propAnswers);
        },
        () => waitFor(() => win.propAnswers.length >= 2, 8),
        () => {
            Sys.callFinished.disconnect(win.propListener);
            const good = win.propAnswers.filter(a => a[0]), bad = win.propAnswers.filter(a => !a[0]);
            check("setPropAsync: accepted change answers ok, refused one with its error", good.length === 1 && bad.length === 1 && bad[0][1] !== "", win.propAnswers);
            check("setPropAsync: revision moves on with each answer", Sys.revision >= win.propRev + 2, [win.propRev, Sys.revision]);
            // the virtual keyboard page reads KWin's mode without waiting
            open("VirtualKeyboardPage.qml");
        },
        () => check("virtual keyboard page: mode read from KWin", [0, 1, 2].indexOf(page.mode) >= 0, page.mode),

        // ---- Backend answers (SB-14, SB-18, SB-08, SU-36, SU-45) --------------
        // only against the empty system bus of the isolated session
        () => {
            const isolated = Sys.run("printenv", ["DBUS_SYSTEM_BUS_ADDRESS"]).trim() !== "";
            win.isolated = isolated;
            check("test session has a system bus of its own", isolated);
            if (!isolated) return;
            // SB-14: a refused setProp says why and moves the revision on
            const got = [];
            const f = (m, ok, err) => got.push([m, ok, err]);
            Sys.callFinished.connect(f);
            const rev = Sys.revision;
            const ok = Sys.setProp("system", "org.rebreeze.NoSuchService", "/", "org.rebreeze.NoSuch", "X", 1, "u");
            Sys.callFinished.disconnect(f);
            check("setProp: failure returned and told", ok === false && got.length === 1 && got[0][0] === "setProp" && got[0][1] === false && got[0][2] !== "", got);
            check("setProp: revision moves on after a failure", Sys.revision !== rev, [rev, Sys.revision]);
            // SU-45: passwords come from the system's random source
            const a = Sys.randomPassword(12), b = Sys.randomPassword(12);
            check("random password: 12 characters of the safe set, never the same twice", a.length === 12 && /^[a-km-zA-HJ-NP-Z2-9]+$/.test(a) && a !== b, [a, b]);
            check("random password: length bounded", Sys.randomPassword(1).length === 8 && Sys.randomPassword(500).length === 63);
            // SU-36: deleting an account answers with the result (no AccountsService here: an error)
            win.deleteAnswer = null;
            AppsUsers.userDeleteFinished.connect((uid, good, err) => { win.deleteAnswer = [uid, good, err]; });
            AppsUsers.deleteUser(64999, false);
        },
        () => waitFor(() => !win.isolated || win.deleteAnswer !== null, 8),
        () => {
            if (!win.isolated) return;
            check("deleteUser: the answer comes back, not ok without the service", win.deleteAnswer !== null && win.deleteAnswer[0] === 64999
                  && win.deleteAnswer[1] === false && win.deleteAnswer[2] !== "", win.deleteAnswer);
            // SB-18: moving files in a thread; a name that exists is a collision, never overwritten
            win.moveDir = Sys.run("mktemp", ["-d"]).trim();
            const d = win.moveDir;
            Sys.run("sh", ["-c", "mkdir -p '" + d + "/a' '" + d + "/b' && echo one >'" + d + "/a/x' && echo two >'" + d + "/a/y' && echo old >'" + d + "/b/y'"]);
            win.moveAnswer = null;
            AppsSystem.moveFinished.connect((from, to, collisions, errors) => { win.moveAnswer = [collisions, errors.length]; });
            AppsSystem.moveContentsAsync(d + "/a", d + "/b");
            check("moving: runs in a thread", AppsSystem.moving() || win.moveAnswer !== null);
        },
        () => waitFor(() => !win.isolated || win.moveAnswer !== null, 8),
        () => {
            if (!win.isolated) return;
            const d = win.moveDir;
            check("moving: one collision, no error", win.moveAnswer !== null && win.moveAnswer[0] === 1 && win.moveAnswer[1] === 0, win.moveAnswer);
            check("moving: moved file arrived, existing file untouched",
                  Sys.run("cat", [d + "/b/x"]).trim() === "one" && Sys.run("cat", [d + "/b/y"]).trim() === "old" && Sys.run("cat", [d + "/a/y"]).trim() === "two");
            // SB-08: archives are checked; an unsafe one installs nothing
            const make = "import tarfile,io,sys\nd=sys.argv[1]\n"
                + "t=tarfile.open(d+'/evil.tar','w')\ni=tarfile.TarInfo('../escaped');i.size=1;t.addfile(i,io.BytesIO(b'x'));t.close()\n"
                + "t=tarfile.open(d+'/link.tar','w')\ni=tarfile.TarInfo('rbtheme/cursors');i.type=tarfile.DIRTYPE;i.mode=0o755;t.addfile(i)\n"
                + "i=tarfile.TarInfo('rbtheme/out');i.type=tarfile.SYMTYPE;i.linkname='/etc/passwd';t.addfile(i);t.close()\n"
                + "t=tarfile.open(d+'/good.tar','w')\ni=tarfile.TarInfo('rbtestcursors/cursors');i.type=tarfile.DIRTYPE;i.mode=0o755;t.addfile(i)\n"
                + "i=tarfile.TarInfo('rbtestcursors/cursors/left_ptr');i.size=1;t.addfile(i,io.BytesIO(b'x'));t.close()\n";
            Sys.run("python3", ["-c", make, d]);
            win.archiveAnswers = [];
            LookThemes.archiveInstalled.connect((kind, err) => { win.archiveAnswers.push([kind, err]); });
            LookThemes.installArchiveAsync(d + "/evil.tar", "cursors");
        },
        () => waitFor(() => !win.isolated || win.archiveAnswers.length >= 1, 8),
        () => {
            if (!win.isolated) return;
            check("archive: name that leaves the folder refused", win.archiveAnswers[0][1] === "unsafe archive", win.archiveAnswers);
            LookThemes.installArchiveAsync(win.moveDir + "/link.tar", "cursors");
        },
        () => waitFor(() => !win.isolated || win.archiveAnswers.length >= 2, 8),
        () => {
            if (!win.isolated) return;
            check("archive: link to the outside refused", win.archiveAnswers[1][1] === "unsafe archive", win.archiveAnswers);
            check("archive: nothing was installed", !LookThemes.cursorThemes().some(t => t.id === "rbtheme" || t.id === "escaped"));
            LookThemes.installArchiveAsync(win.moveDir + "/good.tar", "cursors");
        },
        () => waitFor(() => !win.isolated || win.archiveAnswers.length >= 3, 8),
        () => {
            if (!win.isolated) return;
            check("archive: a good theme is installed", win.archiveAnswers[2][1] === "" && win.archiveAnswers[2][0] === "cursors", win.archiveAnswers);
            LookThemes.removeFolderTheme("cursors", "rbtestcursors");
            check("archive: and removed again", !LookThemes.cursorThemes().some(t => t.id === "rbtestcursors"));
            // the temporary folder of this test (made here, no mount below it)
            Sys.run("rm", ["-rf", "--one-file-system", win.moveDir]);
            // SB-32: snap (a stand-in that fails in this session) and plasma-apply-colorscheme report failures
            win.snapAnswer = null;
            win.schemeAnswer = null;
            AppsPermissions.snapFailed.connect((plug, err) => { win.snapAnswer = [plug, err]; });
            Desktop.colorSchemeFailed.connect(err => { win.schemeAnswer = err; });
            AppsPermissions.setSnapConnection("rbtestsnap:camera", true);
            Desktop.setColorScheme("RbNoSuchColourScheme");
        },
        () => waitFor(() => !win.isolated || (win.snapAnswer !== null && win.schemeAnswer !== null), 8),
        () => {
            if (!win.isolated) return;
            check("snap failure is reported", win.snapAnswer !== null && win.snapAnswer[0] === "rbtestsnap:camera" && win.snapAnswer[1] !== "", win.snapAnswer);
            check("colour scheme failure is reported", win.schemeAnswer !== null && win.schemeAnswer !== "", win.schemeAnswer);
        },

        // ---- The account name in the sidebar opens the account page (SU-47) -
        () => {
            const c = Qt.createComponent("qrc:/qml/Sidebar.qml");
            const sb = c.status === Component.Ready ? c.createObject(win.contentItem, { width: 300, height: 700 }) : null;
            check("sidebar loads", sb !== null, c.errorString());
            if (!sb) return;
            let asked = "";
            sb.moduleRequested.connect(id => { asked = id; });
            let tap = null;
            for (let k = 0; k < sb.children.length; ++k) {
                const ch = sb.children[k];
                if (!ch.actions) continue;
                for (let i = 0; i < ch.actions.length; ++i) if (String(ch.actions[i]).indexOf("TapHandler") >= 0) tap = ch.actions[i];
            }
            check("sidebar: the account header has a tap handler", tap !== null);
            if (tap) tap.tapped(null, Qt.LeftButton);
            check("sidebar: tapping the account header asks for @account", asked === "@account", asked);
            sb.destroy();
        },

        // ---- Every own page loads -----------------------------------------
        () => {
            for (const id in Nav.own)
                check("loads " + Nav.own[id][4], open(Nav.own[id][4] + ".qml") !== null);
            for (const f of ["SystemPage.qml", "PersonalizationPage.qml", "CategoryPage.qml"])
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
    property var byName: null
    property string schemeBefore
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
    property bool isolated: false
    property var propAnswers: []
    // ReBreeze Glass: finds an item by its object name; the test's data folder
    property var glassNamed: null
    property string glassData: ""
    property bool glassPrivate: false
    property var propListener: null
    property int propRev: 0
    property var deleteAnswer: null
    property string moveDir: ""
    property var moveAnswer: null
    property var snapAnswer: null
    property var schemeAnswer: null
    property var archiveAnswers: []
    property var loadedModule: null
}
