/*
    Opens the store, waits for the catalogue and goes through its pages:
    home, a category with its pages and filters, all apps, a search, one app
    with its permissions, installed apps and updates. It
    never installs or removes anything. With REBREEZE_STORE_SHOTS=folder
    it saves a picture of every page. Run it with tests/run.sh.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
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
                later.name = "all";
                later.then = () => win.go({ page: "browse", query: "krita" });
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
                test.step = 119;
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
                console.warn("RESULT", passed, "passed,", failed, "failed");
                Qt.exit(failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
