/*
    Opens the store, waits for the catalogue and goes through its pages:
    home, a category with its pages and filters, all apps, a search, one app
    with its permissions, installed apps and updates, then made-up updates
    (Store.showTestUpdates) with their details and single updates. It
    never installs, updates or removes anything: in the test every job is
    only simulated by the store. With REBREEZE_STORE_SHOTS=folder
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
                    find(list.contentItem, "moreSearch").text = "board";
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
                    check("real update details answered", r.detailsLoaded, r.entry.key);
                    test.scrollTo(r);
                    test.shot("updates-real");
                }
                // made-up updates from here on (nothing real is updated)
                Store.showTestUpdates();
                break;
            }
            case 121: {
                const rows = findAll(page(), "updateRow:");
                check("every update has a row", rows.length === Store.updates.length && rows.length >= 2, [rows.length, Store.updates.length]);
                check("every update has its own button", rows.every(r => find(r, "updateOne") !== null && r.phase === "idle"), rows.map(r => r.phase));
                check("update all is there", find(page(), "updateAll") !== null && find(page(), "updateAll").enabled);
                find(page(), "systemPackages").expanded = true;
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
                      find(k, "updateDetails").height);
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
                check("done updates are not counted", Store.pendingUpdates === (test.gimp ? 1 : 0), Store.pendingUpdates);
                if (test.gimp) {
                    find(test.gimp, "updateHead").clicked();
                    test.scrollTo(test.gimp);
                }
                later.name = "update-results";
                later.restart();
                break;
            }
            case 126:
                console.warn("RESULT", passed, "passed,", failed, "failed");
                Qt.exit(failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
