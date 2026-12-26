/*
    Opens the file manager, goes to the test folder and checks the list
    (sorting, folders first, hidden files, filter, selection, new folder
    with renaming, views). With REBREEZE_FILES_SHOTS=folder it saves a
    picture of every step. Run it with tests/run.sh.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Files
import org.kde.kirigami as Kirigami
import ReBreeze.Ui.Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int waited: 0
    property int before: 0
    property var reopened: null

    property bool many: false
    // F-11: very many tabs scroll instead of running over the window buttons and the
    // current tab stays in view; a tab with only its icon left has its title as a tool tip
    // (F-18); F-29: the widths of the detail columns are kept
    function manyTabsBefore() {
        const strip = findItem(win.contentItem, c => c.objectName === "tabStrip");
        for (let i = 0; i < 24; ++i) win.newTab(testDir);
        const last = strip.tabAt(win.currentIndex);
        const vis = i => i * strip.tabWidth - strip.scrollX >= -1 && (i + 1) * strip.tabWidth - strip.scrollX <= strip.tabsRoom + 1;
        check("many tabs: the row overflows and scrolls", win.tabCount === 26 && strip.tabsOverflow > 0 && strip.scrollX > 0, [win.tabCount, strip.tabsOverflow, strip.scrollX]);
        check("many tabs: the current tab is in view, left of the buttons", last !== null && vis(win.currentIndex)
              && strip.leadingSpace + strip.tabsRoom <= strip.width - strip.windowButtons.width, [strip.tabsRoom, strip.width, strip.windowButtons.width]);
        win.currentIndex = 0;
        check("many tabs: the first tab is in view again", strip.scrollX === 0 && vis(0), strip.scrollX);
    }
    function manyTabsAfter() {
        const strip = findItem(win.contentItem, c => c.objectName === "tabStrip");
        const t0 = strip.tabAt(3);
        check("many tabs: an icon-only tab has the title as tool tip", t0.titleCut && t0.tip.text === t0.title && t0.title !== "", [t0.titleCut, t0.tip.text, t0.width]);
        check("tab tool tip is plain text", t0.tip.contentItem.textFormat === Text.PlainText, t0.tip.contentItem.textFormat);
        while (win.tabCount > 2) win.closeTab(win.tabCount - 1);
        win.currentIndex = 1;
        // F-29: the widths of the detail columns are kept and read again
        const fv = win.tab.view, gu = Kirigami.Units.gridUnit, was = fv.colSize;
        fv.colSize = gu * 8;
        fv.saveColumns();
        check("column widths are saved", Files.columnWidths.split(",").length === 4 && Files.columnWidths.split(",")[2] === "8.0", Files.columnWidths);
        fv.colSize = gu;
        fv.loadColumns();
        check("column widths are read again", Math.abs(fv.colSize - gu * 8) < 1, [fv.colSize, gu]);
        Files.columnWidths = "x,1";
        fv.colSize = was;
        fv.loadColumns();
        check("a broken saved value is ignored", fv.colSize === was, fv.colSize);
        Files.columnWidths = "";
    }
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
    // the WindowGlass of the window (it hangs under the window's root)
    function glassItem() {
        const root = win.contentItem.parent || win.contentItem;
        return findItem(root, c => c.mica !== undefined && c.wallpaper !== undefined);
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
    // a dialog or menu (not an item) by its objectName, below an item
    function findObject(o, name) {
        const d = o.data;
        for (let i = 0; d && i < d.length; ++i) {
            const c = d[i];
            if (c && c.objectName === name) return c;
            const r = c && c.data ? findObject(c, name) : null;
            if (r) return r;
        }
        return null;
    }
    function select(wanted) {
        const m = win.tab.folder, rows = [];
        for (let i = 0; i < m.count; ++i) if (wanted.indexOf(m.get(i).name) >= 0) rows.push(i);
        m.setSelected(rows, false);
        win.tab.view.currentIndex = rows[0];
        win.tab.view.forceActiveFocus();
    }
    function field(dialog, name) { return findItem(dialog.contentItem, c => c.objectName === name); }
    function read(url) {
        const r = new XMLHttpRequest();
        r.open("GET", url, false);
        r.send();
        return r.responseText.trim();
    }
    readonly property string stapel: testDir + "/../Stapel"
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
                // type-ahead from before the first row (-2) must not read outside the list
                check("find after -2", m.find("B", -2) === m.indexOfName("Bilder") && m.find("zzz", -2) === -1, m.find("B", -2));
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
                // Space: the quick preview of the folder, at the selected file
                // (the test only remembers what it would show)
                m.select(m.indexOfName("seite.html"));
                t.view.currentIndex = m.indexOfName("seite.html");
                key(Qt.Key_Space, 0, " ");
                {
                    const q = QuickPreview.lastRequest;
                    check("Space: preview of the folder at the file", QuickPreview.open && QuickPreview.owner === t.view && q.mode === "show"
                          && q.urls.length === m.count && q.urls[q.index] === m.get(m.indexOfName("seite.html")).targetUrl.toString(), q);
                }
                // the selection moves (up: it is the last file): the preview follows
                key(Qt.Key_Up);
                break;
            case 13: {
                const q = QuickPreview.lastRequest, row = m.indexOfName("seite.html") - 1;
                check("Space: the preview follows the selection", q.mode === "update" && q.index === row && m.isSelected(row), [q.mode, q.index, row]);
                // the preview's arrow keys select here
                QuickPreview.onFileChanged(m.get(1).targetUrl.toString());
                check("Space: the preview's file selected here", m.selectionCount === 1 && m.isSelected(1) && t.view.currentIndex === 1, m.selectedRows());
                key(Qt.Key_Space, 0, " ");
                check("Space again: closes it", !QuickPreview.open && QuickPreview.lastRequest.mode === "hide");
                // while typing a name, Space is part of it
                key(Qt.Key_N, 0, "n");
                key(Qt.Key_Space, 0, " ");
                check("Space while typing: no preview", !QuickPreview.open);
                key(Qt.Key_Escape);
                // several selected: the preview goes through those
                m.setSelected([0, 2], false);
                t.view.currentIndex = 2;
                key(Qt.Key_Space, 0, " ");
                check("Space: preview of the selection", QuickPreview.open && QuickPreview.lastRequest.urls.length === 2 && QuickPreview.lastRequest.index === 1,
                      QuickPreview.lastRequest);
                key(Qt.Key_Space, 0, " ");
                // in the rename field Space is a space
                m.select(m.indexOfName("seite.html"));
                t.view.currentIndex = m.indexOfName("seite.html");
                t.view.startRename();
                key(Qt.Key_Space, 0, " ");
                check("Space while renaming: no preview", !QuickPreview.open && QuickPreview.lastRequest.mode === "hide");
                t.view.finishRename(t.view.renamingUrl, "", false);
                check("pasted into subfolder", projekte.indexOfName("notiz 2.txt") >= 0, projekte.count);
                check("undo available", Files.canUndo, Files.undoText);
                Files.undo();
                // the context menu is prepared for the selection
                m.select(m.indexOfName("seite.html"));
                t.view.contextMenu.openFor(m.indexOfName("seite.html"), Qt.point(200, 60));
                break;
            }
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
                if (test.many) {
                    manyTabsAfter();
                    Files.ownTitleBar = false;
                    break;
                }
                check("own title bar", (win.flags & Qt.FramelessWindowHint) !== 0 && win.visible && win.reframed === 1, [win.flags, win.reframed]);
                test.shot("titlebar");
                manyTabsBefore();
                test.many = true;
                test.step--;    // once more, when the tabs have glided to their places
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
            case 32: {
                // Mica: KWin told where the window is, it draws the wallpaper
                const g = test.glassItem();
                check("window takes part in glass", g !== null);
                if (!g) break;
                if (!g.mica && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("mica active", g.mica && Glass.blurActive, [g.mica, Glass.blurActive]);
                check("mica shows the desktop wallpaper", g.wallpaper.toString().endsWith("/wallpaper.png"), g.wallpaper.toString());
                check("window is on the screen", g.offset.x >= 0 && g.offset.y >= 0 && g.offset.x + win.width <= 1400, [g.offset.x, g.offset.y, win.width]);
                test.before = win.width;
                test.shot("mica");
                win.showMaximized();
                break;
            }
            case 33: {
                const g = test.glassItem();
                if (!g) break;
                if ((win.width === test.before || g.offset.x !== 0) && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("mica follows a maximized window", g.mica && g.offset.x === 0, [g.offset.x, g.offset.y, win.width]);
                win.showNormal();
                Glass.enabled = false;
                break;
            }
            case 34: {
                const g = test.glassItem();
                if (!g) break;
                check("glass off: solid, no wallpaper", !g.mica && !g.visible, [g.mica, g.visible]);
                Glass.enabled = true;
                break;
            }
            case 35: {
                const g = test.glassItem();
                if (!g) break;
                check("glass on again: mica", g.mica && g.visible, [g.mica, g.visible]);
                break;
            }
            // ---- what the requirements ask for -------------------------------
            case 36:
                win.tab.navigate(testDir);
                break;
            case 37: {
                const bar = test.findItem(win.contentItem, c => c.visible && c.fileRequested !== undefined);
                const before = win.tab.url;
                bar.edit();
                const field = test.findItem(bar, c => c.selectAll !== undefined && c.cursorPosition !== undefined);
                field.text = "/nicht/vorhanden";
                field.accepted();
                const banner = test.findItem(win.contentItem, c => c.objectName === "banner" && c.visible);
                check("wrong path: message, view and text stay", win.tab.url === before && bar.editing && field.text === "/nicht/vorhanden"
                      && banner !== null && banner.text.indexOf("does not exist") >= 0, [win.tab.url, bar.editing, banner ? banner.text : null]);
                test.shot("wrong-path");
                field.text = testDir.toString().replace("file://", "") + "/seite.html";
                field.accepted();
                break;
            }
            case 38: {
                const f = win.tab.folder, rows = f.selectedRows();
                check("typed file path selects the file", rows.length === 1 && f.get(rows[0]).name === "seite.html", rows);
                f.select(f.indexOfName("notiz 1.txt"));
                win.tab.view.currentIndex = f.indexOfName("notiz 1.txt");
                win.tab.view.forceActiveFocus();
                win.tab.view.startRename();
                break;
            }
            case 39:
                win.activeFocusItem.text = "notiz 2.txt";
                test.key(Qt.Key_Return);
                break;
            case 40:
                check("taken name: still editing, text kept", win.tab.view.renamingUrl !== "" && win.activeFocusItem.text === "notiz 2.txt",
                      [win.tab.view.renamingUrl, win.activeFocusItem.text]);
                test.shot("name-taken");
                test.key(Qt.Key_Escape);
                break;
            case 41: {
                const note = testDir + "/notiz 1.txt";
                Files.dragOver([note], testDir + "/Bilder");
                const over = Files.dragHint;
                Files.dragOver([note], testDir);
                check("drag says what it will do", over === "Move to “Bilder”" && Files.dragHint === "", [over, Files.dragHint]);
                Files.dragOver([note], testDir + "/Bilder");
                test.shot("drag-hint");
                Files.dragEnd();
                Files.copy([note]);
                Files.paste(testDir + "/Bilder");
                break;
            }
            case 42: {
                const op = Files.operations[0];
                check("operation noted with its files", op && op.state === "done" && op.doneCount === 1, op);
                Files.copy([testDir + "/notiz 2.txt", testDir + "/gibt-es-nicht.txt"]);
                Files.paste(testDir + "/Bilder");
                break;
            }
            case 43: {
                const op = Files.operations[0];
                if (op.state === "running" && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("failed operation lists what was not done", op.state === "failed" && op.openCount >= 1, op);
                win.tab.showOperations();
                break;
            }
            case 44:
                test.shot("operations");
                test.key(Qt.Key_Escape);
                win.tab.navigate(testDir + "/Projekte/alt");
                break;
            case 45:
                TestTools.rejectDialogs();
                // /tmp is on the system drive: no trash can be made there
                Files.trash([testDir + "/Projekte/alt"]);
                break;
            case 46: {
                const asked = TestTools.dialogText();
                check("no trash: deleting for good is offered and confirmed", asked.indexOf("trash is not available") >= 0
                      && TestTools.press("Delete Permanently"), asked);
                break;
            }
            case 47: {
                const f = win.tab.folder;
                if (f.error === "" && test.waited++ < 8) { test.step--; break; }
                test.waited = 0;
                check("removed folder is reported", f.error.indexOf("no longer available") >= 0, f.error);
                check("deleting noted", Files.operations[0].state === "done", Files.operations[0]);
                test.shot("folder-gone");
                win.tab.back();
                break;
            }
            case 48: {
                check("other folders still open", win.tab.folder.error === "" && win.tab.folder.count > 0, win.tab.folder.error);
                win.tab.navigate(Files.searchUrl(testDir, "notiz"));
                win.tab.folder.stop();
                check("search can be stopped", !win.tab.folder.loading);
                break;
            }
            // name conflicts: notiz 1 is in Bilder already
            case 49:
                TestTools.rejectDialogs();
                Files.copy([testDir + "/notiz 1.txt", testDir + "/notiz 2.txt", testDir + "/seite.html"]);
                Files.paste(testDir + "/Bilder");
                break;
            case 50: {
                const asked = TestTools.dialogText().replace(/&/g, "");
                check("conflict offers replace, skip, rename, for all", ["Overwrite", "Skip", "Rename", "All"].every(w => asked.indexOf(w) >= 0), asked);
                TestTools.press("Skip");
                break;
            }
            case 51: {
                const op = Files.operations[0];
                if (op.state === "running" && test.waited++ < 8) { TestTools.press("Skip"); test.step--; break; }
                test.waited = 0;
                check("skipped files are listed", op.state === "partial" && op.openCount >= 1 && op.doneCount >= 1, op);
                break;
            }
            // ---- renaming many at once ----
            case 52:
                TestTools.rejectDialogs();
                win.tab.navigate(Files.urlFromText(test.stapel, testDir));
                break;
            case 53: {
                select(["foto a.jpg", "foto b.jpg", "foto c.jpg"]);
                key(Qt.Key_F2);
                const d = t.renameWindow;
                check("F2 on several items asks how to rename them", d && d.visible && d !== win && d.urls.length === 3, d && d.urls);
                field(d, "batchName").text = "Urlaub";
                check("preview numbers and keeps the extension", d.preview.map(r => r.newName).join("|") === "Urlaub 1.jpg|Urlaub 2.jpg|Urlaub 3.jpg",
                      d.preview);
                check("a name that is taken is shown and blocks", d.problems === 1 && d.preview[1].error !== "" && !d.ready, d.preview);
                break;
            }
            case 54: {
                const d = t.renameWindow;
                if (testOutput !== "") TestTools.grab(d, testOutput + "/batch-conflict.png");
                d.apply();
                check("nothing happens while there is a conflict", d.visible && names().indexOf("foto a.jpg") >= 0, names());
                field(d, "batchStart").value = 3;
                check("another start number solves it", d.problems === 0 && d.ready, d.preview);
                d.apply();
                check("dialog closes", d.failure === "", d.failure);
                break;
            }
            case 55:
                check("renamed", ["Urlaub 3.jpg", "Urlaub 4.jpg", "Urlaub 5.jpg"].every(n => names().indexOf(n) >= 0)
                      && names().indexOf("foto a.jpg") < 0, names());
                check("renamed items stay selected", m.selectionCount === 3, m.selectionCount);
                Files.undo();
                break;
            case 56: {
                check("one undo takes all of it back", ["foto a.jpg", "foto b.jpg", "foto c.jpg", "Urlaub 2.jpg"].every(n => names().indexOf(n) >= 0)
                      && names().indexOf("Urlaub 3.jpg") < 0, names());
                select(["bericht.tar.gz", "ordner.v1"]);
                win.tab.view.startRename();
                const d = t.renameWindow;
                d.mode = "replace";
                field(d, "batchFind").text = "R";
                field(d, "batchReplace").text = "r-";
                check("replacing ignores case unless asked", d.preview.map(r => r.newName).sort().join("|") === "ber-icht.tar.gz|or-dner-.v1", d.preview);
                field(d, "batchCase").checked = true;
                check("match case", d.changes === 0 && !d.ready, d.preview);
                field(d, "batchFind").text = "r";
                break;
            }
            case 57: {
                const d = t.renameWindow;
                if (testOutput !== "") TestTools.grab(d, testOutput + "/batch-replace.png");
                d.apply();
                break;
            }
            case 58: {
                check("text replaced in files and folders", names().indexOf("ber-icht.tar.gz") >= 0 && names().indexOf("or-dner-.v1") >= 0, names());
                const url = n => Files.urlFromText(test.stapel + "/" + n, testDir);
                const empty = Files.renamePreview([url("x 1.txt"), url("x 2.txt")], [false, false],
                                                  { mode: "replace", find: "x 1", replace: "" }, []);
                check("a name that would be empty is refused", empty[0].error !== "" && empty[1].error === "", empty);
                const same = Files.renamePreview([url("x 1.txt"), url("x 2.txt")], [false, false],
                                                 { mode: "replace", find: "1", replace: "2" }, []);
                check("two equal names are refused", same[0].error !== "" && same[1].error !== "", same);
                Files.descending = true;
                break;
            }
            case 59: {
                // from the bottom up: the two swap their names
                select(["x 1.txt", "x 2.txt"]);
                const failure = Files.renameMany(m.selectedUrls(), [false, false], { mode: "number", name: "x", start: 1, digits: 1 }, m.allNames());
                check("swapping names is accepted", failure === "", failure);
                break;
            }
            case 60:
                check("names swapped", read(m.url + "/x 1.txt") === "zwei" && read(m.url + "/x 2.txt") === "eins" && !names().some(n => n.indexOf("~") >= 0),
                      names());
                Files.undo();
                break;
            case 61:
                check("one undo takes a swap back", read(m.url + "/x 1.txt") === "eins" && read(m.url + "/x 2.txt") === "zwei"
                      && !names().some(n => n.indexOf("~") >= 0), [read(m.url + "/x 1.txt"), read(m.url + "/x 2.txt"), names()]);
                Files.descending = false;
                break;
            case 62: {
                select(["x 1.txt", "x 2.txt"]);
                const failure = Files.renameMany(m.selectedUrls(), [false, false], { mode: "number", name: "x", start: 2, digits: 1 }, m.allNames());
                check("moving numbers on is accepted", failure === "", failure);
                break;
            }
            case 63:
                check("numbers moved on", names().indexOf("x 1.txt") < 0 && read(m.url + "/x 2.txt") === "eins" && read(m.url + "/x 3.txt") === "zwei", names());
                Files.undo();
                break;
            case 64:
                check("one undo takes that back too", read(m.url + "/x 1.txt") === "eins" && read(m.url + "/x 2.txt") === "zwei"
                      && names().indexOf("x 3.txt") < 0 && !names().some(n => n.indexOf("~") >= 0), names());
                win.tab.navigate(testDir);
                break;
            // ---- split view ----
            case 65:
                win.tabPage.toggleSplit();
                check("the tab splits in two", win.tabPage.split && win.tabPage.rightPane !== null);
                check("the new side shows the same folder and is in use", win.tab === win.tabPage.rightPane && win.tab.url === win.tabPage.leftPane.url,
                      win.tab.url);
                break;
            case 66:
                // the list of operations is still open from further up
                findObject(win.tabPage.leftPane, "operations").close();
                win.tab.navigate(testDir + "/Projekte");
                check("sides navigate on their own", win.tabPage.leftPane.url !== win.tabPage.rightPane.url);
                check("tab named after the side in use", win.tabPage.title === "Projekte", win.tabPage.title);
                break;
            case 67:
                test.shot("split");
                win.tabPage.switchSide();
                check("changing sides", win.tab === win.tabPage.leftPane);
                win.tabPage.rightPane.editAddress();
                check("typing into a side picks it", win.tab === win.tabPage.rightPane);
                key(Qt.Key_Escape);
                win.tabPage.switchSide();
                select(["seite.html"]);
                {
                    const menu = findObject(win.tab.view, "fileMenu");
                    menu.openFor(win.tab.view.currentIndex, Qt.point(40, 40));
                    check("menu offers the other side", menu.itemEntries().some(e => e.id === "copyOther" && e.enabled)
                          && menu.itemEntries().some(e => e.id === "moveOther" && e.enabled));
                    menu.run("copyOther");
                }
                break;
            case 68:
                check("copied to the other side", win.tabPage.rightPane.folder.indexOfName("seite.html") >= 0
                      && win.tabPage.leftPane.folder.indexOfName("seite.html") >= 0);
                // a real click: on the first file of the left list, then right
                {
                    const left = win.tabPage.leftPane, right = win.tabPage.rightPane;
                    left.folder.clearSelection();
                    const a = left.view.mapToItem(null, 60, left.view.menuPointFor(0).y - 10);
                    TestTools.click(win, a.x, a.y);
                    check("a click picks the side and reaches the file", win.tab === left && left.folder.selectionCount === 1,
                          [win.tab === left, left.folder.selectionCount]);
                    const b = right.view.mapToItem(null, right.view.width / 2, right.view.height - 40);
                    TestTools.click(win, b.x, b.y);
                    check("a click on the free space of the other side picks that", win.tab === right);
                    left.folder.clearSelection();
                    left.folder.select(left.folder.indexOfName("seite.html"));
                }
                break;
            case 69:
                Files.showDetailsPane = true;
                break;
            case 70:
                test.shot("split-details");
                Files.showDetailsPane = false;
                win.tabPage.toggleSplit();
                check("closing the split keeps the side in use", !win.tabPage.split && win.tab.url.indexOf("Projekte") >= 0, win.tab.url);
                break;
            // ---- the session ----
            case 71:
                win.tabPage.toggleSplit();
                win.tab.navigate(testDir + "/Bilder");
                win.tabPage.ratio = 0.4;
                break;
            case 72: {
                win.saveSession();
                const s = Files.session();
                const page = s.tabs[win.currentIndex];
                check("session notes the tabs and the split", s.tabs.length === win.tabCount && s.current === win.currentIndex && page.split
                      && page.splitUrl.indexOf("Bilder") >= 0 && page.url.indexOf("Projekte") >= 0 && page.side === 1, s);
                s.tabs.push({ url: testDir + "/gibt-es-nicht", split: false });
                Files.saveSession(s);
                const again = Qt.createComponent("qrc:/qml/Main.qml").createObject(null);
                test.reopened = again;
                break;
            }
            case 73: {
                const again = test.reopened, page = again.tabAt(win.currentIndex);
                check("a new window comes back with the same tabs", again.tabCount === win.tabCount + 1 && again.currentIndex === win.currentIndex,
                      [again.tabCount, again.currentIndex]);
                check("and the split view as it was", page.split && page.rightPane.url.indexOf("Bilder") >= 0 && page.ratio === 0.4
                      && again.tab === page.rightPane, page.split && page.rightPane.url);
                check("a folder that is gone opens as the start page", again.tabAt(again.tabCount - 1).url === "rebreeze:home",
                      again.tabAt(again.tabCount - 1).url);
                again.destroy();
                Files.restoreTabs = false;
                const fresh = Qt.createComponent("qrc:/qml/Main.qml").createObject(null);
                check("switched off, a window starts fresh", fresh.tabCount === 1 && fresh.tab.isHome, fresh.tabCount);
                fresh.destroy();
                Files.restoreTabs = true;
                break;
            }
            default:
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed ? 1 : 0);
            }
        }
    }
}
