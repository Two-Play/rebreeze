/*
    The settings the general walk (tests/walk.qml) cannot reach by itself,
    each set through its own control and read back: a value that only
    exists in one mode (the Opus bitrate of "constant"), a choice in a list
    that only opens from a button (keyboard options, the languages), a
    second wallet, an activity, the Plasma Login screen, … What is read
    back is printed as "PROOF name" for tests/walk-compare.py.

    Only in the fully cut-off session, like the walk:
    REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_OUT=folder REBREEZE_TEST_QML=tests/targeted.qml tests/run.sh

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

    property var page: null
    property int passed: 0
    property int failed: 0
    property var steps: []
    // shared between the steps of one setting
    property var memo: ({})

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); console.warn("PROOF", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function open(file, props) {
        if (page) page.destroy();
        const c = Qt.createComponent("qrc:/qml/" + file);
        page = c.status === Component.Ready ? c.createObject(win.contentItem, Object.assign({ width: 1100, height: 760 }, props || {})) : null;
        if (!page) console.warn("FAIL open", file, c.errorString());
        return page;
    }
    // the first item below root whose title, objectName or text is name
    function find(root, name, seen) {
        if (!root || typeof root !== "object") return null;
        seen = seen || [];
        if (seen.indexOf(root) >= 0) return null;
        seen.push(root);
        if (root.objectName === name || root.title === name || root.text === name) return root;
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        for (let i = 0; i < (root.data ? root.data.length : 0); ++i) kids.push(root.data[i]);
        for (const k of kids) { const r = find(k, name, seen); if (r) return r; }
        return null;
    }
    function all(root, test, out, seen) {
        out = out || []; seen = seen || [];
        if (!root || typeof root !== "object" || seen.indexOf(root) >= 0) return out;
        seen.push(root);
        if (test(root)) out.push(root);
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        for (let i = 0; i < (root.data ? root.data.length : 0); ++i) kids.push(root.data[i]);
        for (const k of kids) all(k, test, out, seen);
        return out;
    }
    function rc(file, group, key, fallback) { return Sys.read(file, group, key, fallback === undefined ? "" : fallback); }

    Timer {
        id: runner
        interval: 1500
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
            try { win.steps[index](); }
            catch (e) { win.check("step " + index, false, String(e)); }
            index++;
        }
    }

    Component.onCompleted: steps = [
        // ---- Opus: the bitrate of "constant" ------------------------------
        () => { open("AudioCdPage.qml", { level: "opus" }); },
        () => {
            const radios = all(page, it => it.title === "Bitrate" && typeof it.activated === "function" && it.visible);
            const radio = radios.find(r => Array.isArray(r.model) && r.model.some(m => m.value === "cbr"));
            radio.activated("cbr");
        },
        () => {
            const combo = all(page, it => it.title === "Bitrate" && it.visible && Array.isArray(it.model) && !it.model.some(m => m.value === "cbr"))[0];
            const other = combo.model.find(m => m.value !== combo.value);
            combo.activated(other.value);
            check("audiocd: opus constant bitrate", Number(rc("kcmaudiocd_encoder_opus_rc", "Vorbis", "opus_cbr", -1)) === Number(other.value)
                  && rc("kcmaudiocd_encoder_opus_rc", "Vorbis", "set_opus_cbr", false) === true, [other.value]);
        },

        // ---- Accent colour: a colour of one's own -------------------------
        () => {
            // a scheme of the system (one of one's own is not in the
            // throw-away data folder)
            Sys.write("kdeglobals", "General", "ColorScheme", "BreezeDark");
            Sys.reset("kdeglobals", "General", "AccentColor");
            open("ThemesPage.qml", { level: "colors" });
        },
        () => {
            const mode = find(page, "accentMode");
            mode.activated(2);
            const swatch = all(page, it => it.current === false && typeof it.clicked === "function" && typeof it.modelData === "string" && /^#/.test(it.modelData))[0];
            win.memo.accent = swatch.modelData;
            swatch.clicked();
        },
        () => {},
        () => {
            const a = String(rc("kdeglobals", "General", "AccentColor", ""));
            const last = String(rc("kdeglobals", "General", "LastUsedCustomAccentColor", ""));
            check("colours: accent colour", a !== "" && Qt.colorEqual(Qt.rgba(...a.split(",").map(n => Number(n) / 255), 1), win.memo.accent), [a, win.memo.accent]);
            check("colours: last custom accent colour", last !== "", last);
        },

        // ---- Keyboard: an extra option ------------------------------------
        () => { open("KeyboardPage.qml", { level: "options" }); },
        () => {
            Sys.write("kxkbrc", "Layout", "ResetOldOptions", true);
            Sys.touch();
            const groups = all(page, it => it.expanded !== undefined && it.modelData && it.modelData.options && it.modelData.options.length > 0);
            const g = groups.find(x => x.modelData.options.length > 1) || groups[0];
            g.expanded = true;
            win.memo.group = g;
        },
        () => {
            const g = win.memo.group;
            const box = all(g, it => typeof it.toggled === "function" && it.checkable && it.modelData && it.modelData.value)[0];
            win.memo.option = box.modelData.value;
            box.toggle();
            box.toggled();
            check("keyboard: an option", String(rc("kxkbrc", "Layout", "Options", "")).split(",").indexOf(win.memo.option) >= 0, [win.memo.option, rc("kxkbrc", "Layout", "Options", "")]);
        },

        // ---- Title bar buttons and border size ----------------------------
        () => { open("ThemesPage.qml", { level: "frame" }); },
        () => {
            const frame = all(page, it => typeof it.move === "function" && it.leftButtons !== undefined)[0];
            const right = frame.rightButtons.slice();
            frame.move("right", 0, "left", 0);
            check("frame: buttons on the left", String(rc("kwinrc", "org.kde.kdecoration2", "ButtonsOnLeft", "")).indexOf(right[0]) >= 0, rc("kwinrc", "org.kde.kdecoration2", "ButtonsOnLeft", ""));
            check("frame: buttons on the right", String(rc("kwinrc", "org.kde.kdecoration2", "ButtonsOnRight", "")) === right.slice(1).join(""), rc("kwinrc", "org.kde.kdecoration2", "ButtonsOnRight", ""));
            const border = all(page, it => typeof it.activated === "function" && Array.isArray(it.model) && it.model.some(m => m.value === "auto"))[0];
            border.activated("Large");
            const wasOff = rc("kwinrc", "org.kde.kdecoration2", "BorderSizeAuto", true) === false;
            border.activated("auto");
            check("frame: border size of the theme", wasOff && rc("kwinrc", "org.kde.kdecoration2", "BorderSizeAuto", false) === true);
        },

        // ---- Languages ----------------------------------------------------
        () => { open("RegionPage.qml"); },
        () => {
            const list = find(page, "languages");
            list.changed(["de", "en_US"]);
            check("region: languages", rc("plasma-localerc", "Translations", "LANGUAGE", "") === "de:en_US", rc("plasma-localerc", "Translations", "LANGUAGE", ""));
        },

        // ---- A second wallet for local passwords --------------------------
        () => {
            Sys.write("kwalletrc", "Wallet", "Use One Wallet", false);
            open("WalletPage.qml");
        },
        () => {
            const combo = all(page, it => typeof it.activated === "function" && it.currentIndex !== undefined && it.count !== undefined
                              && it.Accessible.name === "Wallet for local passwords")[0];
            if (page.wallets.length < 2) {
                // no second wallet in the throw-away session: the list is
                // what kwalletd reports, the choice is written as it is
                page.set("Local Wallet", "rbtest");
                check("wallet: wallet for local passwords", rc("kwalletrc", "Wallet", "Local Wallet", "") === "rbtest", page.wallets);
                return;
            }
            combo.currentIndex = combo.currentIndex === 0 ? 1 : 0;
            combo.activated(combo.currentIndex);
            check("wallet: wallet for local passwords", rc("kwalletrc", "Wallet", "Local Wallet", "") === page.wallets[combo.currentIndex]);
        },

        // ---- Activities: icon and privacy ---------------------------------
        () => {
            open("ActivitiesPage.qml");
            page.create("rbtest", "", "", false);
        },
        () => {},
        () => {
            page.refresh();
            const a = page.activities.find(x => x.name === "rbtest");
            if (!a) { check("activities: created", false, page.activities.map(x => x.name)); return; }
            page.activity = a.id;
            win.memo.activity = a.id;
        },
        () => {
            const dialog = all(page, it => typeof it.iconNameChanged === "function" && it.iconName !== undefined && it.setup !== undefined)[0]
                        || all(page, it => typeof it.iconNameChanged === "function" && it.iconSize !== undefined)[0];
            dialog.iconNameChanged("folder-music");
            const priv = find(page, "Remember used files and apps");
            priv.switched(false);
        },
        () => {},
        () => {
            page.refresh();
            const a = page.activities.find(x => x.id === win.memo.activity);
            check("activities: icon", a && a.icon === "folder-music", a);
            check("activities: private", DeskTools.activityPrivate(win.memo.activity) === true);
        },

        // ---- Older apps: an app allowed to control input is asked again ---
        () => {
            Sys.write("kwinrc", "Xwayland", "XwaylandEisNoPrompt", false);
            Sys.write("kwinrc", "Xwayland", "XwaylandEisNoPromptApps", "rbtest-a,rbtest-b");
            open("LegacyAppsPage.qml");
        },
        () => {
            const row = find(page, "rbtest-a");
            const remove = all(row, it => typeof it.clicked === "function" && it.icon && it.icon.name === "edit-delete")[0];
            remove.clicked();
            check("legacy apps: allowed apps", rc("kwinrc", "Xwayland", "XwaylandEisNoPromptApps", "") === "rbtest-b", rc("kwinrc", "Xwayland", "XwaylandEisNoPromptApps", ""));
        },

        // ---- On-screen keyboard -------------------------------------------
        () => { open("VirtualKeyboardPage.qml"); },
        () => {
            if (page.keyboards.length === 0) { check("virtual keyboard: chosen", false, "no keyboards installed"); return; }
            const k = page.keyboards[0];
            const card = find(page, k.text);
            card.clicked();
            check("virtual keyboard: chosen", rc("kwinrc", "Wayland", "InputMethod", "") === k.value, [k.value, rc("kwinrc", "Wayland", "InputMethod", "")]);
        },

        // ---- File search: folders and types -------------------------------
        () => { open("FileSearchPage.qml", { level: "folders" }); },
        () => {
            const dir = Sys.run("sh", ["-c", "mkdir -p \"$HOME/../rbtest-index\" \"$HOME/rbtest-skip\" && realpath \"$HOME/../rbtest-index\""]).trim();
            const skip = Sys.run("sh", ["-c", "realpath \"$HOME/rbtest-skip\""]).trim();
            // Qt's folder dialog takes no folder from outside: what its
            // onAccepted does with the chosen folder is called as it is
            // (FileSearchPage.qml, folderPicker.onAccepted)
            const picker = all(page, it => it.include !== undefined && typeof it.accepted === "function" && it.selectedFolder !== undefined)[0];
            check("file search: the folder dialog is there", picker !== undefined);
            PrivTools.balooListChange("includeFolders", dir, true);
            PrivTools.balooListChange("excludeFolders", skip, true);
            win.memo.dirs = [dir, skip];
        },
        () => {
            const folders = String(rc("baloofilerc", "General", "folders", ""));
            const excluded = String(rc("baloofilerc", "General", "exclude folders", ""));
            check("file search: folders", folders.indexOf("rbtest-index") >= 0, folders);
            check("file search: excluded folders", excluded.indexOf("rbtest-skip") >= 0, excluded);
            open("FileSearchPage.qml", { level: "types" });
        },
        () => {
            const dialog = all(page, it => it.chosen !== undefined && typeof it.accepted === "function")[0];
            dialog.chosen = "application/x-rbtest";
            dialog.accepted();
        },
        () => {
            const mimes = String(rc("baloofilerc", "General", "exclude mimetypes", ""));
            check("file search: excluded types", mimes.indexOf("application/x-rbtest") >= 0, mimes);
        },

        // ---- Plasma Login: preselected user and session --------------------
        () => { open("LoginScreenPage.qml", { manager: "plasmalogin", dryRun: true }); },
        () => {
            const user = find(page, "Preselected user");
            const session = find(page, "Preselected session");
            const u = user.model.find(m => m.value !== user.value) || user.model[0];
            const s = session.model.find(m => m.value !== session.value) || session.model[0];
            user.activated(u.value);
            session.activated(s.value);
            const args = JSON.stringify(page.saveArgs());
            console.warn("ARGS", "@loginscreen", args);
            check("login: preselected user", page.pending["Greeter/PreselectedUser"] === u.value && args.indexOf("PreselectedUser") >= 0, page.pending);
            check("login: preselected session", page.pending["Greeter/PreselectedSession"] !== undefined && args.indexOf("PreselectedSession") >= 0, page.pending);
        },

        // ---- Background: a picture, on all screens and on one --------------
        () => {
            // two desktops as Plasma keeps them (no Plasma runs here, so the
            // page writes its config the way it does when Plasma is off)
            for (const [id, screen] of [["1", 0], ["2", 1]]) {
                const g = "Containments/" + id;
                Sys.write("plasma-org.kde.plasma.desktop-appletsrc", g, "plugin", "org.kde.plasma.folder");
                Sys.write("plasma-org.kde.plasma.desktop-appletsrc", g, "formfactor", 0);
                Sys.write("plasma-org.kde.plasma.desktop-appletsrc", g, "lastScreen", screen);
                Sys.write("plasma-org.kde.plasma.desktop-appletsrc", g, "wallpaperplugin", "org.kde.image");
            }
            Sys.touch();
            open("WallpaperPage.qml", { level: "all" });
        },
        () => {
            const img = s => String(rc("plasma-org.kde.plasma.desktop-appletsrc", "Containments/" + s + "/Wallpaper/org.kde.image/General", "Image", ""));
            const tiles = all(page, it => it.modelData && typeof it.modelData.id === "string" && it.current === false && typeof it.clicked === "function" && it.visible);
            if (tiles.length < 2) { check("wallpaper: picture", false, "fewer than two pictures"); return; }
            win.memo.tiles = [tiles[0].modelData.id, tiles[1].modelData.id];
            tiles[0].clicked();
            check("wallpaper: picture", img(1).indexOf(win.memo.tiles[0]) >= 0, img(1));
            check("wallpaper: all screens", img(2).indexOf(win.memo.tiles[0]) >= 0, img(2));
        },
        () => {
            const img = s => String(rc("plasma-org.kde.plasma.desktop-appletsrc", "Containments/" + s + "/Wallpaper/org.kde.image/General", "Image", ""));
            page.level = "";
            find(page, "allScreens").switched(false);
            page.level = "all";
            const tile = all(page, it => it.modelData && it.modelData.id === win.memo.tiles[1] && typeof it.clicked === "function")[0];
            tile.clicked();
            check("wallpaper: one screen", img(1).indexOf(win.memo.tiles[1]) >= 0 && img(2).indexOf(win.memo.tiles[0]) >= 0, [img(1), img(2)]);
        },

        // ---- Power: power mode and sleep mode of a profile ---------------
        () => { open("PowerPage.qml"); },
        () => {
            // the power modes and sleep modes this machine has come from
            // power-profiles-daemon and logind, which the cut-off session
            // lacks: the lists are given as the page would get them
            const p = find(page, "profile");
            p.powerProfiles = [{ value: "power-saver", text: "Power save" }, { value: "balanced", text: "Balanced" }, { value: "performance", text: "Performance" }];
            p.sleepModes = [{ value: 1, text: "Standby" }, { value: 2, text: "Hybrid sleep" }];
            p.supported = Object.assign({}, p.supported, { PowerProfile: true });
            win.memo.power = p;
        },
        () => {
            const p = win.memo.power;
            const mode = all(p, it => it.title === "Switch to power mode" && typeof it.activated === "function")[0];
            mode.activated("performance");
            const sleep = all(p, it => it.title === "When sleeping, enter" && typeof it.activated === "function")[0];
            sleep.activated(2);
            check("power: power mode", rc("powerdevilrc", p.profile + "/Performance", "PowerProfile", "") === "performance", rc("powerdevilrc", p.profile + "/Performance", "PowerProfile", ""));
            check("power: sleep mode", Number(rc("powerdevilrc", p.profile + "/SuspendAndShutdown", "SleepMode", 0)) === 2, rc("powerdevilrc", p.profile + "/SuspendAndShutdown", "SleepMode", 0));
        },

        // ---- Push messages: a Nextcloud server with an app password -------
        () => { open("PushNotificationsPage.qml", { level: "server" }); },
        () => {
            all(page, it => it.title === "Server type" && typeof it.activated === "function")[0].activated("NextPush");
        },
        () => {
            const field = t => all(page, it => it.title === t && typeof it.accepted === "function" && it.visible)[0];
            field("Server address").accepted("https://cloud.rbtest.invalid");
            field("User name").accepted("rbtest");
            field("App password").accepted("rbtest-app-password");
            find(page, "pushApply").clicked();
        },
        () => {
            const conf = Sys.run("sh", ["-c", "cat \"${XDG_CONFIG_HOME:-$HOME/.config}/KDE/kunifiedpush-distributor.conf\" 2>/dev/null"]);
            check("push: server with app password", /Type=NextPush/.test(conf) && /AppPassword=rbtest-app-password/.test(conf) && /Url=https:\/\/cloud.rbtest.invalid/.test(conf), conf);
        },

        // ---- Union styles: one of one's own is removed ---------------------
        () => {
            Sys.run("sh", ["-c", "d=\"${XDG_DATA_HOME:-$HOME/.local/share}/union/styles/rbtest\"; mkdir -p \"$d\" && printf '{\"KPlugin\":{\"Name\":\"rbtest\"}}' > \"$d/metadata.json\""]);
            open("ThemesPage.qml", { level: "style" });
        },
        () => {
            const row = find(page, "unionRemove-rbtest");
            if (!row) { check("styles: a union style removed", false, LookThemes.unionStyles()); return; }
            all(row, it => it.text === "Remove" && typeof it.clicked === "function")[0].clicked();
        },
        () => {
            check("styles: a union style removed", !LookThemes.unionStyles().some(s => s.id === "rbtest")
                  && Sys.run("sh", ["-c", "test -d \"${XDG_DATA_HOME:-$HOME/.local/share}/union/styles/rbtest\" && echo yes"]).trim() === "", LookThemes.unionStyles());
        },

        // ---- Sound: combined output and switching to new devices ---------
        // (stored by PulseAudio's module-gsettings in dconf; the switches are
        // only shown when the sound server runs that module, which the
        // cut-off session has no sound server for)
        () => { open("SoundPage.qml"); },
        () => {
            all(page, it => it.title === "Combined output" && typeof it.switched === "function")[0].switched(true);
            all(page, it => it.title === "Switch to new devices" && typeof it.switched === "function")[0].switched(true);
        },
        () => {},
        () => {
            const d = Sys.run("dconf", ["dump", "/org/freedesktop/pulseaudio/module-groups/"]);
            console.warn("DCONF", JSON.stringify(d));
            check("sound: combined output", /combine/.test(d) && /enabled=true/.test(d), d);
            check("sound: switch to new devices", /switch-on-connect/.test(d), d);
        },

        // ---- Bluetooth: a device trusted and blocked -----------------------
        // (needs REBREEZE_TEST_BLUEZ=1; the switch for Bluetooth itself is
        // left alone: it reaches the real /dev/rfkill)
        () => { open("BluetoothPage.qml"); },
        () => {},
        () => {
            const card = all(page, it => it.title === "Test Headphones" && typeof it.clicked === "function" && it.visible)[0];
            if (!card) { check("bluetooth: device trusted", false, "no device (run with REBREEZE_TEST_BLUEZ=1)"); return; }
            card.clicked();
        },
        () => {
            if (page.level !== "device") return;
            all(page, it => it.title === "Trusted" && typeof it.switched === "function" && it.visible)[0].switched(true);
            all(page, it => it.title === "Blocked" && typeof it.switched === "function" && it.visible)[0].switched(true);
        },
        () => {},
        () => {
            if (page.level !== "device") return;
            const log = Sys.run("sh", ["-c", "cat \"$XDG_RUNTIME_DIR/../bluez.log\" 2>/dev/null"]);
            check("bluetooth: device trusted", page.device.trusted === true && /SET \S+dev_AA_BB_CC_DD_EE_01 Trusted dbus.Boolean\(True/.test(log), log);
            check("bluetooth: device blocked", page.device.blocked === true && /SET \S+dev_AA_BB_CC_DD_EE_01 Blocked dbus.Boolean\(True/.test(log), log);
        },

        // ---- Bluetooth: switched off (written to the stand-in for
        // /dev/rfkill that tests/run.sh gives the app) ----------------------
        () => {
            page.level = "";
            const sw = all(page, it => it.title === "Bluetooth" && typeof it.switched === "function")[0];
            const rf = Sys.run("sh", ["-c", "findmnt -n -o SOURCE /dev/rfkill"]);
            // only with the stand-in in place
            if (rf.indexOf("rfkill") < 0 && rf.indexOf("rbtest") < 0 && rf.indexOf("tmp") < 0) { check("bluetooth: switched off", false, "no stand-in for /dev/rfkill: " + rf); return; }
            win.memo.rfkill = rf;
            sw.switched(false);
        },
        () => {},
        () => {
            if (!win.memo.rfkill) return;
            const bytes = Sys.run("sh", ["-c", "od -An -tu1 -v \"$XDG_RUNTIME_DIR/../rfkill\""]).trim().split(/\s+/).map(Number);
            // struct rfkill_event { u32 idx; u8 type, op, soft, hard }: type
            // 2 = Bluetooth, op 3 = change all, soft 1 = blocked
            check("bluetooth: switched off", bytes[4] === 2 && bytes[5] === 3 && bytes[6] === 1, [bytes, win.memo.rfkill]);
        },

        // ---- Printers: adding one with a driver by make and model, and one
        // with a PPD file (needs REBREEZE_TEST_CUPS=1: a CUPS server of the
        // session's own, where the made-up cups-pk-helper really adds them;
        // the drivers are the ones that CUPS offers; AppSocket addresses,
        // since CUPS run as a user may only use the backends anyone may run)
        () => {
            win.memo.cups = Sys.run("sh", ["-c", "case \"$CUPS_SERVER\" in */cups/run/cups.sock) echo yes;; esac"]).trim() === "yes";
            if (!win.memo.cups) { check("printers: driver by make and model", false, "no CUPS of its own (run with REBREEZE_TEST_CUPS=1)"); return; }
            open("DevicesPrinterAdd.qml");
            page.choose({ uri: "socket://rbtest.invalid:9100", info: "Test Printer", makeModel: "", id: "", location: "Office" });
        },
        () => {
            if (!win.memo.cups) return;
            all(page, it => it.title === "Driver" && typeof it.activated === "function")[0].activated("list");
        },
        () => {
            if (!win.memo.cups) return;
            const make = all(page, it => it.title === "Make" && typeof it.activated === "function")[0];
            const drv = DevicesPrinters.drivers().find(d => d.ppd.indexOf("drv:///") === 0) || DevicesPrinters.drivers()[0];
            win.memo.driver = drv;
            make.activated(drv.make);
        },
        () => {
            if (!win.memo.cups) return;
            all(page, it => it.title === "Model and driver" && typeof it.activated === "function")[0].activated(win.memo.driver.ppd);
            all(page, it => it.text === "Add printer" && typeof it.clicked === "function")[0].clicked();
        },
        () => {},
        () => {
            if (!win.memo.cups) return;
            const v = Sys.run("sh", ["-c", "lpstat -v Test_Printer; lpstat -l -p Test_Printer"]);
            const ppd = Sys.run("sh", ["-c", "head -c 4000 \"$(dirname \"$CUPS_SERVER\")/../etc/ppd/Test_Printer.ppd\""]);
            const nick = (/\*NickName:\s*"([^"]*)"/.exec(ppd) || [])[1] || "";
            check("printers: driver by make and model", v.indexOf("socket://rbtest.invalid:9100") >= 0 && /Office/.test(v)
                  && nick !== "" && win.memo.driver.text.indexOf(nick.split(",")[0]) >= 0, [win.memo.driver, nick, v]);
            // a second printer from a PPD file (a copy of the one CUPS made)
            Sys.run("sh", ["-c", "cp \"$(dirname \"$CUPS_SERVER\")/../etc/ppd/Test_Printer.ppd\" \"$HOME/rbtest.ppd\""]);
            win.memo.ppd = Sys.run("sh", ["-c", "realpath \"$HOME/rbtest.ppd\""]).trim();
            open("DevicesPrinterAdd.qml");
            page.choose({ uri: "socket://rbtest.invalid:9101", info: "Test Printer 2", makeModel: "", id: "", location: "" });
        },
        () => {
            if (!win.memo.cups) return;
            all(page, it => it.title === "Driver" && typeof it.activated === "function")[0].activated("file");
        },
        () => {
            if (!win.memo.cups) return;
            all(page, it => it.title === "PPD file" && typeof it.picked === "function")[0].picked(win.memo.ppd);
            all(page, it => it.text === "Add printer" && typeof it.clicked === "function")[0].clicked();
        },
        () => {},
        () => {
            if (!win.memo.cups) return;
            const v = Sys.run("sh", ["-c", "lpstat -v Test_Printer_2"]);
            const same = Sys.run("sh", ["-c", "cmp -s \"$HOME/rbtest.ppd\" \"$(dirname \"$CUPS_SERVER\")/../etc/ppd/Test_Printer_2.ppd\" && echo same"]).trim();
            check("printers: PPD file", v.indexOf("socket://rbtest.invalid:9101") >= 0 && same === "same", [v, same]);
        },

        // ---- Tablet: the area of the tablet that is used ------------------
        () => { open("TabletPage.qml"); },
        () => {
            if (page.pen === "") { check("tablet: tablet area", false, "no pen (run with REBREEZE_TEST_INPUT=1)"); return; }
            all(page, it => it.title === "Use" && typeof it.activated === "function")[0].activated("portion");
        },
        () => {
            if (page.pen === "") return;
            const width = all(page, it => it.title === "Tablet area: width" && typeof it.changed === "function")[0];
            width.changed(60);
            const a = page.area("inputArea");
            check("tablet: tablet area", Math.abs(a[2] - 0.6) < 0.01, a);
        },
    ]
}
