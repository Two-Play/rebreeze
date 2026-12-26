/*
    Opens the gallery, goes through every page and checks that each
    building block of the catalogue has its sample, the search jumps to
    one, the drop-down boxes show their icons (iconRole), the menus hold
    their entries, the dialogs open, and another colour scheme turns the
    window dark or light. With REBREEZE_GALLERY_SHOTS=folder it saves a
    picture of every page. Also tries the shared TabStrip, BarButton and
    TitleBar samples. Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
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
                w.open("navigation", "TabStrip");
                break;
            case 17: {
                // the shared tab strip: tabs from the model, the dot of unsaved changes, + and moving
                const ts = test.find(w.pageItem, "tabStripSample");
                check("tab strip sample", ts !== null && ts.count === 3 && test.find(ts, "tab-2") !== null, ts ? ts.count : null);
                const dot = ts ? test.find(test.find(ts, "tab-1"), "modifiedDot") : null;
                check("a changed document shows the dot", dot !== null && dot.visible);
                test.shot("tabstrip");
                if (ts) ts.newRequested();
                break;
            }
            case 18: {
                const ts = test.find(w.pageItem, "tabStripSample");
                check("+ opens a tab", ts.count === 4 && ts.currentIndex === 3, [ts.count, ts.currentIndex]);
                ts.moveRequested(3, 0);
                check("a tab moves", ts.currentIndex === 0 && ts.tabAt(0).title.indexOf("4") >= 0, ts.tabAt(0) ? ts.tabAt(0).title : null);
                test.shot("tabstrip-new");
                // many tabs: only the icon is left, the tool tip has the title; programs choose
                // titles, so it is plain text, never rich text
                for (let i = 0; i < 30; ++i) ts.model.append({ title: i === 5 ? "<b>Bold</b> & <i>x</i>" : "Tab " + i, iconName: "text-plain", modified: false });
                break;
            }
            case 19: {
                // (the tabs have glided to their widths by now)
                const ts = test.find(w.pageItem, "tabStripSample");
                const t5 = ts.tabAt(9);
                check("many tabs: the row scrolls", ts.tabsOverflow > 0, ts.tabsOverflow);
                check("tab tool tip: the title as plain text", t5 !== null && t5.tip.text === "<b>Bold</b> & <i>x</i>"
                      && t5.tip.contentItem.textFormat === Text.PlainText, t5 ? [t5.tip.text, t5.tip.contentItem.textFormat] : null);
                check("tab tool tip is shown when the title does not fit", t5 !== null && t5.titleCut, t5 ? t5.width : null);
                w.open("controls", "BarButton");
                break;
            }
            case 20: {
                const b = test.find(w.pageItem, "barButtonSample");
                check("bar button: the key in the tool tip", b !== null && b.QQC2.ToolTip.text.indexOf("Alt+Left") >= 0, b ? b.QQC2.ToolTip.text : null);
                test.shot("barbutton");
                w.open("surfaces", "TitleBar");
                break;
            }
            case 21: {
                const t = test.find(w.pageItem, "titleBarSample");
                check("title bar: app icon and the window's title", t !== null && t.title === t.window.title && test.find(t, "titleBarIcon").visible);
                check("title bar: window buttons", t !== null && t.windowButtons.visible && t.windowButtons.children.length >= 3);
                test.shot("titlebar");
                // C-20: a narrow card puts its control under the text, a wide one beside it
                const holder = Qt.createQmlObject('import QtQuick; import ReBreeze.Ui; Item { property alias narrow: n; property alias wide: wd; width: 800; height: 400; '
                    + 'SettingCard { id: n; width: 280; title: "A long title for a narrow card"; subtitle: "And a longer text that has to wrap"; iconName: "configure"; chevron: false; Rectangle { width: 120; height: 24 } } '
                    + 'SettingCard { id: wd; y: 200; width: 700; title: "Title"; subtitle: "Text"; iconName: "configure"; chevron: false; Rectangle { width: 120; height: 24 } } }', w.pageItem);
                check("narrow card: the control goes under the text", holder.narrow.stacked && holder.narrow.trailing[0].mapToItem(holder.narrow, 0, 0).y > holder.narrow.height / 2 - 4,
                      [holder.narrow.stacked, holder.narrow.trailing[0].mapToItem(holder.narrow, 0, 0).y, holder.narrow.height]);
                check("wide card: the control stays beside the text", !holder.wide.stacked);
                holder.destroy();
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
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
