/*
    Opens the file manager, goes to the test folder and checks the list
    (sorting, folders first, hidden files, filter, selection, new folder
    with renaming, views). With REBREEZE_FILES_SHOTS=folder it saves a
    picture of every step. Run it with tests/run.sh.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Files
import ReBreeze.Ui.Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int waited: 0
    property int before: 0

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(win, testOutput + "/" + name + ".png"));
    }
    function key(k, mods, text) {
        TestTools.key(win, k, mods || 0, text || "");
    }
    // the NativeMenu of the command bar
    function barMenu() {
        const find = o => {
            const d = o.data;
            for (let i = 0; d && i < d.length; ++i) {
                const c = d[i];
                if (c && c.lastIds !== undefined && c.lastIds.indexOf("selectAll") >= 0 && c.lastIds.indexOf("invert") >= 0) return c;
                const r = c && c.data ? find(c) : null;
                if (r) return r;
            }
            return null;
        };
        return find(win.contentItem);
    }
    function findItem(o, test) {
        const d = o.children;
        for (let i = 0; d && i < d.length; ++i) {
            if (test(d[i])) return d[i];
            const r = findItem(d[i], test);
            if (r) return r;
        }
        return null;
    }
    // a left click on a row of the file list, as if the click before it
    // was "ago" milliseconds earlier (the view's own press and release)
    function clickRow(row, ago) {
        const v = win.tab.view;
        const mouse = { button: Qt.LeftButton, buttons: Qt.LeftButton, modifiers: 0, x: 4, y: 4, accepted: true };
        v.lastPress = Date.now() - ago;
        v.itemPressed(row, mouse, v);
        v.itemReleased(row, mouse);
    }
    // a second later: renaming or not
    Timer {
        id: renameCheck
        property string name
        property bool expected
        interval: 1000
        onTriggered: {
            const v = test.win.tab.view;
            test.check(name, (v.renamingUrl !== "") === expected, v.renamingUrl);
            if (v.renamingUrl !== "") test.key(Qt.Key_Escape);
        }
    }
    function names() {
        const m = win.tab.folder, out = [];
        for (let i = 0; i < m.count; ++i) out.push(m.get(i).name);
        return out;
    }

    FolderModel {
        id: projekte
        url: testDir + "/Projekte"
    }

    Component.onCompleted: {
        Files.viewMode = "details";
        Files.showHidden = false;
        Files.sortKey = "name";
        Files.descending = false;
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: {
            const t = win.tab;
            const m = t.folder;
            switch (test.step++) {
            case 0:
                check("starts on home", t.isHome, t.url);
                test.shot("home");
                t.navigate(testDir);
                break;
            case 1: {
                // the first folder may take a moment in a fresh session
                if ((m.loading || m.count === 0) && test.waited++ < 10) {
                    test.step--;
                    break;
                }
                test.waited = 0;
                const n = names();
                check("folder read", m.count === 7, n);
                check("folders first", n[0] === "Bilder" && n[1] === "Projekte", n);
                check("natural order", n.indexOf("notiz 2.txt") < n.indexOf("notiz 10.txt"), n);
                check("hidden not shown", n.indexOf(".versteckt") < 0, n);
                check("title", t.title === "Testordner", t.title);
                test.shot("details");
                // "Group by" date: the 2024 note is last, in its own group
                Files.groupKey = "modified";
                {
                    const last = m.get(m.count - 1);
                    check("grouped by date", last.name === "notiz 1.txt" && last.group === i18nc("date group", "A long time ago")
                          && m.get(0).group === i18nc("date group", "Today"), last.name + " " + last.group + " / " + m.get(0).group);
                }
                test.shot("grouped");
                Files.groupKey = "";
                Files.sortKey = "size";
                Files.descending = true;
                break;
            }
            case 2: {
                const n = names();
                check("sorted by size, folders still first", n.slice(0, 2).sort().join() === "Bilder,Projekte" && n[2] === "groß.bin", n);
                Files.sortKey = "name";
                Files.descending = false;
                Files.showHidden = true;
                break;
            }
            case 3:
                check("hidden shown", names().indexOf(".versteckt") >= 0, names());
                Files.showHidden = false;
                m.filter = "notiz";
                break;
            case 4:
                check("filter", m.count === 3, names());
                m.filter = "";
                m.select(2);
                m.toggle(4);
                break;
            case 5:
                check("selection", m.selectionCount === 2 && m.isSelected(2) && m.isSelected(4), m.selectedRows());
                m.selectRange(1, 3, false);
                check("range", m.selectionCount === 3, m.selectedRows());
                Files.showDetailsPane = true;
                m.select(m.indexOfName("seite.html"));
                break;
            case 6:
                test.shot("details-pane");
                Files.showDetailsPane = false;
                Files.properties([testDir + "/seite.html"]);
                break;
            case 7: {
                const p = win.lastProperties;
                check("properties window", p !== null && p.visible, p);
                if (p) {
                    check("properties: title", p.title.indexOf("seite.html") >= 0, p.title);
                    console.warn("SHOT", "properties", TestTools.grab(p, testOutput + "/properties.png"));
                    p.page = "permissions";
                }
                break;
            }
            case 8: {
                const p = win.lastProperties;
                if (p) {
                    if (testOutput !== "") console.warn("SHOT", "properties-permissions", TestTools.grab(p, testOutput + "/properties-permissions.png"));
                    p.page = "details";
                }
                break;
            }
            case 9: {
                const p = win.lastProperties;
                if (p) {
                    check("properties: details read", !p.fileDetails.loading && p.fileDetails.entries.length > 3, p.fileDetails.entries.length);
                    if (testOutput !== "") console.warn("SHOT", "properties-details", TestTools.grab(p, testOutput + "/properties-details.png"));
                    p.page = "checksum";
                    p.verifyText = "B0693DC92F76E08BF1485B3DD9B514A2E31DFD6F39422A6B60EDB722671DC98F  seite.html";
                }
                break;
            }
            case 10: {
                const p = win.lastProperties;
                if (p) {
                    check("properties: checksum matches", p.fileDetails.checksums.sha256 === "b0693dc92f76e08bf1485b3dd9b514a2e31dfd6f39422a6b60edb722671dc98f", JSON.stringify(p.fileDetails.checksums));
                    if (testOutput !== "") console.warn("SHOT", "properties-checksum", TestTools.grab(p, testOutput + "/properties-checksum.png"));
                    p.close();
                }
                t.newFolder();
                break;
            }
            case 11: {
                const r = m.indexOfName(i18n("New folder"));
                check("new folder created and selected", r >= 0 && m.isSelected(r), names());
                check("rename started", t.view.renamingUrl !== "", t.view.renamingUrl);
                test.shot("new-folder");
                // arrows past the end of the name stay in the field
                const before = t.view.renamingUrl;
                for (let i = 0; i < 20; ++i) key(Qt.Key_Right);
                key(Qt.Key_Down);
                key(Qt.Key_Up);
                check("rename keeps arrow keys", t.view.renamingUrl === before && m.isSelected(r) && m.selectionCount === 1, t.view.renamingUrl + " " + m.selectedRows());
                t.view.finishRename(t.view.renamingUrl, "Neu benannt", true);
                break;
            }
            case 12:
                check("renamed", m.indexOfName("Neu benannt") >= 0, names());
                // keyboard: Home, Down, Shift+Down
                t.view.forceActiveFocus();
                key(Qt.Key_Home);
                key(Qt.Key_Down);
                key(Qt.Key_Down, Qt.ShiftModifier);
                check("arrow keys select", m.selectionCount === 2 && m.isSelected(1) && m.isSelected(2), m.selectedRows());
                key(Qt.Key_S, 0, "s");
                check("type-ahead", m.selectionCount === 1 && m.isSelected(m.indexOfName("seite.html")), m.selectedRows());
                key(Qt.Key_A, Qt.ControlModifier);
                check("Ctrl+A", m.selectionCount === m.count, m.selectionCount);
                key(Qt.Key_Escape);
                check("Esc clears", m.selectionCount === 0, m.selectionCount);
                // copy a file into a subfolder
                m.select(m.indexOfName("notiz 2.txt"));
                key(Qt.Key_C, Qt.ControlModifier);
                Files.paste(testDir + "/Projekte");
                break;
            case 13:
                check("pasted into subfolder", projekte.indexOfName("notiz 2.txt") >= 0, projekte.count);
                check("undo available", Files.canUndo, Files.undoText);
                Files.undo();
                // the context menu is prepared for the selection
                m.select(m.indexOfName("seite.html"));
                t.view.contextMenu.openFor(m.indexOfName("seite.html"), Qt.point(200, 60));
                break;
            case 14: {
                const cm = t.view.contextMenu;
                check("context menu for the selection", cm.urls.length === 1 && cm.item.name === "seite.html", cm.urls);
                // a real QMenu (it needs real input to appear on Wayland): it
                // holds the file's entries and is placed right at the pointer
                const at = t.view.mapToItem(null, 200, 60);
                const ids = cm.qmenu.lastIds, p = cm.qmenu.lastPoint;
                check("context menu entries", ids.indexOf("open") >= 0 && ids.indexOf("rename") >= 0 && ids.indexOf("properties") >= 0
                      && ids.indexOf("openWithDialog") >= 0, ids);
                check("context menu at the pointer", Math.abs(p.x - at.x) < 1 && Math.abs(p.y - at.y) < 1,
                      Math.round(p.x) + "," + Math.round(p.y) + " pointer " + Math.round(at.x) + "," + Math.round(at.y));
                cm.openFor(m.indexOfName("seite.html"), Qt.point(200, 60));
                if (testOutput !== "") console.warn("SHOT", "context-menu", cm.qmenu.saveImage(testOutput + "/context-menu.png"));
                cm.closeAll();
                cm.openFor(-1, Qt.point(300, 120));
                check("free menu: choices", cm.qmenu.lastIds.indexOf("sort:name") >= 0 && cm.qmenu.lastIds.indexOf("hidden") >= 0, cm.qmenu.lastIds);
                if (testOutput !== "") console.warn("SHOT", "context-menu-free", cm.qmenu.saveImage(testOutput + "/context-menu-free.png"));
                if (testOutput !== "") console.warn("SHOT", "context-menu-sort", cm.qmenu.saveImage(testOutput + "/context-menu-sort.png", 1));
                cm.closeAll();
                // the bar's dropdowns are the same kind of menu
                win.tab.openMoreMenu();
                {
                    const bm = test.barMenu();
                    check("bar menu", bm !== null && bm.lastIds.indexOf("selectAll") >= 0, bm ? bm.lastIds : "none");
                    if (bm && testOutput !== "") console.warn("SHOT", "bar-menu", bm.saveImage(testOutput + "/bar-menu.png"));
                    if (bm) bm.close();
                    const bar = test.findItem(win.contentItem, o => typeof o.viewEntries === "function");
                    if (bm && bar) {
                        bm.popup(bar, 0, 0, bar.viewEntries());
                        if (testOutput !== "") console.warn("SHOT", "view-menu", bm.saveImage(testOutput + "/view-menu.png"));
                        bm.close();
                    }
                }
                Files.viewMode = "icons";
                Files.iconSize = 96;
                break;
            }
            case 15: {
                // KIO's undo runs on its own; a step later it is surely done
                check("undo takes the copy back", projekte.indexOfName("notiz 2.txt") < 0, projekte.count);
                test.shot("icons");
                // a very long name, typed in and confirmed with Enter
                const r = m.indexOfName("notiz 10.txt");
                m.select(r);
                t.view.startRename();
                const long = "notiz mit einem sehr sehr langen Namen der nicht in eine Zeile passt und weitergeht bis zum Ende";
                for (const c of long) key(c === " " ? Qt.Key_Space : Qt.Key_A, 0, c);
                key(Qt.Key_Return, 0, "\r");
                check("long rename ends with Enter", t.view.renamingUrl === "", t.view.renamingUrl);
                break;
            }
            case 16:
                check("long name renamed", m.indexOfName("notiz mit einem sehr sehr langen Namen der nicht in eine Zeile passt und weitergeht bis zum Ende.txt") >= 0, names());
                test.shot("icons-long");
                Files.viewMode = "tiles";
                break;
            case 17:
                test.shot("tiles");
                Files.viewMode = "details";
                t.navigate(testDir + "/Bilder");
                break;
            case 18:
                check("into subfolder", t.title === "Bilder", t.title);
                t.up();
                break;
            case 19:
                check("up again", t.title === "Testordner", t.title);
                check("came-from folder selected", m.isSelected(m.indexOfName("Bilder")), m.selectedRows());
                t.back();
                break;
            case 20:
                check("back", t.title === "Bilder", t.title);
                win.newTab(testDir);
                break;
            case 21:
                check("second tab", win.tabCount === 2 && win.currentIndex === 1, win.tabCount);
                test.shot("tabs");
                {
                    // dragging the tab to the front keeps both tabs as they are
                    const second = win.tab.url, first = win.tabAt(0).url;
                    win.moveTab(1, 0);
                    check("tab moved", win.currentIndex === 0 && win.tab.url === second && win.tabAt(1).url === first,
                          win.currentIndex + " " + win.tab.url + " " + win.tabAt(1).url);
                    win.moveTab(0, 1);
                }
                Files.ownTitleBar = true;
                break;
            case 22:
                check("own title bar", (win.flags & Qt.FramelessWindowHint) !== 0 && win.visible, win.flags);
                test.shot("titlebar");
                Files.ownTitleBar = false;
                break;
            case 23:
                t.navigate(Files.searchUrl(testDir, "notiz"));
                break;
            case 24:
                // the search may take a while to start in the test session
                if (m.loading && test.waited++ < 10) test.step--;
                else {
                    check("recursive search", m.isSearch && m.count === 3, names() + " loading: " + m.loading);
                    test.shot("search");
                    test.waited = 0;
                }
                if (test.step === 25) {
                    // archives: two notes packed into a zip
                    t.navigate(testDir);
                    Archives.compress([testDir + "/notiz 1.txt", testDir + "/notiz 2.txt"], "zip");
                }
                break;
            case 25:
                if (m.indexOfName("Testordner.zip") < 0 && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("zip made", m.indexOfName("Testordner.zip") >= 0, names());
                m.select(m.indexOfName("Testordner.zip"));
                t.view.contextMenu.openFor(m.indexOfName("Testordner.zip"), Qt.point(100, 100));
                check("archive menu", t.view.contextMenu.qmenu.lastIds.indexOf("extractHere") >= 0
                      && t.view.contextMenu.qmenu.lastIds.indexOf("extractTo") >= 0, t.view.contextMenu.qmenu.lastIds);
                t.view.contextMenu.closeAll();
                // opened like a folder
                t.view.activateSelection();
                break;
            case 26:
                if ((m.loading || m.count === 0) && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("zip opens as a folder", t.url.startsWith("zip:") && m.count === 2, t.url + " " + names());
                check("up from the zip", Files.parentUrl(t.url).toString().replace(/\/$/, "") === testDir.toString(), Files.parentUrl(t.url));
                test.shot("archive");
                t.extractAll();
                break;
            case 27:
                if (m.indexOfName("Testordner") < 0 && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("extracted into a folder", t.url.replace(/\/$/, "") === testDir.toString() && m.indexOfName("Testordner") >= 0, t.url + " " + names());
                test.shot("extracted");
                // one file in a tar.gz comes out as it is, next to the old one
                Archives.compress([testDir + "/seite.html"], "tar.gz");
                break;
            case 28:
                if (m.indexOfName("seite.tar.gz") < 0 && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("tar.gz made", m.indexOfName("seite.tar.gz") >= 0, names());
                test.before = m.count;
                Archives.extract([testDir + "/seite.tar.gz"], testDir, false);
                break;
            case 29:
                if (m.count === test.before && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("extracted here", m.count === test.before + 1 && names().filter(n => n.startsWith("seite") && n.endsWith(".html")).length === 2, names());
                break;
            case 30: {
                // click timing: a slow second click renames within a second
                const v = t.view;
                check("click timing below a second", v.slowClickGap <= 1000 && v.renameDelay <= 1000, v.slowClickGap + " " + v.renameDelay);
                const r = m.indexOfName("seite.html");
                test.clickRow(r, 100000);
                check("click selects", m.isSelected(r) && m.selectionCount === 1, m.selectedRows());
                test.clickRow(r, v.slowClickGap + 20);
                renameCheck.name = "slow second click renames within a second";
                renameCheck.expected = true;
                renameCheck.restart();
                break;
            }
            case 31: {
                // two quick clicks are a double click, never a rename
                const v = t.view;
                const r = m.indexOfName("seite.html");
                test.clickRow(r, 100000);
                test.clickRow(r, Math.max(1, v.doubleClickTime - 150));
                renameCheck.name = "quick second click does not rename";
                renameCheck.expected = false;
                renameCheck.restart();
                break;
            }
            default:
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed ? 1 : 0);
            }
        }
    }
}
