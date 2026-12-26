/*
    Opens the editor window and uses it: files in several languages and
    encodings, saving (the bytes on disk), converting encodings and line
    endings, find and replace, mark all, find in files, the line commands,
    a change by another program, a large and a binary file, the session of
    last time, the side panel, the settings and the own title bar. With
    REBREEZE_EDITOR_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh (a throw-away session with made-up files).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Editor

Item {
    id: test
    property var win: null
    property var win2: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int waited: 0
    property var sidePlaces: []
    property string home: TestTools.env("REBREEZE_TEST_HOME")
    property string proj: home + "/Projekt"
    property string enc: home + "/Kodierung"

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(win, testOutput + "/" + name + ".png"));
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
    function page() { return win.currentEditor; }
    function view() { return win.currentView; }
    function doc() { return win.currentDocument; }
    function open(path) { return win.openFiles([path], 0); }
    function hasMessage() { return win.messageDialog && win.messageDialog.visible; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    Timer {
        id: ticker
        interval: 900
        repeat: true
        running: true
        onTriggered: {
            if (!win) {
                console.warn("RESULT", test.passed, "passed,", test.failed + 1, "failed");
                Qt.exit(1);
                return;
            }
            const v = test.view(), d = test.doc(), p = test.page();
            switch (test.step++) {
            case 0: {
                check("one new tab at the start", win.tabs.count === 1 && d && d.filePath === "", win.tabs.count);
                check("window glass layer", win.windowGlass && win.windowGlass.z < 0);
                // several files: the empty new tab makes room for them
                const files = ["src/main.cpp", "src/tool.py", "build", "docs/README.md", "docs/config.json"].map(f => test.proj + "/" + f);
                win.openFiles(files, 0);
                check("files open, empty tab gone", win.tabs.count === 5, win.tabs.count);
                const want = ["C++", "Python", "Bash", "Markdown", "JSON"];
                const got = [];
                for (let i = 0; i < 5; ++i) got.push(win.pageAt(i).language);
                // JSON files may be "JSON" or the newer "JSONC" of KSyntaxHighlighting
                if (got[4] === "JSONC") got[4] = "JSON";
                check("languages from name and content", JSON.stringify(got) === JSON.stringify(want), got);
                check("comment marks of the language", win.pageAt(1).view.lineComment === "#" && win.pageAt(0).view.lineComment === "//",
                      [win.pageAt(1).view.lineComment, win.pageAt(0).view.lineComment]);
                win.activate(0);
                check("highlighted", win.pageAt(0).highlighted);
                break;
            }
            case 1:
                v.goToLine(6, 1);
                check("status bar position", win.status.positionText.indexOf("6") >= 0, win.status.positionText);
                check("tab title", win.tabs.get(0).title === "main.cpp", win.tabs.get(0).title);
                test.shot("languages");
                // encodings and line endings, as found
                for (const f of ["utf8.txt", "utf8bom.txt", "utf16le.txt", "utf16be.txt", "latin1.txt", "crlf.txt", "mixed.txt"])
                    test.open(test.enc + "/" + f);
                break;
            case 2: {
                const want = { "utf8.txt": ["UTF-8", "LF"], "utf8bom.txt": ["UTF-8-BOM", "LF"], "utf16le.txt": ["UTF-16LE", "LF"],
                               "utf16be.txt": ["UTF-16BE", "LF"], "latin1.txt": ["ISO-8859-1", "LF"], "crlf.txt": ["UTF-8", "CRLF"] };
                for (const f in want) {
                    const dd = win.pageAt(win.indexOfPath(test.enc + "/" + f)).document;
                    check("detected " + f, dd.encoding === want[f][0] && dd.lineEnding === want[f][1], [dd.encoding, dd.lineEnding]);
                    if (f !== "crlf.txt") check("text of " + f, dd.text().indexOf("Grüße") >= 0, dd.text().substring(0, 40));
                }
                const mixed = win.pageAt(win.indexOfPath(test.enc + "/mixed.txt")).document;
                check("mixed line endings found", mixed.mixedLineEndings);
                win.activate(win.indexOfPath(test.enc + "/utf16be.txt"));
                break;
            }
            case 3: {
                check("status bar encoding", win.status.encodingText.indexOf("16") >= 0, win.status.encodingText);
                test.shot("encoding");
                // saved unchanged: the same bytes
                const before = TestTools.readHex(d.filePath);
                win.saveTab(win.currentIndex);
                check("UTF-16 BE saved unchanged", TestTools.readHex(d.filePath) === before);
                // an edit, saved: still UTF-16 BE with its mark and CRLF
                v.goToLine(1, 1);
                v.insertText("Neu ");
                check("modified marker", win.tabs.get(win.currentIndex).modified && d.modified);
                win.command("save");
                const hex = TestTools.readHex(d.filePath);
                check("UTF-16 BE kept", hex.startsWith("feff004e00650075"), hex.substring(0, 24));
                let cr = false, lf = false;
                for (let i = 0; i + 4 <= hex.length; i += 4) {
                    if (hex.substr(i, 4) === "000d") cr = true;
                    if (hex.substr(i, 4) === "000a") lf = true;
                }
                check("LF kept", lf && !cr);
                check("saved: no marker", !win.tabs.get(win.currentIndex).modified);
                // Latin-1 converted to UTF-8 with LF -> CRLF
                win.activate(win.indexOfPath(test.enc + "/latin1.txt"));
                win.command("encoding:UTF-8-BOM");
                win.command("eol:CRLF");
                win.command("save");
                const l = TestTools.readHex(test.enc + "/latin1.txt");
                check("converted to UTF-8 with BOM", l.startsWith("efbbbf") && l.indexOf("c3bc") > 0, l.substring(0, 30));
                check("converted to CRLF", l.indexOf("0d0a") > 0);
                // a new document cannot hold the euro sign in Latin-1
                win.activate(win.indexOfPath(test.enc + "/utf8.txt"));
                win.command("encoding:ISO-8859-1");
                check("refused: euro sign in Latin-1", test.doc().encoding === "UTF-8" && test.hasMessage(), test.doc().encoding);
                break;
            }
            case 4:
                test.shot("encoding-refused");
                win.messageDialog.close();
                // find and replace in main.cpp
                win.activate(0);
                v.goToLine(1, 1);
                win.command("replace");
                break;
            case 5: {
                const fb = p.findBar;
                fb.text = "sum";
                fb.refresh();
                check("find bar open", fb.visible && fb.replaceMode);
                check("matches counted", v.findCount === 3, v.findCount);
                check("first match selected while typing", v.selectedText() === "sum" && v.cursorLine === 11, [v.selectedText(), v.cursorLine]);
                fb.next(true);
                check("next match", v.selectedText() === "Sum" && v.cursorLine === 24, [v.selectedText(), v.cursorLine]);
                fb.caseSensitive = true;
                fb.wholeWord = true;
                fb.refresh();
                check("whole word, case", v.findCount === 2, v.findCount);
                test.shot("find");
                fb.regex = true;
                fb.text = "total\\s*\\+=\\s*(\\w+)";
                fb.replaceText = "total -= $1";
                fb.refresh();
                check("regex matches", v.findCount === 1, [v.findCount, v.patternError]);
                fb.replaceAll();
                check("regex replaced", d.text().indexOf("total -= v;") >= 0, d.text());
                v.undo();
                check("undone in one step", d.text().indexOf("total += v;") >= 0 && !d.modified, d.modified);
                fb.regex = false;
                fb.wholeWord = false;
                fb.text = "total";
                fb.markAll();
                check("mark all", v.markCount === 3, v.markCount);
                break;
            }
            case 6:
                test.shot("marks");
                p.findBar.close();
                // line commands on the Python file
                win.activate(1);
                v.goToLine(1, 1);
                break;
            case 7: {
                // line 3: "import sys" (line 1, the #! line, already starts with #)
                v.goToLine(3, 1);
                const first = v.lineText(3);
                win.command("duplicate");
                check("duplicate line", v.lineText(3) === first && v.lineText(4) === first, [v.lineText(3), v.lineText(4)]);
                win.command("deleteLines");
                check("delete line", v.lineText(4) !== first);
                win.command("toggleComment");
                check("comment with #", v.lineText(3) === "# " + first, v.lineText(3));
                win.command("toggleComment");
                check("uncomment", v.lineText(3) === first, v.lineText(3));
                win.command("moveDown");
                check("move line down", v.lineText(4) === first && v.cursorLine === 4, v.lineText(4));
                win.command("undo");
                v.goToLine(3, 1);
                win.command("upper");    // no selection: the word at the cursor
                check("upper case", v.lineText(3) === "IMPORT sys", v.lineText(3));
                win.command("undo");
                check("unchanged after undo", d.text() === TestTools.readUtf8(d.filePath));
                win.command("goToLine");
                check("go to line dialog", win.goTo.visible);
                break;
            }
            case 8:
                test.shot("goto");
                win.goTo.close();
                // find in files over the project; the hidden .git is left out
                win.findInFolder(test.proj);
                win.findInFiles.text = "TODO";
                win.findInFiles.start();
                break;
            case 9: {
                const s = win.findInFiles.search;
                if (s.running && test.waited++ < 10) { test.step--; break; }
                test.waited = 0;
                check("find in files: matches", s.matchCount === 3 && s.fileCount === 3, [s.matchCount, s.fileCount]);
                let hidden = false;
                for (let i = 0; i < s.rowCount(); ++i) if (s.get(i).filePath.indexOf("/.git/") >= 0) hidden = true;
                check("hidden folders left out", !hidden);
                test.shot("find-in-files");
                // a result opens its file with the match selected
                let row = -1;
                for (let i = 0; i < s.rowCount(); ++i) if (s.get(i).filePath.endsWith("notes.txt")) row = i;
                const r = s.get(row);
                win.findInFiles.resultActivated(r.filePath, r.line, r.column, r.length);
                check("result opened", test.doc() && test.doc().filePath.endsWith("notes.txt"), test.doc() ? test.doc().filePath : null);
                check("match selected", test.view().selectedText() === "TODO" && test.view().cursorLine === r.line,
                      [test.view().selectedText(), test.view().cursorLine, r.line]);
                win.findInFiles.close();
                break;
            }
            case 10:
                // another program changes notes.txt
                TestTools.writeUtf8(d.filePath, "Changed by another program\n");
                break;
            case 11: {
                if (!d.changedOnDisk && test.waited++ < 6) { test.step--; break; }
                test.waited = 0;
                check("change on disk noticed", d.changedOnDisk);
                const notice = test.find(p, "diskNotice");
                check("notice shown", notice && notice.visible);
                test.shot("changed-on-disk");
                test.find(p, "notice-reload").clicked();
                check("reloaded", d.text() === "Changed by another program\n" && !d.changedOnDisk && !notice.visible, d.text());
                // again, but the own edits are kept
                v.insertText("mine ");
                TestTools.writeUtf8(d.filePath, "Second change\n");
                break;
            }
            case 12: {
                if (!d.changedOnDisk && test.waited++ < 6) { test.step--; break; }
                test.waited = 0;
                test.find(p, "notice-keep").clicked();
                check("own edits kept", d.text().indexOf("mine ") >= 0 && d.modified && !d.changedOnDisk, d.text());
                // a large file: open quickly, no highlighting, a notice
                const t0 = TestTools.elapsed();
                test.open(test.home + "/large.c");
                const t = TestTools.elapsed() - t0;
                console.warn("TIME open large.c (5 MB)", t, "ms");
                check("large file opens in time", t < 5000, t);
                const lp = test.page();
                check("large file: not highlighted", lp.document.large && !lp.highlighted);
                check("large file notice", test.find(lp, "largeNotice").visible);
                const t1 = TestTools.elapsed();
                lp.view.goToLine(lp.view.lineCount - 5, 1);
                lp.view.insertText("// edited at the end\n");
                console.warn("TIME go to the end and type", TestTools.elapsed() - t1, "ms");
                check("large file: typing at the end in time", TestTools.elapsed() - t1 < 1500, TestTools.elapsed() - t1);
                break;
            }
            case 13: {
                test.shot("large");
                win.command("close");
                check("question before closing changes", win.saveQuestion.visible);
                win.saveQuestion.close();
                win.closeTab(win.currentIndex, true);
                const t0 = TestTools.elapsed();
                test.open(test.home + "/medium.cpp");
                console.warn("TIME open medium.cpp (9000 lines, highlighted)", TestTools.elapsed() - t0, "ms");
                check("medium file highlighted", test.page().highlighted);
                test.view().goToLine(4500, 1);
                // a binary file is refused, politely
                const before = win.tabs.count;
                const r = test.open(test.enc + "/program.bin");
                check("binary refused", r < 0 && win.tabs.count === before && test.hasMessage(), [r, win.tabs.count]);
                break;
            }
            case 14:
                test.shot("binary");
                win.messageDialog.close();
                test.shot("medium");
                // view options
                win.command("whitespace");
                win.command("lineEndings");
                win.activate(win.indexOfPath(test.enc + "/mixed.txt"));
                break;
            case 15:
                check("whitespace shown", v.showWhitespace && v.showLineEndings);
                test.shot("whitespace");
                win.command("whitespace");
                win.command("lineEndings");
                // folding in main.cpp
                win.activate(0);
                win.command("foldAll");
                break;
            case 16:
                check("folded", v.lineCount > 0 && v.isFolded(test.firstFoldable(v)));
                test.shot("folded");
                win.command("unfoldAll");
                // a new document with text that is not saved
                win.newDocument();
                test.view().insertText("A note that was never saved\nsecond line\n");
                check("new document", test.doc().filePath === "" && test.doc().modified);
                // the language chosen by hand
                win.command("lang:Markdown");
                check("language by hand", test.page().language === "Markdown");
                // the side panel with the project folder
                Config.workspace = test.proj;
                Config.sidePanel = true;
                break;
            case 17: {
                // the menu bar: with a menu open, pointing at another name
                // or Left/Right goes over to that menu
                {
                    const bar = win.menus;
                    const w = test.waited++;
                    if (w === 0) {
                        bar.holdOpen = true;
                        bar.openMenu("file");
                        test.step--;
                        break;
                    }
                    if (w === 1) {
                        check("file menu open", bar.openName === "file", bar.openName);
                        const edit = test.find(bar, "menu-edit");
                        const g = edit.mapToGlobal(edit.width / 2, edit.height / 2);
                        App.menuPointerMoved(Qt.point(g.x, g.y));
                        test.step--;
                        break;
                    }
                    if (w === 2) {
                        check("pointing at Edit opens its menu", bar.openName === "edit"
                              && bar.menu.lastIds.indexOf("undo") >= 0, [bar.openName, bar.menu.lastIds]);
                        App.menuStepRequested(1);
                        test.step--;
                        break;
                    }
                    if (w === 3) {
                        check("Right goes to the Search menu", bar.openName === "search", bar.openName);
                        App.menuStepRequested(-2);
                        test.step--;
                        break;
                    }
                    test.waited = 0;
                    check("Left goes back to File", bar.openName === "file" && bar.menu.lastIds.indexOf("saveAs") >= 0, bar.openName);
                    bar.holdOpen = false;
                    bar.closeMenu();
                }
                check("side panel",win.side.visible && win.side.page === "folder");
                const tree = win.side.tree;
                check("folder tree", tree.rows >= 4, tree.rows);
                test.shot("side-panel");
                win.side.page = "documents";
                break;
            }
            case 18: {
                // switching tabs must not move the side panel (its page
                // tabs and the list stay where they are)
                {
                    const pills = test.find(win.side, "sideTabs");
                    const list = win.side.documentList;
                    const at = pills.mapToItem(null, 0, 0).y + "/" + list.mapToItem(null, 0, 0).y + "/" + list.contentY;
                    if (test.waited === 0) test.sidePlaces = [];
                    test.sidePlaces.push(pills.mapToItem(null, 0, 0).y);
                    if (win.side.page === "documents") test.sidePlaces.push(at);
                    // with and without a folder, on both pages of the panel
                    if (test.waited++ < 8) {
                        win.activate(test.waited % win.tabs.count);
                        win.side.page = test.waited % 2 ? "folder" : "documents";
                        Config.workspace = test.waited < 4 ? "" : test.proj;
                        test.step--;
                        break;
                    }
                    test.waited = 0;
                    win.side.page = "documents";
                    test.sidePlaces = [test.sidePlaces.filter(p => typeof p === "number"),
                                       test.sidePlaces.filter(p => typeof p === "string")];
                    check("page tabs of the side panel stay put",
                          test.sidePlaces[0].every(p => p === test.sidePlaces[0][0]), test.sidePlaces[0]);
                    test.sidePlaces = test.sidePlaces[1];
                    check("side panel stays put while switching tabs",
                          test.sidePlaces.every(p => p === test.sidePlaces[0]), test.sidePlaces);
                }
                check("document list",win.side.documentList.count === win.tabs.count, [win.side.documentList.count, win.tabs.count]);
                test.shot("side-documents");
                // the session: saved and opened in a second window as next time
                check("session saved", win.saveSession());
                const s = App.loadSession();
                const untitled = s.tabs.filter(t => t.path === "");
                check("unsaved document in the session", untitled.length === 1 && untitled[0].text.indexOf("never saved") > 0,
                      untitled.map(t => t.text));
                Config.sidePanel = false;
                const c = Qt.createComponent("qrc:/qml/Main.qml");
                test.win2 = c.createObject(null);
                break;
            }
            case 19: {
                const w = test.win2;
                check("second window restores", w && w.tabs.count === win.tabs.count, w ? [w.tabs.count, win.tabs.count] : null);
                let found = null;
                for (let i = 0; w && i < w.tabs.count; ++i) {
                    const dd = w.pageAt(i).document;
                    if (dd.filePath === "" && dd.text().indexOf("never saved") >= 0) found = w.pageAt(i);
                }
                check("unsaved text restored", found && found.document.modified && found.language === "Markdown");
                const nb = w ? w.pageAt(w.indexOfPath(test.proj + "/notes.txt")) : null;
                check("kept edits restored", nb && nb.document.modified && nb.document.text().indexOf("mine ") >= 0);
                const mc = w ? w.pageAt(0) : null;
                check("cursor restored", mc && mc.view.cursorLine === win.pageAt(0).view.cursorLine,
                      mc ? [mc.view.cursorLine, win.pageAt(0).view.cursorLine] : null);
                if (w) { w.quitting = true; w.close(); w.destroy(); }
                test.win2 = null;
                // reopen a closed tab
                win.activate(3);    // README.md, never edited
                const path = test.doc().filePath;
                win.command("close");
                check("tab closed", win.indexOfPath(path) < 0, [path, win.saveQuestion.visible, test.doc() ? test.doc().modified : null]);
                win.command("reopen");
                check("closed tab reopened", win.indexOfPath(path) >= 0);
                // settings and the own title bar
                check("system title bar at first", (win.flags & Qt.FramelessWindowHint) === 0 && win.corners === 0);
                Config.ownTitleBar = true;
                break;
            }
            case 20: {
                check("own title bar", (win.flags & Qt.FramelessWindowHint) !== 0 && win.visible && win.reframed === 1, [win.flags, win.reframed]);
                const buttons = test.find(win.contentItem, "windowButtons");
                check("window buttons", buttons !== null && buttons.visible);
                check("documents survive the new frame", win.indexOfPath(test.proj + "/src/main.cpp") === 0);
                win.activate(0);
                test.shot("titlebar");
                win.openSettings();
                break;
            }
            case 21: {
                const card = test.find(win.currentPage, "titleBarCard");
                check("title bar switch", card !== null && card.isOn);
                test.shot("settings");
                // E-19: the font size and the zoom can be put back
                const std = Config.fontSize;
                Config.fontSize = std + 5;
                Config.zoom = 150;
                check("font size and zoom changed", Config.fontSize === std + 5 && Config.zoom === 150, [Config.fontSize, Config.zoom]);
                test.find(win.currentPage, "fontSizeReset").clicked();
                check("reset puts font size and zoom back", Config.fontSize === std && Config.zoom === 100, [Config.fontSize, Config.zoom, std]);
                const sc = test.find(win.currentPage, "settingsScroll");
                if (sc && sc.contentItem) sc.contentItem.contentY = sc.contentItem.contentHeight;
                break;
            }
            case 22: {
                test.shot("settings-end");
                const card = test.find(win.currentPage, "titleBarCard");
                card.switched(false);
                break;
            }
            case 23:
                check("system title bar again", (win.flags & Qt.FramelessWindowHint) === 0 && win.visible && win.reframed === 2, [win.flags, win.reframed]);
                // tab width and spaces follow the settings
                Config.tabWidth = 8;
                win.activate(0);
                break;
            case 24: {
                check("tab width from the settings", test.view().tabWidth === 8, test.view().tabWidth);
                Config.tabWidth = 4;
                // E-17: typing into a write-protected file says so, once
                test.open(test.enc + "/readonly.txt");
                const pg = test.page();
                check("write-protected file found", pg.document.readOnly && test.find(pg, "readOnlyNotice") !== null, pg.document.readOnly);
                check("no notice before typing", !test.find(pg, "readOnlyNotice").visible);
                pg.view.insertText("x");
                break;
            }
            case 25: {
                const pg = test.page(), n = test.find(pg, "readOnlyNotice");
                check("typing into a write-protected file: notice", n.visible && test.doc().modified);
                test.shot("read-only");
                test.find(n, "notice-ok").clicked();
                check("notice can be closed and stays closed", !n.visible);
                // E-16: saving a file with mixed line endings says that they are the same now
                win.activate(win.indexOfPath(test.enc + "/mixed.txt"));
                const mp = test.page(), md = mp.document;
                check("mixed file: no hint before saving", md.mixedLineEndings && !test.find(mp, "unifiedNotice").visible);
                win.saveTab(win.currentIndex);
                check("mixed line endings saved as one kind", TestTools.readHex(md.filePath).replace(/ /g, "") === "6f6e650d0a74776f0d0a74687265650d0a" && !md.mixedLineEndings && md.unifiedLineEndings, md.lineEnding);
                check("hint after saving mixed line endings", test.find(mp, "unifiedNotice").visible);
                test.shot("unified-line-endings");
                test.find(mp, "notice-ok").clicked();
                check("hint closed", !test.find(mp, "unifiedNotice").visible && !md.unifiedLineEndings);
                // E-13: the tabs have a role and a name; the tool tip is plain text with the path
                const t0 = win.tabStrip.tabAt(0);
                check("tab has role and name", t0.Accessible.role === Accessible.PageTab && t0.Accessible.name === win.tabs.get(0).title, [t0.Accessible.role, t0.Accessible.name]);
                check("tab tool tip: the path, as plain text", t0.tip.text === win.tabs.get(0).path && t0.tip.contentItem.textFormat === Text.PlainText, t0.tip.text);
                break;
            }
            case 26:
                test.shot("final");
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                win.quitting = true;
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
    function firstFoldable(v) {
        for (let l = 1; l <= v.lineCount; ++l) if (v.canFold(l)) return l;
        return -1;
    }
}
