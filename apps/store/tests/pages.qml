/*
    Opens the store, waits for the catalogue and goes through its pages:
    home, a category with its pages and filters, all apps, a search, one app
    with its permissions, installed apps and updates, then made-up updates
    (Store.showTestUpdates) with their details and single updates, what
    each update needs afterwards (a restart of the computer, logging out,
    restarting an open app or nothing), installing now, at the restart or
    as asked, the offers after installing, pause, metered connections and
    the tray. The system updates come from a made-up PackageKit on a
    private system bus (tests/fake-packagekit.py). It never installs,
    updates or removes anything: in the test every job is only simulated
    by the store. With REBREEZE_STORE_SHOTS=folder
    it saves a picture of every page. Run it with tests/run.sh.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Store

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property string firstOnPage
    property int totalGraphics: 0
    property var kind: null
    property var meteredAnswer: null

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, Store.grab(win, testOutput + "/" + name + ".png"));
    }
    // the first item below root with this object name
    function find(root, name, seen) {
        if (!root) return null;
        seen = seen || new Set();
        if (seen.has(root)) return null;
        seen.add(root);
        if (root.objectName === name) return root;
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        // models: as a Repeater's model or among the non-visual objects
        if (root.model && typeof root.model === "object" && root.model.objectName !== undefined) kids.push(root.model);
        for (let i = 0; i < (root.resources ? root.resources.length : 0); ++i) kids.push(root.resources[i]);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        for (const k of kids) {
            const r = find(k, name, seen);
            if (r) return r;
        }
        return null;
    }
    function page() { return find(win.contentItem, "pageLoader").item; }
    // every item below root whose object name starts with prefix
    function findAll(root, prefix, out, seen) {
        out = out || [];
        seen = seen || new Set();
        if (!root || seen.has(root)) return out;
        seen.add(root);
        if (typeof root.objectName === "string" && root.objectName.startsWith(prefix)) out.push(root);
        if (root.contentItem && root.contentItem !== root) findAll(root.contentItem, prefix, out, seen);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) findAll(root.children[i], prefix, out, seen);
        return out;
    }
    // scrolls the page so the item is near the top
    function scrollTo(item) {
        const flick = page().contentItem;
        const p = item.mapToItem(flick.contentItem, 0, 0);
        flick.contentY = Math.max(0, Math.min(p.y - Kirigami.Units.gridUnit * 4, flick.contentHeight - flick.height));
    }
    property var krita: null
    property var gimp: null
    property var pkg: null
    property var row: null
    function entry(id) { return Store.updates.find(u => u.id === id) || {}; }
    function wait() { return Store.jobs.length > 0 && test.waited++ < 25; }
    property int waited: 0
    function ids(model) {
        const out = [];
        for (let i = 0; i < model.count; ++i) out.push(model.idAt(i));
        return out;
    }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    // a picture a moment after something happened
    Timer {
        id: later
        property string name
        property var then: null
        interval: 500
        onTriggered: {
            test.shot(name);
            interval = 500;
            if (then) { const f = then; then = null; f(); }
        }
    }

    property int detailsWaits: 0
    Timer {
        interval: 2000
        repeat: true
        running: true
        onTriggered: {
            // the catalogue first
            if (Store.loading) {
                if (test.step++ > 60) { check("catalogue read", false); Qt.exit(1); }
                return;
            }
            if (test.step < 100) {
                test.step = 100;
                check("catalogue read", Store.appCount > 500, Store.appCount);
                check("installed apps found", Store.installedCount > 0, Store.installedCount);
                return;
            }
            switch (test.step++) {
            case 100: {
                const featured = find(page(), "featuredModel");
                check("home shows popular apps", featured && featured.count >= 4, featured ? featured.count : -1);
                test.shot("home");
                win.openCategory("graphics");
                break;
            }
            case 101: {
                const m = find(page(), "browseModel");
                check("category has apps", m && m.count > 20, m ? m.count : -1);
                check("category is sorted by name", m && m.count > 2 && Store.app(m.idAt(0)).name.localeCompare(Store.app(m.idAt(1)).name) <= 0);
                check("category is split into pages", m && m.total > 60 && m.count === 60 && m.pageCount > 1, m ? [m.total, m.count, m.pageCount] : null);
                check("finer categories offered", Store.subcategories("graphics").some(c => c.id === "Photography"));
                test.shot("category");
                {
                    // the title stays at the top once it has scrolled away
                    const g = page(), bar = find(g, "pinnedHeader");
                    const hiddenAtTop = bar && !bar.shown;
                    g.contentY = g.originY + Math.min(900, g.contentHeight - g.height);
                    check("browse title stays at the top", hiddenAtTop && bar.shown && bar.parent === g, bar ? [bar.shown, g.contentY] : null);
                    g.contentY = g.originY;
                }
                test.firstOnPage = m.idAt(0);
                m.page = 1;
                check("second page shows other apps", m.page === 1 && m.idAt(0) !== test.firstOnPage && m.count > 0, [m.page, m.idAt(0)]);
                test.totalGraphics = m.total;
                win.subcategory = "Photography";
                break;
            }
            case 102: {
                const m = find(page(), "browseModel");
                check("finer category filters", m.total > 0 && m.total < test.totalGraphics && m.page === 0, [m.total, test.totalGraphics, m.page]);
                check("finer category apps fit", ids(m).every(id => (Store.app(id).subcategories || []).some(c => c.id === "Photography")));
                test.shot("subcategory");
                win.subcategory = "";
                page().kindIndex = 1;
                // drop-down boxes open the shared NativeMenu (ReBreeze.Style)
                test.kind = find(page(), "kindFilter");
                test.kind.popup.open();
                break;
            }
            case 103: {
                const list = test.kind.nativeMenu;
                check("drop-down list is the shared menu", list.lastIds.length === 3 && !test.kind.popup.visible,
                      [list.lastIds, test.kind.popup.visible]);
                if (testOutput !== "") {
                    test.kind.openNativeList();
                    console.warn("SHOT", "dropdown", list.saveImage(testOutput + "/dropdown.png"));
                }
                list.close();
                const m = find(page(), "browseModel");
                check("source filter", m.kind === "flatpak" && m.total > 0 && m.total < test.totalGraphics && ids(m).every(id => Store.app(id).offers.some(o => o.kind === "flatpak")), m.total);
                page().kindIndex = 0;
                win.openCategory("all");
                break;
            }
            case 104: {
                const m = find(page(), "browseModel");
                check("all apps", m && m.total === Store.appCount, [m ? m.total : -1, Store.appCount]);
                check("all apps has pages", m && m.pageCount === Math.ceil(Store.appCount / 60), m ? m.pageCount : -1);
                const row = find(page(), "subcategories");
                const more = find(page(), "moreSubcategories");
                check("finer categories in one line", row && row.height < win.height / 12, row ? row.height : -1);
                check("more finer categories in a menu", more && more.visible);
                // one from far back: shown first in the line
                win.subcategory = "CardGame";
                const all = page();
                later.name = "all";
                later.then = () => {
                    // the "More" list: search, and choose a second one
                    const list = find(all, "moreList");
                    list.open();
                    // part of the (translated) name of the board games
                    const board = Store.subcategories("all").find(c => c.id === "BoardGame");
                    find(list.contentItem, "moreSearch").text = board ? board.name.slice(0, 5) : "board";
                    later.name = "more-search";
                    later.then = () => {
                        const choices = find(list.contentItem, "moreChoices");
                        check("search in the finer categories", choices.count > 0 && choices.count < Store.subcategories("all").length, choices.count);
                        const model = find(all, "browseModel");
                        const one = model.total;
                        all.toggle("BoardGame");
                        later.name = "more-two";
                        later.then = () => {
                            check("several finer categories at once", win.subcategory === "CardGame,BoardGame" && model.total > one, [win.subcategory, model.total, one]);
                            list.close();
                            later.name = "two-chips";
                            later.then = () => win.go({ page: "browse", query: "krita" });
                            later.interval = 300;
                later.restart();
                        };
                        later.interval = 300;
                later.restart();
                    };
                    later.interval = 300;
                later.restart();
                };
                later.interval = 300;
                later.restart();
                break;
            }
            case 105: {
                const m = find(page(), "browseModel");
                const found = m ? ids(m) : [];
                check("search finds Krita first", found[0] === "org.kde.krita", found.slice(0, 5));
                test.shot("search");
                win.go({ page: "browse", query: "zzqqxxnothing" });
                break;
            }
            case 106: {
                const m = find(page(), "browseModel");
                check("search without results", m && m.count === 0, m ? m.count : -1);
                win.openApp("org.kde.krita");
                // the facts while they are still being looked up
                later.name = "app-loading";
                later.interval = 120;
                later.restart();
                break;
            }
            case 107: {
                const name = find(page(), "appName");
                check("app page shows the name", name && name.text === "Krita", name ? name.text : null);
                const info = Store.app("org.kde.krita");
                check("app has a description", info.description.length > 50);
                check("app has screenshots", info.screenshots.length > 0);
                check("app can be got from Flathub", info.offers.some(o => o.kind === "flatpak" && o.origin === "flathub"), info.offers);
                check("app has links", info.links.some(l => l.type === "homepage") && info.links.length >= 3, info.links.map(l => l.type));
                check("app has releases", info.releases.length > 0 && info.releases[0].version !== "", info.releases.length);
                check("app has an age rating", info.age >= 0, info.age);
                check("app knows its languages", info.languages > 10, info.languages);
                const source = find(page(), "source");
                check("source can be chosen", !source.visible || source.count === info.offers.length);
                break;
            }
            case 108: {
                // the screenshots load from the internet, the permissions from flatpak
                test.shot("app");
                // scrolled down: back, the app and its button stay at the top
                const p = page(), bar = find(p, "pinnedHeader");
                const hiddenAtTop = bar && !bar.shown;
                p.contentItem.contentY = Math.min(800, p.contentItem.contentHeight - p.contentItem.height);
                check("app header stays at the top", hiddenAtTop && bar.shown && bar.parent === p, bar ? [bar.shown, p.contentItem.contentY] : null);
                later.name = "app-scrolled";
                later.then = () => { p.contentItem.contentY = 0; };
                later.start();
                break;
            }
            case 109: {
                const p = page();
                // Flathub: the Flatpak offer
                const info = Store.app("org.kde.krita");
                const flat = info.offers.findIndex(o => o.kind === "flatpak");
                const source = find(p, "source");
                if (source && source.visible) source.currentIndex = flat;
                break;
            }
            case 110: {
                const p = page();
                const perms = p.details.permissions || [];
                check("Flatpak permissions read", perms.length > 0 && p.sandbox >= 0, perms.map(x => x.title));
                check("Flatpak size read", (p.details.downloadSize || "") !== "" || (p.details.installedSize || "") !== "", p.details);
                p.scrollTo(find(p, "releases"));
                test.shot("app-details");
                p.scrollTo(find(p, "information"));
                break;
            }
            case 111:
                test.shot("app-info");
                win.back();
                break;
            case 112:
                check("back goes to the search", win.page === "browse" && win.query === "zzqqxxnothing", win.page + " " + win.query);
                win.go({ page: "installed" });
                break;
            case 113: {
                const m = find(page(), "installedModel");
                check("installed apps listed", m && m.count === Store.installedCount, [m ? m.count : -1, Store.installedCount]);
                // how a message looks (no app is installed for it)
                Store.message("Krita is installed.", false);
                later.name = "toast";
                later.interval = 900;
                later.then = () => win.go({ page: "updates" });
                later.restart();
                break;
            }
            case 114:
            case 115:
            case 116:
            case 117:
            case 118:
                if (Store.checkingUpdates) break;
                test.step = 120;
                // fall through
            case 119:
                check("updates were looked for", Store.updatesChecked || Store.checkingUpdates);
                if (page().upToDate) {
                    // the "up to date" sign sits in the visible part of the page
                    const st = find(page(), "emptyState");
                    const box = st.children[1];
                    const p = box.mapToItem(page(), 0, 0);
                    check("up to date sign is visible", p.y >= 0 && p.y + box.height <= page().height, [p.y, box.height, page().height]);
                }
                test.shot("updates");
                {
                    // the details of a real update, if there is one (read only)
                    const real = findAll(page(), "updateRow:");
                    const sys = find(page(), "systemPackages");
                    if (sys && sys.visible) sys.expanded = true;
                    if (real.length > 0) find(real[real.length - 1], "updateHead").clicked();
                }
                break;
            case 120: {
                const real = findAll(page(), "updateRow:");
                if (real.length > 0) {
                    const r = real[real.length - 1];
                    // the real list can be long (many Flatpaks): give the answer a few more ticks
                    if (!r.detailsLoaded && detailsWaits++ < 5) { test.step = 120; break; }
                    check("real update details answered", r.detailsLoaded, r.entry.key);
                    test.scrollTo(r);
                    test.shot("updates-real");
                }
                // the system updates of the made-up PackageKit, with what
                // its update information says about restarts
                check("system updates from PackageKit", ["kernel-core", "plasma-workspace", "rebreeze-fake-viewer", "rebreeze-fake-docs",
                      "rebreeze-fake-lib"].every(n => entry(n).kind === "package"), Store.updates.map(u => u.id));
                check("restart from the update information", entry("kernel-core").restart === "system" && entry("rebreeze-fake-lib").restart === "system"
                      && entry("rebreeze-fake-viewer").restart === "app" && entry("rebreeze-fake-docs").restart === "none",
                      ["kernel-core", "rebreeze-fake-lib", "rebreeze-fake-viewer", "rebreeze-fake-docs"].map(n => entry(n).restart));
                check("restart by the package name", entry("plasma-workspace").restart === "session" && entry("plasma-workspace").pkRestart === 0,
                      [entry("plasma-workspace").restart, entry("plasma-workspace").pkRestart]);
                check("summary of the real updates", Store.restartSummary.level === "system", Store.restartSummary);
                // made-up updates from here on (nothing real is updated)
                Store.showTestUpdates();
                break;
            }
            case 121: {
                // the rules on their own
                const cases = [
                    ["package", "kernel", 0, false, "system"], ["package", "kernel-modules-extra", 0, false, "system"],
                    ["package", "linux-firmware", 0, false, "system"], ["package", "microcode_ctl", 0, false, "system"],
                    ["package", "amd-gpu-firmware", 0, false, "system"], ["package", "glibc-common", 0, false, "system"],
                    ["package", "systemd-udev", 0, false, "system"], ["package", "dbus-broker", 0, false, "system"],
                    ["package", "mesa-dri-drivers", 0, false, "system"], ["package", "kmod-nvidia", 0, false, "system"],
                    ["package", "kwin-wayland", 0, false, "session"], ["package", "qt6-qtbase", 0, false, "session"],
                    ["package", "plasma-desktop", 0, false, "session"], ["package", "libfoo", 3, false, "session"],
                    ["package", "libfoo", 5, false, "session"], ["package", "libfoo", 6, false, "system"],
                    ["package", "libfoo", 4, false, "system"], ["package", "libfoo", 2, false, "app"],
                    ["package", "nano", 1, false, "none"], ["package", "nano", 0, false, "none"],
                    ["package", "firefox", 0, true, "app"], ["package", "kwin-wayland", 0, true, "session"],
                    ["flatpak", "org.kde.krita", 0, true, "app"], ["flatpak", "org.kde.krita", 0, false, "none"],
                    ["flatpak", "kernel", 4, false, "none"]
                ];
                const wrong = cases.filter(c => Store.classifyRestart(c[0], c[1], c[2], c[3]).level !== c[4]);
                check("restart rules", wrong.length === 0, wrong.map(c => c[1] + " " + c[2] + " → " + Store.classifyRestart(c[0], c[1], c[2], c[3]).level));
                check("a reason for each", cases.every(c => Store.classifyRestart(c[0], c[1], c[2], c[3]).reason !== ""));
                const rows = findAll(page(), "updateRow:");
                check("every update has a row", rows.length === Store.updates.length && rows.length >= 2, [rows.length, Store.updates.length]);
                check("every update has its own button", rows.every(r => find(r, "updateOne") !== null && r.phase === "idle"), rows.map(r => r.phase));
                check("update all is there", find(page(), "updateAll") !== null && find(page(), "updateAll").enabled);
                check("runtimes have a group of their own", find(page(), "componentsHeading").visible && find(page(), "componentsHeading").text === "System components"
                      && entry("org.freedesktop.Platform").component === true && find(page(), "updateRow:org.freedesktop.Platform") !== null,
                      find(page(), "componentsHeading").text);
                find(page(), "systemPackages").expanded = true;
                const want = { "org.kde.krita": "app", "org.gimp.GIMP": "none", "rebreeze-test-package": "system", "kernel-core": "system",
                               "plasma-workspace": "session", "rebreeze-test-viewer": "app", "rebreeze-test-docs": "none" };
                const got = Object.keys(want).map(id => [id, entry(id).restart]);
                check("each update knows its restart", got.every(g => g[1] === want[g[0]]), got);
                check("restart tags", Object.keys(want).every(id => {
                    const r = find(page(), "updateRow:" + id);
                    return r && find(r, "restartTag").visible === (want[id] !== "none");
                }));
                check("restart summary", Store.restartSummary.level === "system" && find(page(), "restartSummary").visible
                      && Store.restartSummary.apps.indexOf("Krita") >= 0 && Store.restartSummary.apps.indexOf("rebreeze-test-viewer") >= 0,
                      Store.restartSummary);
                test.krita = find(page(), "updateRow:org.kde.krita");
                test.gimp = find(page(), "updateRow:org.gimp.GIMP");
                test.pkg = find(page(), "updateRow:rebreeze-test-package");
                find(test.krita, "updateHead").clicked();
                break;
            }
            case 122: {
                const rows = findAll(page(), "updateRow:");
                check("update buttons are visible", rows.every(r => find(r, "updateOne").visible), rows.map(r => find(r, "updateOne").visible));
                const k = test.krita;
                check("update details open", k.expanded && find(k, "updateDetails").visible && find(k, "updateDetails").height > 100,
                      [k.expanded, find(k, "updateDetails").visible, find(k, "updateDetails").height]);
                check("update details show the versions", find(k, "installedVersion").value === k.entry.installedVersion
                      && find(k, "newVersion").value === k.entry.version && k.entry.version !== "",
                      [find(k, "installedVersion").value, find(k, "newVersion").value]);
                check("update details show release notes", k.releases.length > 0, k.releases.length);
                test.shot("update-details");
                find(test.pkg, "updateHead").clicked();
                break;
            }
            case 123: {
                const p = test.pkg;
                check("package update details read", p.detailsLoaded && find(p, "updateText").text.indexOf("made-up") >= 0
                      && (p.details.cves || []).length === 1, p.details);
                check("security update is marked", find(p, "securityTag").visible);
                test.scrollTo(p);
                test.shot("update-package");
                page().contentItem.contentY = 0;
                // one by one: they wait in the queue and run in turn
                find(test.krita, "updateOne").clicked();
                if (test.gimp) find(test.gimp, "updateOne").clicked();
                find(test.pkg, "updateOne").clicked();
                check("single updates are queued", Store.jobs.length >= 2 && Store.jobs.some(j => j.keys.indexOf(test.krita.key) >= 0),
                      Store.jobs.map(j => j.keys));
                check("an update shows its progress", ["running", "queued"].indexOf(test.krita.phase) >= 0
                      && test.pkg.phase === "queued", [test.krita.phase, test.pkg.phase]);
                later.name = "update-progress";
                later.interval = 350;
                later.restart();
                break;
            }
            case 124:
                // every finished job reads the installed apps again (rpm):
                // wait until the queue is empty
                if (Store.jobs.length > 0 && test.waited++ < 15) test.step = 124;
                break;
            case 125: {
                check("a single update ends done", test.krita.phase === "done", test.krita.phase);
                if (test.gimp) check("a failed update shows why", test.gimp.phase === "failed" && test.gimp.result.error !== "", test.gimp.result);
                check("a system package waits for the restart", test.pkg.phase === "restart" && Store.restartPending, [test.pkg.phase, Store.restartPending]);
                check("done updates are not counted", Store.pendingUpdates === (test.gimp ? 6 : 5), Store.pendingUpdates);
                if (test.gimp) {
                    find(test.gimp, "updateHead").clicked();
                    test.scrollTo(test.gimp);
                }
                later.name = "update-results";
                later.restart();
                break;
            }
            case 126: {
                // after installing: the restart for the system packages, and
                // Krita (open) to be started again
                check("updated open app offered a restart", Store.restartApps.length === 1 && Store.restartApps[0].name === "Krita"
                      && find(page(), "restartAppsCard").visible, Store.restartApps);
                check("restart offered after the offline update", find(page(), "restartCard").visible && !find(page(), "logoutCard").visible);
                const tray = Store.trayState(false);
                check("tray shows the restart", tray.reboot && tray.active && tray.icon === "system-reboot", tray);
                check("tray stays quiet while the store is open", !Store.trayState(true).active);
                page().contentItem.contentY = 0;
                later.name = "update-restart";
                later.then = () => {
                    find(page(), "restartApp:org.kde.krita").clicked();
                    find(find(page(), "restartCard"), "restartAction").clicked();
                    check("app restarted", Store.testRestartedApps().indexOf("Krita") >= 0 && Store.restartApps.length === 0, Store.testRestartedApps());
                    check("restart asked for", Store.testRestartedApps().indexOf("reboot") >= 0);
                    find(find(page(), "restartCard"), "later").clicked();
                    check("later hides the offer", !find(page(), "restartCard").visible && Store.restartPending);
                };
                later.restart();
                break;
            }
            case 127:
                // right away: the desktop part only needs logging out
                Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "Apply", "now");
                check("install mode from the settings", Store.applyMode === "now", Store.applyMode);
                Store.showTestUpdates();
                find(page(), "systemPackages").expanded = true;
                test.waited = 0;
                test.row = find(page(), "updateRow:plasma-workspace");
                find(test.row, "updateOne").clicked();
                break;
            case 128:
                if (wait()) test.step = 128;
                break;
            case 129: {
                check("installed right away", test.row.phase === "done" && !Store.restartPending, [test.row.phase, Store.restartPending]);
                check("log out offered for the desktop", Store.restartNeeded === "session" && find(page(), "logoutCard").visible
                      && !find(page(), "restartCard").visible, Store.restartNeeded);
                const tray = Store.trayState(false);
                check("tray shows logging out", !tray.reboot && tray.active && tray.icon === "system-log-out", tray);
                test.scrollTo(find(page(), "logoutCard"));
                later.name = "update-logout";
                later.then = () => {
                    find(find(page(), "logoutCard"), "restartAction").clicked();
                    check("log out asked for", Store.testRestartedApps().indexOf("logout") >= 0);
                    test.waited = 0;
                    test.row = find(page(), "updateRow:kernel-core");
                    find(test.row, "updateOne").clicked();
                };
                later.restart();
                break;
            }
            case 130:
                if (wait()) test.step = 130;
                break;
            case 131: {
                check("a new kernel asks for a restart", test.row.phase === "done" && Store.restartNeeded === "system"
                      && find(page(), "restartCard").visible && !find(page(), "logoutCard").visible, [test.row.phase, Store.restartNeeded]);
                check("tray shows the restart after installing", Store.trayState(false).reboot);
                page().contentItem.contentY = 0;
                later.name = "update-now-restart";
                later.then = () => {
                    // ask each time: the button asks first, then installs as chosen
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "Apply", "ask");
                    Store.showTestUpdates();
                    find(page(), "systemPackages").expanded = true;
                    test.waited = 0;
                    test.row = find(page(), "updateRow:rebreeze-test-docs");
                    const one = find(test.row, "updateOne");
                    one.clicked();
                    const menu = find(one, "rowWhen");
                    check("ask each time asks first", menu && menu.visible && Store.jobs.length === 0, [menu ? menu.visible : null, Store.jobs.length]);
                    later.name = "update-ask";
                    later.then = () => { menu.close(); menu.chosen("now"); };
                    later.interval = 300;
                    later.restart();
                };
                later.restart();
                break;
            }
            case 132:
                if (wait()) test.step = 132;
                break;
            case 133: {
                check("installed as chosen", test.row.phase === "done", test.row.phase);
                check("no restart asked when none is needed", Store.restartNeeded === "" && !Store.restartPending && !find(page(), "restartCard").visible
                      && !find(page(), "logoutCard").visible && !Store.trayState(false).reboot, [Store.restartNeeded, Store.restartPending]);
                // pause, metered, notifications
                const today = new Date();
                const until = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 14);
                Store.testWriteConfig("PlasmaDiscoverUpdates", "Global", "UseUnattendedUpdates", true);
                Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "PausedUntil", Qt.formatDate(until, "yyyy-MM-dd"));
                check("paused", Store.paused && find(page(), "pausedNotice").visible && Store.pausedUntil.getDate() === until.getDate(), Store.pausedUntil);
                check("no automatic updates while paused", Store.automaticPlan(false).why === "paused", Store.automaticPlan(false));
                check("no pop-ups while paused", !Store.trayState(false).notify && !Store.trayState(false).active);
                page().contentItem.contentY = 0;
                later.name = "update-paused";
                later.then = () => {
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "PausedUntil", Qt.formatDate(new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1), "yyyy-MM-dd"));
                    check("a pause ends", !Store.paused && !find(page(), "pausedNotice").visible);
                    check("automatic updates run", Store.automaticPlan(false).run === true && Store.automaticPlan(false).install === false,
                          Store.automaticPlan(false));
                    check("not on a metered connection", Store.automaticPlan(true).why === "metered");
                    check("the connection is not metered", Store.metered() === false);
                    // the tray asks without waiting (S-17): the answer comes later
                    test.meteredAnswer = null;
                    Store.meteredAnswered.connect(m => { test.meteredAnswer = m; });
                    Store.askMetered();
                    check("metered: asked without waiting", test.meteredAnswer === null);
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "MeteredDownloads", true);
                    check("metered allowed", Store.automaticPlan(true).run === true);
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "Apply", "now");
                    check("installs by itself", Store.automaticPlan(false).install === true && Store.automaticPlan(false).offline === false);
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "Automatic", "download");
                    check("download only", Store.automaticPlan(false).install === false);
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "SystemPackages", false);
                    check("only Flatpaks", Store.automaticPlan(false).packages === false && Store.automaticPlan(false).flatpaks === true);
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", -1);
                    check("never checks", Store.automaticPlan(false).why === "never");
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "SecurityOnly", true);
                    check("security updates are told", Store.trayState(false).notify && Store.trayState(false).security);
                    Store.testWriteConfig("PlasmaDiscoverUpdates", "ReBreeze", "Notifications", false);
                    check("notifications off", !Store.trayState(false).notify && !Store.trayState(false).active);
                };
                later.restart();
                break;
            }
            case 134:
                // "Update all" can be cancelled (S-08): the job ends as cancelled, its updates say so
                Store.showTestUpdates();
                Store.updateAll();
                check("update all runs as a job", Store.jobs.some(j => j.appId === "" && j.action === "update"), Store.jobs);
                Store.cancel("");
                break;
            case 135:
                check("update all cancelled: job gone", !Store.jobs.some(j => j.appId === ""), Store.jobs);
                check("metered: the later answer says not metered", test.meteredAnswer === false, test.meteredAnswer);
                check("update all cancelled: updates say so", Object.keys(Store.updateResults).length > 0
                      && Object.values(Store.updateResults).every(r => r.ok === false && r.error === "Cancelled."), Store.updateResults);
                break;
            case 136:
                // a job that reports nothing is ended by the watchdog (1.5 s in the tests), the queue goes on
                Store.testHang();
                check("hanging job is queued", Store.jobs.some(j => j.appId === "test-hang" && j.running));
                break;
            case 137:
                break;
            case 138:
                check("hanging job ended by the watchdog", !Store.jobs.some(j => j.appId === "test-hang"), Store.jobs);
                console.warn("RESULT", passed, "passed,", failed, "failed");
                Qt.exit(failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
