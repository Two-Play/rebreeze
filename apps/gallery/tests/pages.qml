/*
    Opens the gallery, goes through every page and checks that each
    building block of the catalogue has its sample, the search jumps to
    one, the drop-down boxes show their icons (iconRole), the menus hold
    their entries, the dialogs open, and another colour scheme turns the
    window dark or light. With REBREEZE_GALLERY_SHOTS=folder it saves a
    picture of every page. Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Gallery
import ReBreeze.Ui

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int pageIndex: 0
    property var found: ({})
    property string schemeBefore: ""
    property bool darkBefore: false

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, Gallery.grab(win, testOutput + "/" + name + ".png"));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = find(item.children[i], name);
            if (f) return f;
        }
        return null;
    }
    function samples(item, out) {
        if (!item) return out;
        if (item.objectName.startsWith("sample-")) out.push(item.objectName.slice(7));
        for (let i = 0; i < item.children.length; ++i) samples(item.children[i], out);
        return out;
    }
    function scrollBy(f) {
        f.contentY = Math.min(f.contentHeight - f.height, f.contentY + f.height * 0.9);
    }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    Timer {
        interval: 900
        repeat: true
        running: test.win !== null
        onTriggered: {
            const w = test.win;
            // ---- every page, from top to bottom ----
            if (test.step === 0) {
                const p = w.pages[test.pageIndex];
                if (w.page !== p.id) { w.page = p.id; return; }
                const item = w.pageItem;
                check("page " + p.id + " loaded", item !== null && item.contentItem !== undefined);
                for (const s of test.samples(item, [])) test.found[s] = p.id;
                test.shot(test.pageIndex + "-" + p.id);
                const f = item.contentItem;
                // a second picture further down on long pages
                if (f.contentHeight > f.height * 1.5) {
                    test.scrollBy(f);
                    test.shot(test.pageIndex + "-" + p.id + "-2");
                    if (f.contentHeight > f.height * 3) { test.scrollBy(f); test.scrollBy(f); test.shot(test.pageIndex + "-" + p.id + "-3"); }
                }
                if (++test.pageIndex >= w.pages.length) test.step = 1;
                return;
            }
            switch (test.step++) {
            case 1: {
                const missing = w.catalog.filter(c => test.found[c.name] !== c.page).map(c => c.name);
                check("every building block has its sample on its page", missing.length === 0, missing);
                // the search
                const search = test.find(w.contentItem, "search");
                search.text = "expander";
                break;
            }
            case 2: {
                const hit = test.find(w.contentItem, "hit-ExpanderCard");
                check("search finds ExpanderCard", hit !== null && hit.visible);
                test.shot("search");
                hit.clicked();
                break;
            }
            case 3: {
                check("search opens its page", w.page === "cards", w.page);
                const s = test.find(w.pageItem, "sample-ExpanderCard");
                const y = s ? s.mapToItem(w.pageItem, 0, 0).y : -1;
                check("search scrolls to the sample", s !== null && y >= 0 && y < w.pageItem.height, y);
                const exp = test.find(w.pageItem, "nightCard");
                exp.expanded = true;
                test.find(w.contentItem, "search").text = "";
                break;
            }
            case 4: {
                test.shot("expander-open");
                // ComboCard with icons
                const card = test.find(w.pageItem, "themeCard");
                let combo = null;
                for (let i = 0; card && i < 50 && !combo; ++i) combo = test.findCombo(card);
                check("ComboCard passes its icons on", combo !== null && combo.iconRole === "icon" && combo.iconAt(0) === "weather-clear",
                      combo ? [combo.iconRole, combo.iconAt(0)] : null);
                check("the box shows the chosen icon", combo !== null && combo.currentIcon === "clock", combo ? combo.currentIcon : null);
                // a real QMenu: without real input Wayland closes it again
                // at once, so its picture is taken right away
                if (combo) {
                    combo.openNativeList();
                    if (testOutput !== "") console.warn("SHOT", "combo-icons", combo.nativeMenu.saveImage(testOutput + "/combo-icons.png"));
                }
                test.combo = combo;
                break;
            }
            case 5: {
                const m = test.combo ? test.combo.nativeMenu : null;
                check("the list has every entry", m !== null && m.lastIds.join() === "0,1,2", m ? m.lastIds : null);
                if (m) m.close();
                w.page = "controls";
                break;
            }
            case 6: {
                const icon = test.find(w.pageItem, "iconCombo"), plain = test.find(w.pageItem, "plainCombo");
                check("iconRole on a plain ComboBox", icon && icon.iconAt(1) === "accessories-text-editor" && icon.currentIcon === "firefox",
                      icon ? [icon.iconAt(1), icon.currentIcon] : null);
                check("a box without icons keeps none", plain && plain.iconAt(0) === "" && plain.currentIcon === "");
                icon.openNativeList();
                if (testOutput !== "") console.warn("SHOT", "combo-browsers", icon.nativeMenu.saveImage(testOutput + "/combo-browsers.png"));
                test.combo = icon;
                break;
            }
            case 7: {
                const m = test.combo.nativeMenu;
                check("icon list opened", m.lastIds.length === 5, m.lastIds);
                m.close();
                w.pageItem.showContextMenu(false);
                if (testOutput !== "") {
                    console.warn("SHOT", "context-menu", w.pageItem.menu.saveImage(testOutput + "/context-menu.png"));
                    console.warn("SHOT", "context-submenu", w.pageItem.menu.saveImage(testOutput + "/context-submenu.png", 0));
                }
                break;
            }
            case 8: {
                const m = w.pageItem.menu;
                check("context menu holds its entries", ["cut", "open", "with-firefox", "hidden", "sort-name", "properties"].every(id => m.lastIds.indexOf(id) >= 0), m.lastIds);
                m.close();
                w.page = "messages";
                break;
            }
            case 9: {
                test.find(w.pageItem, "warningNotice").action();
                check("a notice's button acts", w.pageItem.fixed === true);
                test.find(w.pageItem, "openForm").clicked();
                break;
            }
            case 10: {
                const d = test.findDialog(w.pageItem, "formDialog");
                check("form dialog opens", d !== null && d.opened);
                check("form waits for a name", d !== null && d.acceptEnabled === false);
                test.shot("form-dialog");
                d.close();
                test.find(w.pageItem, "openConfirm").clicked();
                break;
            }
            case 11: {
                const d = test.findDialog(w.pageItem, "confirmDialog");
                check("confirm dialog opens", d !== null && d.opened);
                test.shot("confirm-dialog");
                d.reject();
                break;
            }
            case 12: {
                check("cancel is told", w.pageItem.result === "Kept", w.pageItem.result);
                // another colour scheme: dark ↔ light
                test.darkBefore = Style.dark;
                const want = Gallery.schemes.find(s => /Light/i.test(s.id) === test.darkBefore && /ReBreeze/i.test(s.id))
                          || Gallery.schemes.find(s => /Light/i.test(s.id + s.name) === test.darkBefore);
                check("colour schemes listed", Gallery.schemes.length > 0, Gallery.schemes.length);
                if (want) Gallery.scheme = want.id;
                test.scheme = want ? want.id : "";
                w.page = "home";
                break;
            }
            case 13: {
                if (test.scheme !== "") {
                    check("the scheme turns the window " + (test.darkBefore ? "light" : "dark"), Style.dark !== test.darkBefore, [test.scheme, String(Style.window)]);
                    test.shot("home-other-scheme");
                    w.page = "cards";
                }
                break;
            }
            case 14: {
                if (test.scheme !== "") test.shot("cards-other-scheme");
                w.page = "controls";
                break;
            }
            case 15: {
                if (test.scheme !== "") test.shot("controls-other-scheme");
                Gallery.scheme = "";
                break;
            }
            case 16:
                check("back to the system's colours", Style.dark === test.darkBefore);
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
    property var combo: null
    property string scheme: ""

    // the ComboBox inside a card (no objectName of its own)
    function findCombo(item) {
        if (!item) return null;
        if (item.openNativeList !== undefined) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = findCombo(item.children[i]);
            if (f) return f;
        }
        return null;
    }
    // dialogs are no children of the page's items: look in its column's data
    function findDialog(page, name) {
        const queue = [page.contentItem];
        while (queue.length) {
            const it = queue.shift();
            if (!it) continue;
            if (it.data) for (let i = 0; i < it.data.length; ++i) {
                const d = it.data[i];
                if (d && d.objectName === name) return d;
                if (d && d.children !== undefined) queue.push(d);
            }
        }
        return null;
    }
}
