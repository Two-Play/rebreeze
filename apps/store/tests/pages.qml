/*
    Opens the store, waits for the catalogue and goes through its pages:
    home, a category, a search, one app, installed apps and updates. It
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
                test.shot("category");
                win.go({ page: "browse", query: "krita" });
                break;
            }
            case 102: {
                const m = find(page(), "browseModel");
                const found = m ? ids(m) : [];
                check("search finds Krita first", found[0] === "org.kde.krita", found.slice(0, 5));
                test.shot("search");
                win.go({ page: "browse", query: "zzqqxxnothing" });
                break;
            }
            case 103: {
                const m = find(page(), "browseModel");
                check("search without results", m && m.count === 0, m ? m.count : -1);
                win.openApp("org.kde.krita");
                break;
            }
            case 104: {
                const name = find(page(), "appName");
                check("app page shows the name", name && name.text === "Krita", name ? name.text : null);
                const info = Store.app("org.kde.krita");
                check("app has a description", info.description.length > 50);
                check("app has screenshots", info.screenshots.length > 0);
                check("app can be got from Flathub", info.offers.some(o => o.kind === "flatpak" && o.origin === "flathub"), info.offers);
                const source = find(page(), "source");
                check("source can be chosen", !source.visible || source.count === info.offers.length);
                break;
            }
            case 105:
                // the screenshots load from the internet
                test.shot("app");
                win.back();
                break;
            case 106:
                check("back goes to the search", win.page === "browse" && win.query === "zzqqxxnothing", win.page + " " + win.query);
                win.go({ page: "installed" });
                break;
            case 107: {
                const m = find(page(), "installedModel");
                check("installed apps listed", m && m.count === Store.installedCount, [m ? m.count : -1, Store.installedCount]);
                test.shot("installed");
                win.go({ page: "updates" });
                break;
            }
            case 108:
            case 109:
            case 110:
            case 111:
            case 112:
                if (Store.checkingUpdates) break;
                test.step = 113;
                // fall through
            case 113:
                check("updates were looked for", Store.updatesChecked || Store.checkingUpdates);
                test.shot("updates");
                console.warn("RESULT", passed, "passed,", failed, "failed");
                Qt.exit(failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
