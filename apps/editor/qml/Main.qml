/*
    The editor window: tabs on top (in the title bar with the own frame),
    the menu row, then the side panel (folder and documents), the text of
    the current tab with its find bar, "find in files" below it and the
    status bar. The window is see-through when the shared setting is on
    (WindowGlass).

    Documents come from the command line, a second start (D-Bus), the open
    dialog, the recent files, the side panel and drops. With the session
    setting on, the tabs – unsaved new documents included – come back at the
    next start.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.syntaxhighlighting
import ReBreeze.Editor
import ReBreeze.Ui
// as Native: its names must never hide the ones of ReBreeze.Ui
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 56
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 14
    visible: true
    title: currentPage ? (currentPage.document ? (currentPage.document.modified ? "• " : "") + currentPage.title : currentPage.title) : i18n("Editor")

    // ---- own frame (like Files and Terminal) --------------------------------
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    Connections {
        target: Config
        function onChanged() {
            if (Config.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            win.visible = false;
            Qt.callLater(() => {
                if (!win) return;    // gone in the meantime
                Config.releaseWindow(win);
                win.ownFrame = Config.ownTitleBar;
                win.reframed++;
                if (wasMaximized) win.showMaximized();
                else win.showNormal();
                win.requestActivate();
                focusLater.restart();
            });
        }
    }
    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    function toggleMaximized() {
        if (maximized) showNormal();
        else showMaximized();
    }
    readonly property int corners: ownFrame && !maximized ? Style.windowRadius : 0
    color: corners > 0 ? "transparent" : Style.windowBackground

    WindowGlass { id: glass; window: win; radius: win.corners }
    readonly property alias windowGlass: glass

    // ---- tabs and pages -------------------------------------------------------
    ListModel { id: tabModel }
    property int nextId: 1
    property int currentIndex: 0
    readonly property alias tabs: tabModel
    readonly property alias pages: pageRepeater
    readonly property Item currentPage: {
        pageRepeater.count;
        const loader = pageRepeater.itemAt(currentIndex);
        return loader ? loader.item : null;
    }
    // the editor page of the current tab, or null (settings)
    readonly property Item currentEditor: currentPage && currentPage.document ? currentPage : null
    readonly property var currentView: currentEditor ? currentEditor.view : null
    readonly property var currentDocument: currentEditor ? currentEditor.document : null

    function pageAt(i) {
        const loader = pageRepeater.itemAt(i);
        return loader ? loader.item : null;
    }
    function indexOfUid(uid) {
        for (let i = 0; i < tabModel.count; ++i)
            if (tabModel.get(i).uid === uid) return i;
        return -1;
    }
    function indexOfPath(path) {
        // a link and its target are one file
        const real = App.canonicalPath(path);
        for (let i = 0; i < tabModel.count; ++i) {
            const t = tabModel.get(i);
            if (t.kind === "editor" && t.path !== "" && (t.path === path || App.canonicalPath(t.path) === real)) return i;
        }
        return -1;
    }
    // "New 1", "New 2" …: the smallest number not in use
    function untitledName() {
        const used = [];
        for (let i = 0; i < tabModel.count; ++i) {
            const p = pageAt(i);
            if (p && p.document && p.document.filePath === "") used.push(p.document.untitledName);
        }
        for (let n = 1; ; ++n) {
            const name = i18nc("name of a new document", "New %1", n);
            if (used.indexOf(name) < 0) return name;
        }
    }

    // a tab for a document; init: {path, encoding, text, modified, untitled,
    // language, lineEnding, cursor, contentY, line}. Returns the page, or
    // null if the file could not be opened (a message tells why)
    function addDocument(init, activateIt) {
        tabModel.append({ kind: "editor", uid: nextId++, title: "", modified: false, path: "" });
        const i = tabModel.count - 1;
        const page = pageAt(i);
        if (!page || !setupPage(page, init || {})) {
            tabModel.remove(i);
            if (currentIndex >= tabModel.count) currentIndex = Math.max(0, tabModel.count - 1);
            return null;
        }
        syncTab(i);
        if (activateIt !== false) activate(i);
        return page;
    }
    function setupPage(page, init) {
        const doc = page.document;
        const view = page.view;
        if (init.path) {
            if (!doc.load(init.path, init.encoding || "")) {
                if (init.text === undefined) {
                    showMessage(i18n("Cannot open the file"), doc.errorString);
                    return false;
                }
                // gone since last time: the kept text as a new document
                doc.untitledName = App.fileName(init.path);
                doc.restoreText(init.text, true);
            } else if (init.text !== undefined && init.modified) {
                doc.restoreText(init.text, true);
                // the file changed since the text was kept: say so before it is overwritten
                if (init.diskHash && init.diskHash !== doc.diskHash()) doc.markChangedOnDisk();
            }
            Config.addRecentFile(doc.filePath);
        } else {
            doc.untitledName = init.untitled || untitledName();
            doc.setEncoding(init.encoding || Config.newEncoding);
            doc.setLineEnding(init.lineEnding || Config.newLineEnding);
            if (init.text !== undefined) doc.restoreText(init.text, !!init.modified || init.text !== "");
            doc.setModified(!!init.modified && init.text !== "");
        }
        if (init.path && init.encoding && doc.encoding !== init.encoding) doc.setEncoding(init.encoding);
        if (init.lineEnding && init.path && doc.lineEnding !== init.lineEnding && init.modified) doc.setLineEnding(init.lineEnding);
        if (init.language) doc.language = init.language;
        if (init.line > 0) view.goToLine(init.line, 1);
        else if (init.cursor > 0) view.setCursorPosition(init.cursor);
        if (init.contentY > 0) view.contentY = init.contentY;
        return true;
    }
    // the model row follows the page (title, changes, path)
    function syncTab(i) {
        const p = pageAt(i);
        if (!p) return;
        tabModel.setProperty(i, "title", p.title);
        if (p.document) {
            tabModel.setProperty(i, "modified", p.document.modified);
            tabModel.setProperty(i, "path", p.document.filePath);
        }
    }
    function newDocument() {
        return addDocument({}, true);
    }
    // a new tab with nothing in it, unchanged: a file opened goes in there
    function pristineTab() {
        if (tabModel.count !== 1) return -1;
        const p = pageAt(0);
        return p && p.document && p.document.filePath === "" && !p.document.modified && p.view.lineCount <= 1 && p.document.text() === "" ? 0 : -1;
    }
    function openFiles(paths, line) {
        let last = -1;
        for (const path of paths) {
            if (App.isDir(path)) {
                Config.workspace = path;
                Config.sidePanel = true;
                sidePanel.showFolder();
                continue;
            }
            const open = indexOfPath(App.absolutePath(path));
            if (open >= 0) {
                last = open;
                continue;
            }
            const reuse = pristineTab();
            const page = addDocument({ path: path, line: paths.length === 1 ? line : 0 }, false);
            if (page) {
                last = tabModel.count - 1;
                if (reuse === 0 && last > 0) {
                    tabModel.remove(0);
                    last--;
                }
            }
        }
        if (last >= 0) {
            activate(last);
            if (line > 0 && paths.length === 1) pageAt(last).view.goToLine(line, 1);
        }
        return last;
    }
    function openSettings() {
        for (let i = 0; i < tabModel.count; ++i) {
            if (tabModel.get(i).kind === "settings") {
                activate(i);
                return;
            }
        }
        tabModel.append({ kind: "settings", uid: nextId++, title: i18n("Settings"), modified: false, path: "" });
        activate(tabModel.count - 1);
    }
    function activate(i) {
        if (i < 0 || i >= tabModel.count) return;
        currentIndex = i;
        focusLater.restart();
    }
    Timer {
        id: focusLater
        interval: 0
        onTriggered: if (win.currentPage) win.currentPage.focusContent()
    }
    function moveTab(from, to) {
        tabModel.move(from, to, 1);
        if (currentIndex === from) currentIndex = to;
        else if (from < currentIndex && to >= currentIndex) currentIndex--;
        else if (from > currentIndex && to <= currentIndex) currentIndex++;
    }

    // ---- saving -------------------------------------------------------------
    function saveTab(i, done, overwrite) {
        const p = pageAt(i);
        if (!p || !p.document) {
            if (done) done(true);
            return;
        }
        if (p.document.filePath === "") {
            saveTabAs(i, done);
            return;
        }
        // another program changed the file: not overwritten without asking
        if (!overwrite && !p.document.deletedOnDisk && p.document.changedOnDiskNow()) {
            askOverwrite.uid = tabModel.get(i).uid;
            askOverwrite.done = done || null;
            askOverwrite.open();
            return;
        }
        if (!p.document.save()) {
            showMessage(i18n("Not saved"), p.document.errorString);
            if (done) done(false);
            return;
        }
        Config.addRecentFile(p.document.filePath);
        if (done) done(true);
    }
    function saveTabAs(i, done) {
        const p = pageAt(i);
        if (!p || !p.document) return;
        saveDialog.uid = tabModel.get(i).uid;
        saveDialog.done = done || null;
        const folder = p.document.folder !== "" ? p.document.folder : (Config.workspace !== "" ? Config.workspace : App.homePath);
        saveDialog.currentFolder = App.toUrl(folder);
        saveDialog.selectedFile = App.toUrl(folder + "/" + (p.document.filePath !== "" ? p.document.fileName : p.document.untitledName + ".txt"));
        saveDialog.open();
    }
    // all changed documents, one after the other
    function saveAll(done) {
        const uids = [];
        for (let i = 0; i < tabModel.count; ++i) {
            const p = pageAt(i);
            if (p && p.document && p.document.modified) uids.push(tabModel.get(i).uid);
        }
        const step = () => {
            if (uids.length === 0) {
                if (done) done(true);
                return;
            }
            const i = indexOfUid(uids.shift());
            if (i < 0) return step();
            saveTab(i, ok => {
                if (ok) step();
                else if (done) done(false);
            });
        };
        step();
    }

    // ---- closing --------------------------------------------------------------
    // the files of closed tabs, for "reopen closed tab"
    property var closedFiles: []
    function closeTab(i, force) {
        if (i < 0 || i >= tabModel.count) return;
        const p = pageAt(i);
        if (!force && p && p.document && p.document.modified) {
            askSave.uid = tabModel.get(i).uid;
            askSave.title = i18n("Save the changes to “%1”?", p.title);
            askSave.open();
            return;
        }
        if (p && p.document && p.document.filePath !== "")
            closedFiles = closedFiles.concat([{ path: p.document.filePath, line: p.view.cursorLine }]).slice(-20);
        tabModel.remove(i);
        if (tabModel.count === 0) {
            // there is always a document
            newDocument();
            return;
        }
        if (currentIndex >= tabModel.count || currentIndex > i) currentIndex = Math.max(0, currentIndex - 1);
        else if (currentIndex === i) currentIndex = Math.min(i, tabModel.count - 1);
        focusLater.restart();
    }
    // the others, asking for each changed one
    function closeOtherTabs(keep) {
        const keepUid = tabModel.get(keep).uid;
        const uids = [];
        for (let i = 0; i < tabModel.count; ++i) if (tabModel.get(i).uid !== keepUid) uids.push(tabModel.get(i).uid);
        closeTabsByUid(uids);
    }
    function closeAllTabs() {
        const uids = [];
        for (let i = 0; i < tabModel.count; ++i) uids.push(tabModel.get(i).uid);
        closeTabsByUid(uids);
    }
    function closeTabsByUid(uids) {
        // unchanged ones at once, the changed ones each with the question
        for (const uid of uids) {
            const i = indexOfUid(uid);
            const p = pageAt(i);
            if (i >= 0 && !(p && p.document && p.document.modified)) closeTab(i, true);
        }
        pendingClose = uids.filter(uid => indexOfUid(uid) >= 0);
        closeNextPending();
    }
    property var pendingClose: []
    function closeNextPending() {
        while (pendingClose.length > 0) {
            const i = indexOfUid(pendingClose.shift());
            if (i >= 0) {
                closeTab(i, false);
                return;
            }
        }
    }
    function reopenClosed() {
        while (closedFiles.length > 0) {
            const last = closedFiles[closedFiles.length - 1];
            closedFiles = closedFiles.slice(0, -1);
            if (App.exists(last.path)) {
                openFiles([last.path], last.line);
                return true;
            }
        }
        return false;
    }

    property bool quitting: false
    // only the first editor keeps the session (a second one would overwrite its texts)
    readonly property bool sessionOn: Config.restoreSession && App.ownsSession
    onSessionOnChanged: lastSession = ""
    onClosing: close => {
        if (quitting) return;
        // the session is kept; if that failed (disk full), ask as without one
        if (sessionOn && saveSession()) return;
        let unsaved = 0;
        for (let i = 0; i < tabModel.count; ++i) {
            const p = pageAt(i);
            if (p && p.document && p.document.modified) unsaved++;
        }
        if (unsaved > 0) {
            close.accepted = false;
            askQuit.text = i18np("One document has changes that are not saved.", "%1 documents have changes that are not saved.", unsaved);
            askQuit.open();
        }
    }
    function quit() {
        win.close();
    }

    // ---- session ----------------------------------------------------------------
    function sessionTabs() {
        const list = [];
        for (let i = 0; i < tabModel.count; ++i) {
            const p = pageAt(i);
            if (!p || !p.document) continue;
            const d = p.document;
            const unsaved = d.modified || d.filePath === "";
            // a new, empty document is not worth keeping
            if (d.filePath === "" && !d.modified && d.text() === "") continue;
            list.push({
                path: d.filePath, untitled: d.untitledName, encoding: d.encoding, lineEnding: d.lineEnding,
                language: d.language, cursor: p.view.cursorPosition, contentY: p.view.contentY,
                modified: d.modified, text: unsaved ? d.text() : "", diskHash: d.filePath !== "" ? d.diskHash() : ""
            });
        }
        return list;
    }
    property string lastSession: ""
    function saveSession() {
        let current = 0, n = 0;
        for (let i = 0; i < tabModel.count; ++i) {
            const p = pageAt(i);
            if (!p || !p.document) continue;
            if (i === currentIndex) current = n;
            n++;
        }
        const tabs = sessionTabs();
        // nothing new since the last time: nothing to write
        const sig = JSON.stringify([tabs, current]);
        if (sig === lastSession) return true;
        const ok = App.saveSession(tabs, current);
        if (ok) lastSession = sig;
        return ok;
    }
    function restoreSession() {
        const s = App.loadSession();
        if (!s.tabs) return 0;
        let n = 0;
        for (const t of s.tabs) {
            if (!t.path && t.text === undefined) continue;
            if (addDocument(t, false)) n++;
        }
        if (n > 0) activate(Math.min(s.current || 0, tabModel.count - 1));
        return n;
    }
    // now and then, so a crash loses little
    Timer {
        interval: 20000
        repeat: true
        running: win.sessionOn && !win.quitting
        onTriggered: win.saveSession()
    }

    // ---- commands (menus, shortcuts, context menu) -------------------------------
    property string lastFind: ""
    function command(id) {
        const v = currentView, d = currentDocument, p = currentEditor;
        switch (id) {
        case "new": newDocument(); return;
        case "open": openDialog.currentFolder = App.toUrl(d && d.folder !== "" ? d.folder : (Config.workspace !== "" ? Config.workspace : App.homePath)); openDialog.open(); return;
        case "openFolder": folderDialog.purpose = "workspace"; folderDialog.open(); return;
        case "save": saveTab(currentIndex); return;
        case "saveAs": saveTabAs(currentIndex); return;
        case "saveAll": saveAll(); return;
        case "reload":
            if (d && d.filePath !== "") {
                if (d.modified) { askReopen.encoding = ""; askReopen.open(); }
                else if (!d.reload()) showMessage(i18n("Cannot reload the file"), d.errorString);
            }
            return;
        case "close": closeTab(currentIndex, false); return;
        case "closeOthers": closeOtherTabs(currentIndex); return;
        case "closeAll": closeAllTabs(); return;
        case "reopen": reopenClosed(); return;
        case "quit": quit(); return;
        case "settings": openSettings(); return;
        case "clearRecent": Config.clearRecentFiles(); return;
        case "sidePanel": Config.sidePanel = !Config.sidePanel; return;
        case "findInFiles": findPanel.open(v ? v.searchTextAtCursor() : ""); return;
        case "wrap": Config.wordWrap = !Config.wordWrap; return;
        case "whitespace": Config.showWhitespace = !Config.showWhitespace; return;
        case "lineEndings": Config.showLineEndings = !Config.showLineEndings; return;
        case "lineNumbers": Config.showLineNumbers = !Config.showLineNumbers; return;
        case "currentLine": Config.highlightCurrentLine = !Config.highlightCurrentLine; return;
        case "foldingOn": Config.folding = !Config.folding; return;
        case "zoomIn": Config.zoom = Config.zoom + 10; return;
        case "zoomOut": Config.zoom = Config.zoom - 10; return;
        case "zoomReset": Config.zoom = 100; return;
        case "fullScreen": if (visibility === Window.FullScreen) showNormal(); else showFullScreen(); return;
        }
        if (id.startsWith("open:")) { openFiles([id.substring(5)], 0); return; }
        if (!v) return;
        switch (id) {
        case "undo": v.undo(); break;
        case "redo": v.redo(); break;
        case "cut": v.cut(); break;
        case "copy": v.copy(); break;
        case "paste": v.paste(); break;
        case "delete": v.deleteSelection(); break;
        case "selectAll": v.selectAll(); break;
        case "duplicate": v.duplicateLines(); break;
        case "deleteLines": v.deleteLines(); break;
        case "moveUp": v.moveLines(-1); break;
        case "moveDown": v.moveLines(1); break;
        case "joinLines": v.joinLines(); break;
        case "sortAsc": v.sortLines(false, false, false); break;
        case "sortDesc": v.sortLines(true, false, false); break;
        case "sortAscNoCase": v.sortLines(false, true, false); break;
        case "sortNumeric": v.sortLines(false, false, true); break;
        case "removeDuplicates": v.removeDuplicateLines(); break;
        case "trim": v.trimTrailingSpaces(); break;
        case "indent": v.indentLines(1); break;
        case "unindent": v.indentLines(-1); break;
        case "tabsToSpaces": v.convertIndentation(true); break;
        case "spacesToTabs": v.convertIndentation(false); break;
        case "toggleComment": v.toggleComment(); break;
        case "upper": v.convertCase(1); break;
        case "lower": v.convertCase(0); break;
        case "title": v.convertCase(2); break;
        case "swapCase": v.convertCase(3); break;
        case "overwrite": v.overwrite = !v.overwrite; break;
        case "find": p.openFind(false); break;
        case "replace": p.openFind(true); break;
        case "findNext": findAgain(true); break;
        case "findPrevious": findAgain(false); break;
        case "findSelection": {
            const t = v.searchTextAtCursor();
            if (t !== "") {
                p.findBar.text = t;
                lastFind = t;
                v.find(t, 0);
            }
            break;
        }
        case "markSelection": {
            const t = v.searchTextAtCursor();
            if (t !== "") v.markAll(t, EditorView.CaseSensitive);
            break;
        }
        case "clearMarks": v.clearMarks(); break;
        case "goToLine": goToDialog.openFor(v); break;
        case "bracket": v.goToMatchingBracket(); break;
        case "foldAll": v.foldAll(); break;
        case "unfoldAll": v.unfoldAll(); break;
        case "fold": v.toggleFold(v.cursorLine); break;
        default:
            if (id.startsWith("encoding:")) convertEncoding(id.substring(9));
            else if (id.startsWith("reopenAs:")) reopenWithEncoding(id.substring(9));
            else if (id.startsWith("eol:")) d.setLineEnding(id.substring(4));
            else if (id.startsWith("lang:")) d.language = id.substring(5);
            return;
        }
        if (v) Qt.callLater(() => { if (win.currentView) win.currentView.forceActiveFocus(); });
    }
    function findAgain(forward) {
        const p = currentEditor;
        if (!p) return;
        if (p.findBar.text === "") {
            p.openFind(false);
            return;
        }
        if (!p.findBar.visible) p.view.highlightMatches(p.findBar.text, p.findBar.flags);
        p.findBar.next(forward);
    }
    function convertEncoding(enc) {
        const d = currentDocument;
        if (!d || d.encoding === enc) return;
        if (!d.canEncode(enc)) {
            showMessage(i18n("Cannot use %1", enc), i18n("The text has characters that %1 cannot hold. They would be lost when saving.", enc));
            return;
        }
        d.setEncoding(enc);
    }
    function reopenWithEncoding(enc) {
        const d = currentDocument;
        if (!d || d.filePath === "") return;
        if (d.modified) {
            askReopen.encoding = enc;
            askReopen.open();
            return;
        }
        if (!d.reload(enc)) showMessage(i18n("Cannot reload the file"), d.errorString);
    }

    // ---- menu contents ---------------------------------------------------------
    function encodingName(e) {
        switch (e) {
        case "UTF-8": return i18n("UTF-8");
        case "UTF-8-BOM": return i18n("UTF-8 with BOM");
        case "UTF-16LE": return i18n("UTF-16 Little Endian");
        case "UTF-16BE": return i18n("UTF-16 Big Endian");
        case "ISO-8859-1": return i18n("Latin-1 (ISO-8859-1)");
        }
        return e;
    }
    function lineEndingName(e) {
        return e === "CRLF" ? i18n("CRLF (carriage return and line feed)") : e === "CR" ? i18n("CR (carriage return)") : i18n("LF (line feed)");
    }
    function encodingEntries() {
        const d = currentDocument;
        const list = ["UTF-8", "UTF-8-BOM", "UTF-16LE", "UTF-16BE", "ISO-8859-1"];
        const entries = list.map(e => ({ id: "encoding:" + e, text: encodingName(e), radio: "enc", checked: d && d.encoding === e }));
        entries.push({ separator: true });
        entries.push({ text: i18n("Reopen with encoding"), icon: "view-refresh", enabled: !!(d && d.filePath !== ""),
                       items: list.map(e => ({ id: "reopenAs:" + e, text: encodingName(e) })) });
        entries.push({ separator: true });
        for (const e of ["LF", "CRLF", "CR"])
            entries.push({ id: "eol:" + e, text: lineEndingName(e), radio: "eol", checked: d && d.lineEnding === e && !d.mixedLineEndings });
        return entries;
    }
    function lineEndingEntries() {
        const d = currentDocument;
        return ["LF", "CRLF", "CR"].map(e => ({ id: "eol:" + e, text: lineEndingName(e), radio: "eol", checked: d && d.lineEnding === e && !d.mixedLineEndings }));
    }
    // the languages of KSyntaxHighlighting, in submenus by kind
    readonly property var hiddenLanguages: ["Alerts", "Alerts_indent", "Modelines", "Doxygen", "DoxygenLua", "Javadoc", "JSDoc", "Comments", "Email", "Purpose"]
    property var languageSections: null
    function languageEntries() {
        const p = currentEditor;
        const current = p ? p.language : "";
        const chosen = p && p.document.language !== "";
        if (!languageSections) {
            const sections = {};
            for (const def of Repository.definitions) {
                if (!def.name || hiddenLanguages.indexOf(def.name) >= 0 || def.name === "None") continue;
                const section = def.translatedSection || def.section || i18n("Other");
                if (!sections[section]) sections[section] = [];
                sections[section].push({ name: def.name, text: def.translatedName || def.name });
            }
            const keys = Object.keys(sections).sort((a, b) => a.localeCompare(b));
            languageSections = keys.map(k => ({ title: k, items: sections[k].sort((a, b) => a.text.localeCompare(b.text)) }));
        }
        const entries = [
            { id: "lang:", text: p ? i18n("Automatic (%1)", p.autoLanguage === "None" ? i18n("Plain text") : p.autoLanguage) : i18n("Automatic"), radio: "lang", checked: !chosen },
            { id: "lang:None", text: i18n("Plain text"), radio: "lang", checked: chosen && current === "None" },
            { separator: true }
        ];
        for (const s of languageSections)
            entries.push({ text: s.title, items: s.items.map(l => ({ id: "lang:" + l.name, text: l.text, radio: "lang", checked: chosen && current === l.name })) });
        return entries;
    }
    function menuEntries(name) {
        const v = currentView, d = currentDocument;
        const has = !!v;
        switch (name) {
        case "file": {
            const recent = Config.recentFiles.filter(f => App.exists(f)).slice(0, 10)
                .map(f => ({ id: "open:" + f, text: App.fileName(f) + "  —  " + App.folderOf(f), icon: App.iconFor(f) }));
            if (recent.length > 0) recent.push({ separator: true }, { id: "clearRecent", text: i18n("Clear the list"), icon: "edit-clear-history" });
            return [
                { id: "new", text: i18n("New"), icon: "document-new", shortcut: "Ctrl+N" },
                { id: "open", text: i18n("Open…"), icon: "document-open", shortcut: "Ctrl+O" },
                { text: i18n("Open recent"), icon: "document-open-recent", enabled: recent.length > 0, items: recent },
                { id: "openFolder", text: i18n("Open folder as workspace…"), icon: "folder-open" },
                { id: "reopen", text: i18n("Reopen closed tab"), icon: "edit-undo", enabled: closedFiles.length > 0, shortcut: "Ctrl+Shift+T" },
                { separator: true },
                { id: "save", text: i18n("Save"), icon: "document-save", enabled: has, shortcut: "Ctrl+S" },
                { id: "saveAs", text: i18n("Save as…"), icon: "document-save-as", enabled: has, shortcut: "Ctrl+Shift+S" },
                { id: "saveAll", text: i18n("Save all"), icon: "document-save-all", shortcut: "Ctrl+Alt+S" },
                { id: "reload", text: i18n("Reload from disk"), icon: "view-refresh", enabled: !!(d && d.filePath !== "") },
                { separator: true },
                { id: "close", text: i18n("Close tab"), icon: "tab-close", shortcut: "Ctrl+W" },
                { id: "closeOthers", text: i18n("Close other tabs"), icon: "tab-close-other", enabled: tabModel.count > 1 },
                { id: "closeAll", text: i18n("Close all tabs"), icon: "tab-close", shortcut: "Ctrl+Shift+W" },
                { separator: true },
                { id: "quit", text: i18n("Quit"), icon: "application-exit", shortcut: "Ctrl+Q" }
            ];
        }
        case "edit":
            return [
                { id: "undo", text: i18n("Undo"), icon: "edit-undo", enabled: has && v.canUndo, shortcut: "Ctrl+Z" },
                { id: "redo", text: i18n("Redo"), icon: "edit-redo", enabled: has && v.canRedo, shortcut: "Ctrl+Shift+Z" },
                { separator: true },
                { id: "cut", text: i18n("Cut"), icon: "edit-cut", enabled: has, shortcut: "Ctrl+X" },
                { id: "copy", text: i18n("Copy"), icon: "edit-copy", enabled: has, shortcut: "Ctrl+C" },
                { id: "paste", text: i18n("Paste"), icon: "edit-paste", enabled: has, shortcut: "Ctrl+V" },
                { id: "selectAll", text: i18n("Select all"), icon: "edit-select-all", enabled: has, shortcut: "Ctrl+A" },
                { separator: true },
                { text: i18n("Lines"), icon: "format-justify-left", enabled: has, items: [
                    { id: "duplicate", text: i18n("Duplicate"), shortcut: "Ctrl+D" },
                    { id: "deleteLines", text: i18n("Delete"), shortcut: "Ctrl+Shift+L" },
                    { id: "moveUp", text: i18n("Move up"), shortcut: "Ctrl+Shift+Up" },
                    { id: "moveDown", text: i18n("Move down"), shortcut: "Ctrl+Shift+Down" },
                    { id: "joinLines", text: i18n("Join"), shortcut: "Ctrl+J" },
                    { separator: true },
                    { id: "sortAsc", text: i18n("Sort A to Z") },
                    { id: "sortDesc", text: i18n("Sort Z to A") },
                    { id: "sortAscNoCase", text: i18n("Sort A to Z, ignoring case") },
                    { id: "sortNumeric", text: i18n("Sort by number") },
                    { id: "removeDuplicates", text: i18n("Remove duplicate lines") },
                    { separator: true },
                    { id: "trim", text: i18n("Remove trailing spaces") }
                ] },
                { text: i18n("Indentation"), icon: "format-indent-more", enabled: has, items: [
                    { id: "indent", text: i18n("Indent"), shortcut: "Tab" },
                    { id: "unindent", text: i18n("Unindent"), shortcut: "Shift+Tab" },
                    { separator: true },
                    { id: "tabsToSpaces", text: i18n("Tabs to spaces") },
                    { id: "spacesToTabs", text: i18n("Leading spaces to tabs") }
                ] },
                { text: i18n("Case"), icon: "format-text-capitalize", enabled: has, items: [
                    { id: "upper", text: i18n("UPPER CASE"), shortcut: "Ctrl+Shift+U" },
                    { id: "lower", text: i18n("lower case"), shortcut: "Ctrl+U" },
                    { id: "title", text: i18n("Title Case") },
                    { id: "swapCase", text: i18n("sWAP cASE") }
                ] },
                { id: "toggleComment", text: i18n("Comment or uncomment"), icon: "format-text-code", enabled: has, shortcut: "Ctrl+/" },
                { separator: true },
                { id: "overwrite", text: i18n("Overwrite mode"), checkable: true, checked: has && v.overwrite, enabled: has, shortcut: "Insert" }
            ];
        case "search":
            return [
                { id: "find", text: i18n("Find…"), icon: "edit-find", enabled: has, shortcut: "Ctrl+F" },
                { id: "replace", text: i18n("Replace…"), icon: "edit-find-replace", enabled: has, shortcut: "Ctrl+H" },
                { id: "findNext", text: i18n("Find next"), icon: "go-down-search", enabled: has, shortcut: "F3" },
                { id: "findPrevious", text: i18n("Find previous"), icon: "go-up-search", enabled: has, shortcut: "Shift+F3" },
                { id: "findSelection", text: i18n("Find the selected text"), enabled: has, shortcut: "Ctrl+F3" },
                { separator: true },
                { id: "markSelection", text: i18n("Mark all like the selection"), icon: "draw-highlight", enabled: has, shortcut: "Ctrl+M" },
                { id: "clearMarks", text: i18n("Clear marks"), icon: "edit-clear", enabled: has && v.markCount > 0 },
                { separator: true },
                { id: "findInFiles", text: i18n("Find in files…"), icon: "folder-saved-search", shortcut: "Ctrl+Shift+F" },
                { separator: true },
                { id: "goToLine", text: i18n("Go to line…"), icon: "go-jump", enabled: has, shortcut: "Ctrl+G" },
                { id: "bracket", text: i18n("Go to the matching bracket"), enabled: has, shortcut: "Ctrl+B" }
            ];
        case "view":
            return [
                { id: "sidePanel", text: i18n("Side panel"), checkable: true, checked: Config.sidePanel, shortcut: "F9" },
                { separator: true },
                { id: "wrap", text: i18n("Wrap long lines"), checkable: true, checked: Config.wordWrap, shortcut: "Alt+Z" },
                { id: "whitespace", text: i18n("Show spaces and tabs"), checkable: true, checked: Config.showWhitespace },
                { id: "lineEndings", text: i18n("Show line endings"), checkable: true, checked: Config.showLineEndings },
                { id: "lineNumbers", text: i18n("Line numbers"), checkable: true, checked: Config.showLineNumbers },
                { id: "currentLine", text: i18n("Highlight the current line"), checkable: true, checked: Config.highlightCurrentLine },
                { separator: true },
                { text: i18n("Folding"), icon: "view-list-tree", enabled: has, items: [
                    { id: "fold", text: i18n("Fold or unfold here"), shortcut: "Ctrl+Shift+[" },
                    { id: "foldAll", text: i18n("Fold all"), shortcut: "Ctrl+Alt+[" },
                    { id: "unfoldAll", text: i18n("Unfold all"), shortcut: "Ctrl+Alt+]" },
                    { separator: true },
                    { id: "foldingOn", text: i18n("Folding marks"), checkable: true, checked: Config.folding }
                ] },
                { separator: true },
                { id: "zoomIn", text: i18n("Zoom in"), icon: "zoom-in", shortcut: "Ctrl++" },
                { id: "zoomOut", text: i18n("Zoom out"), icon: "zoom-out", shortcut: "Ctrl+-" },
                { id: "zoomReset", text: i18n("Normal size"), icon: "zoom-original", shortcut: "Ctrl+0" },
                { separator: true },
                { id: "fullScreen", text: i18n("Full screen"), icon: "view-fullscreen", checkable: true, checked: visibility === Window.FullScreen, shortcut: "F11" }
            ];
        case "encoding": return encodingEntries();
        case "lineEnding": return lineEndingEntries();
        case "language": return languageEntries();
        }
        return [];
    }

    // ---- shortcuts -----------------------------------------------------------------
    Repeater {
        model: [
            ["new", "Ctrl+N"], ["open", "Ctrl+O"], ["save", "Ctrl+S"], ["saveAs", "Ctrl+Shift+S"], ["saveAll", "Ctrl+Alt+S"],
            ["close", "Ctrl+W"], ["closeAll", "Ctrl+Shift+W"], ["reopen", "Ctrl+Shift+T"], ["quit", "Ctrl+Q"], ["settings", "Ctrl+,"],
            ["find", "Ctrl+F"], ["replace", "Ctrl+H"], ["findNext", "F3"], ["findPrevious", "Shift+F3"], ["findSelection", "Ctrl+F3"],
            ["findInFiles", "Ctrl+Shift+F"], ["goToLine", "Ctrl+G"], ["markSelection", "Ctrl+M"],
            ["duplicate", "Ctrl+D"], ["deleteLines", "Ctrl+Shift+L"], ["moveUp", "Ctrl+Shift+Up"], ["moveDown", "Ctrl+Shift+Down"],
            ["joinLines", "Ctrl+J"], ["toggleComment", "Ctrl+/"], ["upper", "Ctrl+Shift+U"], ["lower", "Ctrl+U"],
            ["sidePanel", "F9"], ["bracket", "Ctrl+B"], ["wrap", "Alt+Z"], ["fold", "Ctrl+Shift+["], ["foldAll", "Ctrl+Alt+["], ["unfoldAll", "Ctrl+Alt+]"],
            ["zoomIn", "Ctrl++"], ["zoomIn", "Ctrl+="], ["zoomOut", "Ctrl+-"], ["zoomReset", "Ctrl+0"], ["fullScreen", "F11"]
        ]
        Item {
            required property var modelData
            Shortcut {
                sequence: modelData[1]
                onActivated: win.command(modelData[0])
            }
        }
    }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; onActivated: win.activate((win.currentIndex + 1) % tabModel.count) }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+Backtab", "Ctrl+PgUp"]; onActivated: win.activate((win.currentIndex + tabModel.count - 1) % tabModel.count) }
    Shortcut {
        sequence: "Escape"
        enabled: !!(win.currentEditor && win.currentEditor.findBar.visible)
        onActivated: win.currentEditor.findBar.close()
    }

    // ---- layout ---------------------------------------------------------------------
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: win.corners
        visible: false
        layer.enabled: win.corners > 0
    }
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: win.corners > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            TabStrip {
                id: strip
                Layout.fillWidth: true
                model: tabModel
                pages: pageRepeater
                window: win
                titleBar: win.ownFrame
                currentIndex: win.currentIndex
                // a document: its name, the icon of its type, the dot of unsaved
                // changes, the full path as tool tip, the text area's colour
                tabInfo: (index, model, page) => ({
                    title: model.title,
                    icon: model.kind === "settings" ? "configure" : (model.path !== "" ? App.iconFor(model.path) : "text-plain"),
                    modified: model.modified,
                    toolTip: model.path,
                    surface: page && page.item ? page.item.surfaceColor : Style.raised
                })
                minTabWidth: Kirigami.Units.gridUnit * 7
                newText: i18n("New document")
                newShortcut: "Ctrl+N"
                closeShortcut: "Ctrl+W"
                // ⌄: the recent files, then the settings
                moreText: i18n("Recent files and settings")
                moreEntries: () => {
                    const entries = Config.recentFiles.filter(p => App.exists(p)).slice(0, 10)
                        .map(p => ({ id: "open:" + p, icon: App.iconFor(p), text: App.fileName(p) + "  —  " + App.folderOf(p) }));
                    if (entries.length === 0) entries.push({ text: i18n("No recent files"), enabled: false });
                    entries.push({ separator: true });
                    entries.push({ id: "settings", text: i18n("Settings"), icon: "configure", shortcut: "Ctrl+," });
                    return entries;
                }
                onMoreTriggered: id => {
                    if (id === "settings") win.openSettings();
                    else if (id.startsWith("open:")) win.openFiles([id.substring(5)], 0);
                }
                onActivated: i => win.activate(i)
                onCloseRequested: i => win.closeTab(i, false)
                onNewRequested: win.newDocument()
                onMoveRequested: (from, to) => win.moveTab(from, to)
                onTabMenuRequested: (i, item, x, y) => {
                    tabMenu.uid = tabModel.get(i).uid;
                    const p = win.pageAt(i);
                    const hasFile = !!(p && p.document && p.document.filePath !== "");
                    tabMenu.popup(item, x, y, [
                        { id: "save", text: i18n("Save"), icon: "document-save", enabled: !!(p && p.document) },
                        { id: "copyPath", text: i18n("Copy the path"), icon: "edit-copy-path", enabled: hasFile },
                        { separator: true },
                        { id: "closeOthers", text: i18n("Close other tabs"), icon: "tab-close-other", enabled: tabModel.count > 1 },
                        { id: "close", text: i18n("Close tab"), icon: "tab-close", shortcut: "Ctrl+W" }
                    ]);
                }
            }

            MenuBar {
                id: menuBar
                Layout.fillWidth: true
                entries: name => win.menuEntries(name)
                sidePanelOpen: Config.sidePanel
                onTriggered: id => win.command(id)
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                SidePanel {
                    id: sidePanel
                    Layout.fillHeight: true
                    Layout.preferredWidth: Config.sidePanelWidth
                    visible: Config.sidePanel
                    tabs: tabModel
                    currentIndex: win.currentIndex
                    onOpenRequested: path => win.openFiles([path], 0)
                    onActivated: i => win.activate(i)
                    onCloseRequested: i => win.closeTab(i, false)
                    onFolderRequested: { folderDialog.purpose = "workspace"; folderDialog.open(); }
                    onFindInFolderRequested: folder => win.findInFolder(folder)
                }
                // the edge between panel and text: drag to resize
                Rectangle {
                    visible: Config.sidePanel
                    Layout.fillHeight: true
                    implicitWidth: 1
                    color: Style.separator
                    MouseArea {
                        anchors.fill: parent
                        anchors.leftMargin: -3
                        anchors.rightMargin: -3
                        cursorShape: Qt.SplitHCursor
                        property real startX
                        property int startWidth
                        onPressed: mouse => { startX = mapToItem(null, mouse.x, 0).x; startWidth = Config.sidePanelWidth; }
                        onPositionChanged: mouse => Config.sidePanelWidth = startWidth + mapToItem(null, mouse.x, 0).x - startX
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // the pages, one per tab; only the current one is shown
                    Item {
                        id: pageArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Repeater {
                            id: pageRepeater
                            model: tabModel
                            delegate: Loader {
                                id: pageLoader
                                required property int index
                                required property string kind
                                anchors.fill: parent
                                visible: index === win.currentIndex
                                sourceComponent: kind === "settings" ? settingsComponent : editorComponent

                                Component {
                                    id: editorComponent
                                    EditorPage {
                                        onTitleChanged: win.syncTab(pageLoader.index)
                                        onCommandRequested: id => win.command(id)
                                        Connections {
                                            target: document
                                            function onModifiedChanged() { win.syncTab(pageLoader.index); }
                                            function onFilePathChanged() { win.syncTab(pageLoader.index); }
                                        }
                                    }
                                }
                                Component {
                                    id: settingsComponent
                                    SettingsPage {}
                                }
                            }
                        }
                    }

                    FindInFilesPanel {
                        id: findPanel
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        defaultFolder: Config.workspace !== "" ? Config.workspace
                                       : win.currentDocument && win.currentDocument.folder !== "" ? win.currentDocument.folder : App.homePath
                        onResultActivated: (path, line, column, length) => win.openAt(path, line, column, length)
                        onBrowseRequested: { folderDialog.purpose = "find"; folderDialog.open(); }
                    }

                    StatusBar {
                        id: statusBar
                        Layout.fillWidth: true
                        page: win.currentEditor
                        onMenuRequested: (name, item) => statusMenu.toggle(item, 0, 0, win.menuEntries(name))
                        onCommandRequested: id => win.command(id)
                    }
                }
            }
        }
    }
    readonly property alias tabStrip: strip
    readonly property alias menus: menuBar
    readonly property alias findInFiles: findPanel
    readonly property alias side: sidePanel
    readonly property alias status: statusBar

    function findInFolder(folder) {
        findPanel.folder = folder;
        findPanel.open(currentView ? currentView.searchTextAtCursor() : "");
    }
    // a result of find in files: the file, the line, the match selected
    function openAt(path, line, column, length) {
        const i = openFiles([path], 0);
        if (i < 0) return;
        const v = pageAt(i).view;
        v.goToLine(line, 1);
        const start = v.cursorPosition + column - 1;
        v.setCursorPosition(start + length, start);
        v.forceActiveFocus();
    }

    // files and folders dropped on the window
    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: drop => {
            const paths = drop.urls.map(u => App.toLocalFile(u)).filter(p => p !== "");
            if (paths.length > 0) {
                win.openFiles(paths, 0);
                drop.acceptProposedAction();
            }
        }
    }

    // ---- own frame: resizing at the edges and a thin outline -------------------------
    Repeater {
        model: win.ownFrame && !win.maximized ? [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.TopEdge | Qt.LeftEdge, c: Qt.SizeFDiagCursor }, { e: Qt.BottomEdge | Qt.RightEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.TopEdge | Qt.RightEdge, c: Qt.SizeBDiagCursor }, { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }] : []
        delegate: MouseArea {
            required property var modelData
            readonly property int edge: modelData.e
            readonly property int grip: 5
            readonly property int corner: 14
            z: 100
            x: (edge & Qt.RightEdge) ? win.width - (edge & (Qt.TopEdge | Qt.BottomEdge) ? corner : grip) : 0
            y: (edge & Qt.BottomEdge) ? win.height - (edge & (Qt.LeftEdge | Qt.RightEdge) ? corner : grip) : 0
            width: (edge & (Qt.LeftEdge | Qt.RightEdge)) ? ((edge & (Qt.TopEdge | Qt.BottomEdge)) ? corner : grip) : win.width
            height: (edge & (Qt.TopEdge | Qt.BottomEdge)) ? ((edge & (Qt.LeftEdge | Qt.RightEdge)) ? corner : grip) : win.height
            parent: win.contentItem
            cursorShape: modelData.c
            hoverEnabled: true
            onPressed: win.startSystemResize(edge)
        }
    }
    Rectangle {
        parent: win.contentItem
        anchors.fill: parent
        z: 99
        visible: win.ownFrame && !win.maximized
        color: "transparent"
        border.color: Style.separator
        radius: win.corners
    }

    // ---- menus and dialogs ---------------------------------------------------------
    Native.NativeMenu {
        id: tabMenu
        property int uid: -1
        onTriggered: id => {
            const i = win.indexOfUid(uid);
            if (i < 0) return;
            if (id === "save") win.saveTab(i);
            else if (id === "copyPath") win.copyText(win.pageAt(i).document.filePath);
            else if (id === "closeOthers") win.closeOtherTabs(i);
            else if (id === "close") win.closeTab(i, false);
        }
    }
    Native.NativeMenu {
        id: statusMenu
        onTriggered: id => win.command(id)
    }
    readonly property alias statusMenu: statusMenu
    // the clipboard through a hidden field (QML has no clipboard of its own)
    TextEdit { id: clip; visible: false }
    function copyText(t) {
        clip.text = t;
        clip.selectAll();
        clip.copy();
    }

    Dialogs.FileDialog {
        id: openDialog
        title: i18n("Open")
        fileMode: Dialogs.FileDialog.OpenFiles
        nameFilters: [i18n("All files (*)"), i18n("Text files (*.txt *.md *.log)"), i18n("Source code (*.c *.cpp *.h *.hpp *.py *.js *.ts *.qml *.rs *.go *.java *.sh)")]
        onAccepted: win.openFiles(selectedFiles.map(u => App.toLocalFile(u)), 0)
    }
    Dialogs.FileDialog {
        id: saveDialog
        property int uid: -1
        property var done: null
        title: i18n("Save as")
        fileMode: Dialogs.FileDialog.SaveFile
        onAccepted: {
            const i = win.indexOfUid(uid);
            const p = win.pageAt(i);
            if (!p) return;
            const target = App.toLocalFile(selectedFile);
            const other = win.indexOfPath(target);
            if (other >= 0 && other !== i) {
                // two tabs on one file would overwrite each other
                win.showMessage(i18n("Not saved"), i18n("“%1” is open in another tab. Close that tab first.", App.fileName(target)));
                if (done) done(false);
                return;
            }
            const ok = p.document.saveAs(target);
            if (!ok) win.showMessage(i18n("Not saved"), p.document.errorString);
            else Config.addRecentFile(p.document.filePath);
            if (done) done(ok);
        }
        onRejected: if (done) done(false)
    }
    Dialogs.FolderDialog {
        id: folderDialog
        // "workspace" or "find"
        property string purpose: "workspace"
        title: purpose === "find" ? i18n("Search in folder") : i18n("Open folder as workspace")
        currentFolder: App.toUrl(Config.workspace !== "" ? Config.workspace : App.homePath)
        onAccepted: {
            const path = App.toLocalFile(selectedFolder);
            if (purpose === "find") {
                findPanel.folder = path;
            } else {
                Config.workspace = path;
                Config.sidePanel = true;
                sidePanel.showFolder();
            }
        }
    }

    ConfirmDialog {
        id: askSave
        objectName: "askSave"
        property int uid: -1
        text: i18n("Your changes are lost if you do not save them.")
        acceptText: i18n("Save")
        acceptIcon: "document-save"
        otherText: i18n("Don't save")
        otherIcon: "edit-delete"
        onAccepted: {
            const i = win.indexOfUid(uid);
            win.saveTab(i, ok => {
                if (ok) win.closeTab(win.indexOfUid(uid), true);
                win.closeNextPending();
            });
        }
        onOther: {
            win.closeTab(win.indexOfUid(uid), true);
            win.closeNextPending();
        }
        onRejected: win.pendingClose = []
    }
    ConfirmDialog {
        id: askQuit
        objectName: "askQuit"
        title: i18n("Quit without saving?")
        acceptText: i18n("Save all")
        acceptIcon: "document-save-all"
        otherText: i18n("Quit without saving")
        otherIcon: "application-exit"
        onAccepted: win.saveAll(ok => {
            if (ok) {
                win.quitting = true;
                win.close();
            }
        })
        onOther: {
            win.quitting = true;
            win.close();
        }
    }
    ConfirmDialog {
        id: askOverwrite
        objectName: "askOverwrite"
        property int uid: -1
        property var done: null
        title: i18n("The file was changed by another program")
        text: i18n("Saving replaces the new version on the disk with yours. Reloading shows the new version and loses your changes.")
        acceptText: i18n("Overwrite")
        acceptIcon: "document-save"
        otherText: i18n("Reload")
        otherIcon: "view-refresh"
        destructive: true
        onAccepted: win.saveTab(win.indexOfUid(uid), done, true)
        onOther: {
            const p = win.pageAt(win.indexOfUid(uid));
            if (p && p.document) p.document.reload();
            if (done) done(false);
        }
        onRejected: if (done) done(false)
    }
    ConfirmDialog {
        id: askReopen
        objectName: "askReopen"
        property string encoding
        title: encoding === "" ? i18n("Reload the file?") : i18n("Reopen with %1?", encoding)
        text: i18n("The changes that are not saved are lost.")
        acceptText: encoding === "" ? i18n("Reload") : i18n("Reopen")
        acceptIcon: "view-refresh"
        destructive: true
        onAccepted: if (win.currentDocument && !win.currentDocument.reload(encoding)) win.showMessage(i18n("Cannot reload the file"), win.currentDocument.errorString)
    }
    ConfirmDialog {
        id: message
        objectName: "message"
        cancelVisible: false
        acceptText: i18n("OK")
    }
    readonly property alias messageDialog: message
    readonly property alias saveQuestion: askSave
    readonly property alias goTo: goToDialog
    function showMessage(title, text) {
        message.title = title;
        message.text = text;
        message.open();
    }

    FormDialog {
        id: goToDialog
        objectName: "goToDialog"
        property var view: null
        title: i18n("Go to line")
        acceptText: i18n("Go")
        acceptIcon: "go-jump"
        acceptEnabled: /^\s*\d+\s*([:,]\s*\d+\s*)?$/.test(lineField.text)
        function openFor(v) {
            view = v;
            lineField.text = "";
            lineField.placeholderText = i18n("1 to %1, or line:column", v.lineCount);
            open();
            lineField.forceActiveFocus();
        }
        onAccepted: {
            const parts = lineField.text.split(/[:,]/);
            view.goToLine(parseInt(parts[0]), parts.length > 1 ? parseInt(parts[1]) : 1);
            view.forceActiveFocus();
        }
        QQC2.Label {
            text: i18n("Line %1 of %2", view ? view.cursorLine : 0, view ? view.lineCount : 0)
            color: Style.subText
        }
        QQC2.TextField {
            id: lineField
            Layout.fillWidth: true
            inputMethodHints: Qt.ImhPreferNumbers
            onAccepted: if (goToDialog.acceptEnabled) goToDialog.accept()
        }
    }

    // a second start of the editor hands its files over
    Connections {
        target: App
        function onOpenRequested(files, token) {
            if (files.length > 0) win.openFiles(files, 0);
            App.activate(win, token);
        }
    }

    Component.onCompleted: {
        ownFrame = Config.ownTitleBar;
        if (sessionOn) restoreSession();
        if (App.startFiles.length > 0) openFiles(App.startFiles, App.startLine);
        if (tabModel.count === 0) newDocument();
    }
}
