/*
    Uses the notes like a person, in a nested KWin (tests/run.sh):

    phase 1  a note from the overview, typed text, bold, italic,
             underlined, struck out, a check list with a box clicked,
             undo and redo, a link (clicked), a pasted picture, the
             colour, the place (moved by KWin) and the size; more notes,
             on top, rolled up; search and colour filter; hide all and
             show all; a note brought to the front from the overview;
             deleted, in "Recently deleted", restored; changed by another
             program; KNotes' (fake) notes imported; the settings
    phase 2  the program started again: every note, its text, formats,
             colour, place and size are back

    With REBREEZE_NOTES_SHOTS=folder it saves pictures of the steps.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Notes

Item {
    id: test
    property var app: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    readonly property int phase: parseInt(TestTools.env("REBREEZE_TEST_PHASE") || "1")
    readonly property string shotPrefix: "p" + phase + "-"
    property var ids: ({})
    property int linkClicks: 0
    property string lastLink: ""

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function tr(en, de) { return german ? de : en; }
    function shot(name, window) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(window || app.hub, testOutput + "/" + shotPrefix + name + ".png"));
    }
    // the desktop as KWin has it: the wallpaper and the note windows
    function desktopShot(name) {
        if (testOutput === "") return;
        const list = [];
        const hubState = { window: app.hub, x: 760, y: 40 };
        if (app.hub.visible) list.push(hubState);
        for (const w of app.allWindows()) {
            const s = Desktop.windowState(w.noteId);
            list.push({ window: w, x: s.x !== undefined ? s.x : 0, y: s.y !== undefined ? s.y : 0 });
        }
        console.warn("SHOT", name, TestTools.composite(testOutput + "/" + shotPrefix + name + ".png", list, 1280, 800));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const f = find(kids[i], name);
            if (f) return f;
        }
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) {
            const f = find(item.contentItem, name);
            if (f) return f;
        }
        return null;
    }
    function win(key) { return app.windowFor(ids[key]); }
    function press(w, key, mods, text) { TestTools.press(w, key, mods || 0, text || ""); }
    function ctrl(w, key) { TestTools.press(w, key, Qt.ControlModifier, ""); }
    function ctrlShift(w, key) { TestTools.press(w, key, Qt.ControlModifier | Qt.ShiftModifier, ""); }
    function clickItem(w, item, x, y) {
        const p = item.mapToItem(null, x, y);
        TestTools.click(w, p.x, p.y);
    }
    function file(id) { return TestTools.readFile(Notes.path(id)); }
    function idByTitle(t) {
        for (let r = 0; r < Notes.rowCount(); ++r) {
            const id = Notes.data(Notes.index(r, 0), 257);
            if (Notes.title(id) === t) return id;
        }
        return "";
    }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        app = c.createObject(null);
        check("program created", app !== null, c.errorString());
    }

    readonly property var phase1: [
        function () {
            check("overview shown", app.hub.visible);
            check("no notes yet", Notes.count === 0 && app.windows.count === 0, Notes.count);
            check("empty state", find(app.hub.contentItem, "emptyState").visible);
            check("KWin tracks the windows", Desktop.tracked && Desktop.wayland);
            check("private data folder", Notes.folder.indexOf("/tmp/rbnotes.") === 0, Notes.folder);
            if (german) check("German overview", app.hub.title === "Notizen" && find(app.hub.contentItem, "newNote").text === "Neue Notiz",
                              [app.hub.title, find(app.hub.contentItem, "newNote").text]);
            test.shot("hub-empty");
            find(app.hub.contentItem, "newNote").clicked();
        },
        function () {
            check("a note window", app.windows.count === 1 && Notes.count === 1, app.windows.count);
            ids.a = app.desktopNotes.idAt(0);
            const w = win("a");
            check("visible", w && w.visible);
            check("file written at once", TestTools.exists(Notes.folder + "/" + ids.a + ".md"));
            check("the text has the keyboard", w.textEdit.activeFocus);
            check("new notes are yellow", w.noteColor === "yellow");
        },
        function () {
            const w = win("a"), s = Desktop.windowState(ids.a);
            check("KWin: placed, out of the task bar", s.reports > 0 && s.skipTaskbar === true, s);
            check("real title", w.title.indexOf("rbnote:") < 0, w.title);
            check("placeholder", find(w.contentItem, "placeholder").visible);
            TestTools.type(w, "Shopping\n");
            ctrlShift(w, Qt.Key_T);
            TestTools.type(w, "milk\nbread\neggs");
        },
        function () {
            const w = win("a"), e = w.editor;
            check("check list by shortcut", e.list === "check", e.list);
            check("lines", e.blockCount() === 4 && e.blockText(0) === "Shopping" && e.blockText(3) === "eggs", [e.blockCount(), e.blockText(0), e.blockText(3)]);
            check("title from the first line", w.title === "Shopping" && Notes.title(ids.a) === "Shopping", [w.title, Notes.title(ids.a)]);
            // the box of "bread", clicked
            const p = e.markerPoint(2);
            clickItem(w, w.textEdit, p.x, p.y);
        },
        function () {
            const w = win("a"), e = w.editor, t = w.textEdit;
            check("box clicked: ticked", e.isChecked(2) && !e.isChecked(1), [e.isChecked(1), e.isChecked(2)]);
            t.select(0, 8);
            ctrl(w, Qt.Key_B);
            t.select(9, 13);
            ctrl(w, Qt.Key_I);
            t.select(20, 24);
            ctrl(w, Qt.Key_U);
            t.select(14, 19);
            find(w.contentItem, "strikeButton").clicked();
        },
        function () {
            const e = win("a").editor;
            const md = e.markdown();
            check("formats", md === "**Shopping**\n\n- [ ] *milk*\n- [x] ~~bread~~\n- [ ] <u>eggs</u>\n", md);
            check("strike button on", find(win("a").contentItem, "strikeButton").checked);
            ctrl(win("a"), Qt.Key_Z);
        },
        function () {
            const e = win("a").editor;
            check("undo", e.markdown().indexOf("~~bread~~") < 0 && e.markdown().indexOf("[x] bread") > 0, e.markdown());
            ctrlShift(win("a"), Qt.Key_Z);
        },
        function () {
            const w = win("a"), e = w.editor, t = w.textEdit;
            check("redo", e.markdown().indexOf("~~bread~~") > 0, e.markdown());
            // after the list: Return twice leaves it
            t.cursorPosition = t.length;
            TestTools.type(w, "\n\n");
            check("out of the list", e.list === "", e.list);
            TestTools.type(w, "See ");
            e.setLink("example.org");
        },
        function () {
            const w = win("a"), e = w.editor;
            check("link", e.markdown().indexOf("See [example.org](https://example.org)") > 0 || e.markdown().indexOf("See</u> [example.org](https://example.org)") > 0, e.markdown());
            const p = e.linkPoint("https://example.org");
            e.linkActivated.connect(url => { test.linkClicks++; test.lastLink = url; });
            clickItem(w, w.textEdit, p.x, p.y);
        },
        function () {
            check("link clicked", test.linkClicks === 1 && test.lastLink === "https://example.org", [test.linkClicks, test.lastLink]);
            const pic = TestTools.env("HOME") + "/picture.png";
            TestTools.makePicture(pic, 600, 300, "#4b9bec");
            TestTools.setClipboardImage(pic);
            const w = win("a");
            w.textEdit.cursorPosition = w.textEdit.length;
            TestTools.type(w, "\n");
            ctrl(w, Qt.Key_V);
        },
        function () {
            const w = win("a"), e = w.editor;
            check("picture pasted", e.imageCount() === 1, e.imageCount());
            const imgs = TestTools.files(Notes.folder + "/images");
            check("picture in the images folder", imgs.length === 1 && imgs[0].indexOf(ids.a) === 0, imgs);
            w.menu.triggered("color:blue");
            test.shot("note-a", w);
        },
        function () {
            const w = win("a");
            check("colour from the menu", w.noteColor === "blue" && Notes.get(ids.a).noteColor === "blue");
            // place and size as the user would change them (through KWin)
            Desktop.setGeometry(ids.a, 200, 150, 320, 330);
        },
        function () {},
        function () {
            const n = Notes.get(ids.a), s = Desktop.windowState(ids.a);
            check("KWin moved it", s.x === 200 && s.y === 150, s);
            check("place remembered", n.noteX === 200 && n.noteY === 150, [n.noteX, n.noteY]);
            check("size remembered", n.noteWidth === 320 && n.noteHeight === 330, [n.noteWidth, n.noteHeight]);
            win("a").toggleCollapsed();
        },
        function () {},
        function () {
            const w = win("a"), s = Desktop.windowState(ids.a), n = Notes.get(ids.a);
            check("rolled up in place", w.height === w.barHeight && s.x === 200 && s.y === 150, s);
            check("rolled up keeps the size", n.noteHeight === 330 && n.collapsed, n.noteHeight);
            w.toggleCollapsed();
        },
        function () {},
        function () {
            const w = win("a"), s = Desktop.windowState(ids.a);
            check("unrolled in place", w.height === 330 && s.x === 200 && s.y === 150, [w.height, s]);
            Notes.flush();
            const f = file(ids.a);
            check("file: front matter", f.indexOf("---\ncolor: blue\nx: 200\ny: 150\nwidth: 320\nheight: 330\nopen: true\n") === 0, f);
            check("file: Markdown", f.indexOf("---\n**Shopping**\n\n- [ ] *milk*\n- [x] ~~bread~~\n- [ ] <u>eggs</u>\n\n") > 0 && f.indexOf("[example.org](https://example.org)") > 0, f);
            check("file: picture", /!\[picture\]\(images\/note-[^)]+\.png\)/.test(f), f);
            // two more notes, the second beside the first
            find(win("a").contentItem, "newButton").clicked();
        },
        function () {
            ids.b = app.desktopNotes.ids().filter(i => i !== ids.a)[0];
            const n = Notes.get(ids.b);
            check("new note beside the first", n.noteX === 236 && n.noteY === 186, [n.noteX, n.noteY]);
            TestTools.type(win("b"), "Garden\nwater the tomatoes");
            Notes.setColor(ids.b, "green");
            Notes.setAbove(ids.b, true);
            ids.c = Notes.create("pink", "Recipe\n\ntomato soup\n", 700, 420);
            Notes.setCollapsed(ids.c, true);
        },
        function () {},
        function () {
            check("three windows", app.windows.count === 3);
            const sb = Desktop.windowState(ids.b);
            check("KWin: kept on top", sb.above === true, sb);
            check("on top button", find(win("b").contentItem, "aboveButton").checked);
            const sc = Desktop.windowState(ids.c);
            check("placed where asked", sc.x === 700 && sc.y === 420, sc);
            check("rolled up to the bar", win("c").height === win("c").barHeight && !find(win("c").contentItem, "flick").visible,
                  [win("c").height, win("c").barHeight]);
            check("title in the bar when rolled up", find(win("c").contentItem, "barTitle").text === "Recipe");
            test.desktopShot("desktop");
            test.shot("note-b", win("b"));
            app.hub.bringUp();
        },
        function () {
            const hub = app.hub;
            check("overview: three cards", hub.filter.count === 3, hub.filter.count);
            check("pinned first after pinning", (Notes.setPinned(ids.c, true), hub.filter.idAt(0) === ids.c));
            hub.searchField.text = "tomato";
        },
        function () {
            const hub = app.hub;
            check("search", hub.filter.count === 2 && hub.filter.ids().indexOf(ids.a) < 0, hub.filter.ids());
            find(hub.contentItem, "filter-green").clicked();
        },
        function () {
            const hub = app.hub;
            check("colour filter", hub.filter.ids().length === 1 && hub.filter.idAt(0) === ids.b, hub.filter.ids());
            test.shot("hub-search");
            find(hub.contentItem, "filter-green").clicked();
            hub.searchField.text = "";
        },
        function () {
            check("filters off", app.hub.filter.count === 3);
            test.shot("hub");
            find(app.hub.contentItem, "hideAll").clicked();
        },
        function () {
            check("hide all", app.windows.count === 0 && Notes.openCount === 0 && app.hub.visible, app.windows.count);
            find(app.hub.contentItem, "showAll").clicked();
        },
        function () {
            check("show all", app.windows.count === 3 && Notes.openCount === 3, app.windows.count);
            Notes.setOpen(ids.b, false);
        },
        function () {
            check("one closed", app.windows.count === 2 && !app.windowFor(ids.b));
            const card = find(app.hub.grid.contentItem, "card-" + ids.b);
            check("its card", card !== null);
            card.activate();
        },
        function () {},
        function () {
            const w = win("b");
            check("back on the desktop from the overview", w && w.visible);
            const s = Desktop.windowState(ids.b);
            check("in front (active)", s.active === true, s);
            check("same place again", s.x === 236 && s.y === 186, s);
            app.hub.deleteNote(ids.c);
        },
        function () {
            check("deleted: off the desktop", !app.windowFor(ids.c) && app.hub.filter.count === 2);
            check("undo offered", app.hub.undoBar.visible);
            check("in the trash folder", TestTools.exists(Notes.folder + "/.trash/" + ids.c + ".md") && !TestTools.exists(Notes.folder + "/" + ids.c + ".md"));
            app.hub.openView("trash");
        },
        function () {
            const hub = app.hub;
            check("recently deleted", hub.filter.count === 1 && hub.filter.idAt(0) === ids.c);
            check("30 days", Notes.daysLeft(ids.c) === 30);
            test.shot("hub-trash");
            find(find(hub.grid.contentItem, "card-" + ids.c), "restoreButton").clicked();
        },
        function () {
            check("restored", app.hub.filter.count === 0 && Notes.get(ids.c).deleted === 0 && TestTools.exists(Notes.folder + "/" + ids.c + ".md"));
            check("back on the desktop", app.windowFor(ids.c) !== null);
            app.hub.openView("notes");
            // another program changes note b
            Notes.flush();
            const f = file(ids.b);
            TestTools.writeFile(Notes.path(ids.b), f.replace("water the tomatoes", "water the **roses**").replace("color: green", "color: teal"));
        },
        function () {},
        function () {
            const w = win("b");
            check("outside change in the window", w.editor.blockText(1) === "water the roses", w.editor.blockText(1));
            check("outside colour change", w.noteColor === "teal");
            check("outside change in the overview", Notes.get(ids.b).preview === "water the roses", Notes.get(ids.b).preview);
            check("earlier notes found", Notes.knotesAvailable);
            const n = Notes.importKNotes();
            check("earlier notes imported", n === 1 && idByTitle("Old note") !== "", n);
            check("imported into the overview, not the desktop", !Notes.get(idByTitle("Old note")).open);
            app.hub.settingsDialog.open();
        },
        function () {
            test.shot("settings");
            check("autostart not set up here", !Desktop.autostart);
            find(app.hub.settingsDialog.contentItem, "globalShortcut").toggle();
            find(app.hub.settingsDialog.contentItem, "globalShortcut").toggled();
            find(app.hub.settingsDialog.contentItem, "default-green").clicked();
        },
        function () {
            const f = TestTools.env("XDG_DATA_HOME") + "/kglobalaccel/org.kde.rebreeze.notes.desktop";
            check("global shortcut file", Desktop.globalShortcut && TestTools.readFile(f).indexOf("X-KDE-Shortcuts=Meta+Alt+N") > 0);
            check("default colour", Settings.defaultColor === "green" && TestTools.setting("rebreeze-notesrc", "General", "DefaultColor") === "green");
            Desktop.globalShortcut = false;
            check("global shortcut off", !TestTools.exists(f));
            app.hub.settingsDialog.close();
            Notes.flush();
        },
    ]

    readonly property var phase2: [
        function () {
            ids.a = idByTitle("Shopping");
            ids.b = idByTitle("Garden");
            ids.c = idByTitle("Recipe");
            check("all notes back", Notes.count === 4 && ids.a !== "" && ids.b !== "" && ids.c !== "", Notes.count);
            check("the open ones on the desktop", app.windows.count === 3 && !app.windowFor(idByTitle("Old note")), app.windows.count);
        },
        function () {},
        function () {
            const a = win("a"), sa = Desktop.windowState(ids.a);
            check("place back (KWin)", sa.x === 200 && sa.y === 150, sa);
            check("size back", a.width === 320 && a.height === 330, [a.width, a.height]);
            check("colour back", a.noteColor === "blue");
            const md = a.editor.markdown();
            check("text and formats back", md.indexOf("**Shopping**\n\n- [ ] *milk*\n- [x] ~~bread~~\n- [ ] <u>eggs</u>") === 0, md);
            check("box still ticked", a.editor.isChecked(2) && !a.editor.isChecked(1));
            check("picture back", a.editor.imageCount() === 1);
            a.textEdit.cursorPosition = 3;
            check("bold at the cursor", a.editor.bold && find(a.contentItem, "boldButton").checked);
            const sb = Desktop.windowState(ids.b);
            check("on top back", sb.above === true && win("b").noteColor === "teal", sb);
            check("rolled up back", win("c").collapsed && win("c").height === win("c").barHeight);
            check("pinned back", Notes.get(ids.c).pinned);
            check("default colour back", Settings.defaultColor === "green");
            test.desktopShot("desktop");
            test.shot("hub");
            // the earlier note: deleted and removed for good
            const old = idByTitle("Old note");
            Notes.remove(old);
            Notes.purge(old);
            check("removed for good", !Notes.exists(old) && !TestTools.exists(Notes.folder + "/.trash/" + old + ".md"));
            // the overview closed: the notes stay, the program too
            app.hub.close();
        },
        function () {
            check("notes stay without the overview", !app.hub.visible && app.windows.count === 3);
        },
    ]

    Timer {
        interval: 600
        repeat: true
        running: true
        onTriggered: {
            const steps = test.phase === 1 ? test.phase1 : test.phase2;
            if (test.step < steps.length) {
                try {
                    steps[test.step]();
                } catch (e) {
                    test.check("phase " + test.phase + " step " + test.step + " ran", false, String(e) + " " + e.stack);
                }
                test.step++;
                return;
            }
            running = false;
            Notes.flush();
            console.warn("RESULT", "phase", test.phase, test.passed, "passed,", test.failed, "failed");
            Qt.exit(test.failed > 0 ? 1 : 0);
        }
    }
}
