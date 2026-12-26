/*
    Plays the user in a throw-away session (tests/run.sh): copies test
    entries like any program does (text, a picture, files, a password), and
    checks the two popups: the history from Klipper's own model through the
    bridge plasmoid (newest first, pinned on top, search, pin, delete,
    paste as plain text, clear all after asking, nothing of a password),
    the emoji picker (categories, search in German and English, skin tone,
    recently used, symbols and kaomoji), the keyboard, the names for screen
    readers, and what choosing does: on the clipboard, and typed into the
    window that had the focus when KWin allows the keys, "Copied" otherwise.

    The run decides what is there: with the bridge or with a stand-in for
    Klipper's D-Bus interface (text only), with or without the permission
    for the paste keys.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Clipboard

QtObject {
    id: test
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int tries: 0
    readonly property bool fake: Tools.fakeInput()
    readonly property var history: Popup.history
    readonly property var emoji: Popup.emoji
    readonly property string home: Tools.home()
    readonly property string targetFile: home + "/target.txt"
    readonly property string longText: "<b>bold</b> second entry " + "with a long text ".repeat(60) + "END"
    property string pinnedUuid: ""
    property string picked: ""
    property bool bridge: false

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function note(text) { console.warn("NOTE", text); }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, Tools.grabWindows(testOutput, name));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = find(item.children[i], name);
            if (f) return f;
        }
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name);
        return null;
    }
    function win() { return Tools.window("clipboardPopup"); }
    function page() { return win().historyPage; }
    function epage() { return win().emojiPage; }
    function key(k, modifiers, text) { Tools.sendKey(win(), k, modifiers || 0, text || ""); }
    function type(text) { for (const c of text) Tools.sendKey(win(), 0, 0, c); }
    function texts() { const out = []; for (let i = 0; i < history.count; ++i) out.push(history.get(i).text.slice(0, 24)); return out; }
    function rowWith(start) { for (let i = 0; i < history.count; ++i) if (history.get(i).text.indexOf(start) === 0) return i; return -1; }
    function rowOfKind(kind) { for (let i = 0; i < history.count; ++i) if (history.get(i).kind === kind) return i; return -1; }
    function shown() { return win().visible && win().placed; }
    function target() { return Tools.readFile(targetFile); }
    // after choosing: closed, and either pasted into the test window or announced
    function arrived(text) {
        if (Popup.pastes) return !Popup.open && target().indexOf(text) >= 0;
        return !Popup.open;
    }

    // each step returns true when it is done; false: asked again a little later
    readonly property var common: [
        () => {
            check("the popup window is there and hidden", win() !== null && !win().visible);
            check("emoji dictionaries of Plasma found", emoji.available);
            note("paste keys allowed by KWin: " + fake + ", popup pastes: " + Popup.pastes);
            Tools.startTarget(targetFile);
            return true;
        },
        () => { return Tools.readFile(targetFile) === "" && tries > 2; },
    ]

    // ---- the history through the bridge ----
    readonly property var bridgeSteps: [
        () => { Tools.copyText("first test entry"); return true; },
        () => { Tools.copyImage(96, 64, "#4fb3d9"); return true; },
        () => { Tools.copyFiles([home + "/Test folder/a.txt", home + "/Test folder/b.txt", home + "/Test folder/c.txt", home + "/Test folder/d.txt"]); return true; },
        () => { Tools.copyText(longText); return true; },
        () => { Tools.copySecret("secret-password-123"); return true; },
        () => { Tools.copyText("last test entry"); return true; },
        () => {
            if (fake) Tools.movePointer(300, 200);
            return true;
        },
        () => { Popup.showHistory(); return true; },
        () => {
            if (!(shown() && history.loaded && history.count >= 5)) return false;
            check("history comes from Klipper's model (bridge)", history.source === "bridge" && !history.limited, history.source);
            check("five entries, newest first", history.count === 5 && history.get(0).text === "last test entry" && history.get(4).text === "first test entry", texts());
            let secret = false;
            for (let i = 0; i < history.count; ++i) secret = secret || history.get(i).text.indexOf("secret-password") >= 0;
            check("an entry marked as a password is not in the history", !secret, texts());
            if (fake) check("the card opens at the pointer", Math.abs(win().card.x - 304) <= 2 && Math.abs(win().card.y - 204) <= 2, [win().card.x, win().card.y]);
            check("the search field has the keyboard", page().field.activeFocus);
            check("the first entry is the current one (visible focus)", page().list.currentIndex === 0 && page().list.currentItem.current);
            return true;
        },
        () => {
            const list = page().list;
            const picture = rowOfKind(History.Image), files = rowOfKind(History.Files), long_ = rowWith("<b>bold</b>");
            check("a picture, files and texts are told apart", picture >= 0 && files >= 0 && long_ >= 0, [picture, files, long_]);
            list.positionViewAtIndex(picture, ListView.Contain);
            const p = list.itemAtIndex(picture);
            if (!p || p.picture.status !== Image.Ready) return false;
            check("the picture is shown as a thumbnail", p.picture.visible && p.picture.height > 20 && p.picture.height <= 120, [p.picture.status, p.picture.height]);
            check("the files entry lists its files", history.get(files).files.length === 4 && history.get(files).files[0].indexOf("/Test folder/a.txt") > 0, history.get(files).files);
            list.positionViewAtIndex(long_, ListView.Contain);
            const l = list.itemAtIndex(long_);
            const label = find(l, "entryText");
            check("a long text is shortened", history.get(long_).text.length > 900 && label.text.length <= 401 && label.maximumLineCount === 3, label.text.length);
            check("text is shown as plain text, markup and all", label.textFormat === Text.PlainText && label.text.indexOf("<b>bold</b>") === 0);
            check("entries have names for screen readers", l.Accessible.name.indexOf("<b>bold</b>") === 0 && p.Accessible.name !== "" && l.pinButton.Accessible.name !== ""
                  && l.deleteButton.Accessible.name !== "" && l.plainButton.Accessible.name !== "", [l.Accessible.name, p.Accessible.name, l.pinButton.Accessible.name]);
            list.positionViewAtBeginning();
            shot("history");
            return true;
        },
        // search by typing
        () => { type("SECOND"); return true; },
        () => {
            if (history.count !== 1) return false;
            check("typing searches (any case)", page().field.text === "SECOND" && history.get(0).text.indexOf("<b>bold</b>") === 0, texts());
            key(Qt.Key_Escape);
            return true;
        },
        () => {
            check("Escape clears the search and keeps the popup", page().field.text === "" && Popup.open && history.count === 5, [page().field.text, Popup.open, history.count]);
            type("zzzz");
            return true;
        },
        () => {
            check("no match says so", history.count === 0 && find(win().contentItem, "historyEmpty").visible);
            key(Qt.Key_Escape);
            return true;
        },
        // pin with the keyboard
        () => {
            key(Qt.Key_Down); key(Qt.Key_Down);
            check("the arrow keys choose", page().list.currentIndex === 2, page().list.currentIndex);
            pinnedUuid = history.uuidAt(2);
            key(Qt.Key_P, Qt.ControlModifier);
            return true;
        },
        () => {
            if (history.pinned !== 1) return false;
            check("a pinned entry goes on top", history.get(0).uuid === pinnedUuid && history.get(0).starred && history.get(1).text === "last test entry", texts());
            shot("pinned");
            return true;
        },
        // delete with the keyboard: the second row, "last test entry"
        () => {
            page().list.currentIndex = 1;
            key(Qt.Key_Delete);
            return true;
        },
        () => {
            if (history.count !== 4) return false;
            check("Delete removes the chosen entry", rowWith("last test entry") < 0 && history.pinned === 1, texts());
            return true;
        },
        // Tab reaches the buttons
        () => {
            key(Qt.Key_Tab);
            return true;
        },
        () => {
            const w = win();
            check("Tab moves the focus to a button", w.activeFocusItem !== null && w.activeFocusItem !== page().field, String(w.activeFocusItem));
            page().field.forceActiveFocus();
            return true;
        },
        // paste as plain text: Shift+Enter on the long text
        () => {
            page().list.currentIndex = rowWith("<b>bold</b>");
            key(Qt.Key_Return, Qt.ShiftModifier);
            return true;
        },
        () => {
            if (Popup.pastes ? !arrived("END") : Popup.notice === "") return false;
            check("plain text: the whole text is on the clipboard", Tools.clipboardText() === longText, Tools.clipboardText().length);
            if (Popup.pastes) check("and pasted into the window that had the focus", target() === longText && Popup.pasted === 1, [target().length, Popup.pasted]);
            else {
                check("without the permission it says that it only copied", Popup.notice.length > 0 && find(win().contentItem, "notice").visible, Popup.notice);
                shot("copied");
            }
            return true;
        },
        () => { return !Popup.open; },
        () => {
            check("nothing of the history is kept after the popup closed", history.total === 0 && history.count === 0);
            check("no keys are sent without the permission", Popup.pastes || Popup.pasted === 0, Popup.pasted);
            Popup.showHistory();
            return true;
        },
        // Enter on the pinned entry (the files): Klipper puts it on the clipboard
        () => {
            if (!(shown() && history.loaded && history.count >= 4)) return false;
            check("the pin is still there after reopening", history.get(0).uuid === pinnedUuid && history.get(0).starred, texts());
            page().list.currentIndex = rowWith("first test entry");
            key(Qt.Key_Return);
            return true;
        },
        () => {
            if (Tools.clipboardText() !== "first test entry") return false;
            if (!arrived("first test entry")) return false;
            check("Enter puts the entry on the clipboard", true);
            if (Popup.pastes) check("and pastes it", target() === longText + "first test entry" && Popup.pasted === 2, [target().length, Popup.pasted]);
            return true;
        },
        () => { if (Popup.open) return false; Popup.showHistory(); return true; },
        // a click on the picture
        () => {
            if (!(shown() && history.loaded && history.count >= 4)) return false;
            Popup.choose(history.uuidAt(rowOfKind(History.Image)));
            return true;
        },
        () => {
            const formats = Tools.clipboardFormats();
            if (formats.indexOf("image/png") < 0) return false;
            check("a picture goes back on the clipboard as a picture", true, formats);
            return true;
        },
        () => { if (Popup.open) return false; Popup.showHistory(); return true; },
        // clear all asks first
        () => {
            if (!(shown() && history.loaded && history.count >= 4)) return false;
            find(win().contentItem, "clearAll").clicked();
            check("clear all asks first", page().confirming && find(win().contentItem, "confirmBar").visible && history.count >= 4);
            shot("confirm");
            key(Qt.Key_Escape);
            return true;
        },
        () => {
            check("Escape cancels the question", !page().confirming && Popup.open && history.count >= 4, history.count);
            find(win().contentItem, "clearAll").clicked();
            find(win().contentItem, "confirmClear").clicked();
            return true;
        },
        () => {
            if (history.total !== 1) return false;
            check("clear all removes everything but the pinned entry", history.pinned === 1 && history.get(0).uuid === pinnedUuid, texts());
            check("with only pinned entries left there is nothing to clear", !find(win().contentItem, "clearAll").visible);
            page().list.itemAtIndex(0).deleteButton.clicked();
            return true;
        },
        () => {
            if (history.total !== 0) return false;
            check("the delete button removes a pinned entry too", true);
            check("an empty history says so", find(win().contentItem, "historyEmpty").visible);
            Popup.showHistory();
            return true;
        },
        () => {
            check("the shortcut again closes the popup", !Popup.open && !win().visible);
            return true;
        },
    ]

    // ---- without the bridge: Klipper's D-Bus interface (a stand-in) ----
    readonly property var klipperSteps: [
        () => { Popup.showHistory(); return true; },
        () => {
            if (!(shown() && history.loaded)) return false;
            check("without the bridge the texts come from Klipper's interface", history.source === "klipper" && history.limited && history.count === 3
                  && history.get(0).text === "newest test text", [history.source, texts()]);
            const e = page().list.itemAtIndex(0);
            check("no pin and no delete button then, and a note why", !e.pinButton.visible && !e.deleteButton.visible && find(win().contentItem, "limitedNote").visible);
            shot("textonly");
            key(Qt.Key_Down);
            key(Qt.Key_Return);
            return true;
        },
        () => {
            const log = Tools.readFile(klipperLog);
            if (log.indexOf("set a second test text") < 0) return false;
            check("Enter asks Klipper to put that text on the clipboard", log.indexOf("item 1") >= 0, log);
            return true;
        },
        () => { if (Popup.open) return false; Popup.showHistory(); return true; },
        () => {
            if (!(shown() && history.loaded)) return false;
            find(win().contentItem, "clearAll").clicked();
            key(Qt.Key_Return);
            return true;
        },
        () => {
            if (history.total !== 0) return false;
            check("clear all (after asking) clears Klipper's history", Tools.readFile(klipperLog).indexOf("clear") >= 0);
            Popup.close();
            return true;
        },
    ]

    // ---- the emoji picker ----
    readonly property var emojiSteps: [
        () => {
            if (fake) Tools.movePointer(1200, 760);
            return true;
        },
        () => { Popup.showEmoji(); return true; },
        () => {
            if (!shown() || Popup.mode !== "emoji") return false;
            const w = win();
            if (fake) check("near the screen's corner the card stays on the screen", w.card.x + w.card.width <= w.width && w.card.y + w.card.height <= w.height && w.card.x < 1200, [w.card.x, w.card.y]);
            check("the emoji picker opens with the smileys", emoji.category === Emoji.Smileys && emoji.count > 100 && emoji.emojiAt(0) === "😀", [emoji.category, emoji.count]);
            check("tabs for the categories, symbols and kaomoji", emoji.categories.length === 11 && find(w.contentItem, "tab-" + Emoji.Kaomoji) !== null
                  && find(w.contentItem, "tab-" + Emoji.Symbols).Accessible.name !== "", emoji.categories);
            check("the search field has the keyboard", epage().field.activeFocus);
            check("an emoji has its name for screen readers", epage().grid.itemAtIndex(0).Accessible.name.length > 3, epage().grid.itemAtIndex(0).Accessible.name);
            shot("emoji");
            type("grinsen");
            return true;
        },
        () => {
            check("search by the German name", emoji.count > 0 && emoji.emojiAt(0) === "😀", [emoji.count, emoji.emojiAt(0)]);
            epage().field.text = "";
            type("grinning face");
            return true;
        },
        () => {
            check("search by the English name", emoji.count > 0 && emoji.emojiAt(0) === "😀", [emoji.count, emoji.emojiAt(0)]);
            shot("emoji-search");
            epage().field.text = "";
            type("zzzzqq");
            return true;
        },
        () => {
            check("no match says so", emoji.count === 0 && find(win().contentItem, "emojiEmpty").visible);
            key(Qt.Key_Escape);
            return true;
        },
        () => {
            check("Escape clears the search and keeps the popup", epage().field.text === "" && Popup.open && emoji.count > 100);
            // the next tab with the keyboard: people
            key(Qt.Key_PageDown);
            return true;
        },
        () => {
            check("Page Down goes to the next category", emoji.category === Emoji.People && emoji.emojiAt(0) === "👋", [emoji.category, emoji.emojiAt(0)]);
            find(win().contentItem, "toneButton").clicked();
            return true;
        },
        () => {
            check("the skin tones are offered", find(win().contentItem, "tones").visible && find(win().contentItem, "tone-3").Accessible.name !== "");
            shot("emoji-tones");
            find(win().contentItem, "tone-3").clicked();
            return true;
        },
        () => {
            check("the chosen skin tone is applied", emoji.tone === 3 && emoji.emojiAt(0) === "👋🏽", [emoji.tone, emoji.emojiAt(0)]);
            key(Qt.Key_Right);
            key(Qt.Key_Down);
            return true;
        },
        () => {
            const grid = epage().grid;
            check("the arrow keys move in the grid", grid.currentIndex === 9 && grid.currentItem.current, grid.currentIndex);
            picked = emoji.emojiAt(grid.currentIndex);
            key(Qt.Key_Return);
            return true;
        },
        () => {
            if (Popup.pastes ? !arrived(picked) : Popup.notice === "") return false;
            check("Enter puts the emoji on the clipboard", Tools.clipboardText() === picked && picked !== "", [Tools.clipboardText(), picked]);
            if (Popup.pastes) check("and types it into the window that had the focus", target().endsWith(picked), target().slice(-12));
            else check("without the permission it says that it only copied", Popup.notice.length > 0);
            return true;
        },
        () => { if (Popup.open) return false; Popup.showEmoji(); return true; },
        () => {
            if (!shown()) return false;
            check("the chosen emoji is first under recently used", emoji.categories[0] === Emoji.Recent && emoji.category === Emoji.Recent && emoji.count === 1
                  && emoji.emojiAt(0) === picked, [emoji.categories, emoji.count]);
            find(win().contentItem, "tab-" + Emoji.Symbols).clicked();
            return true;
        },
        () => {
            check("symbols", emoji.category === Emoji.Symbols && emoji.count > 80 && emoji.emojiAt(0) === "←", [emoji.count, emoji.emojiAt(0)]);
            find(win().contentItem, "tab-" + Emoji.Kaomoji).clicked();
            return true;
        },
        () => {
            check("kaomoji", emoji.category === Emoji.Kaomoji && emoji.count >= 30 && epage().grid.columns === 2, emoji.count);
            shot("kaomoji");
            // the other shortcut while this popup is open: it changes over
            Popup.showHistory();
            return true;
        },
        () => {
            check("the other shortcut changes to the other popup", Popup.open && Popup.mode === "history" && win().historyPage.visible && !win().emojiPage.visible);
            if (fake) {
                // a click beside the card
                Tools.movePointer(20, 20);
                Tools.click();
            } else {
                Popup.close();
            }
            return true;
        },
        () => {
            if (Popup.open) return false;
            check(fake ? "a click beside the card closes it" : "closed", !win().visible);
            return true;
        },
    ]

    property var steps: []
    Component.onCompleted: {
        bridge = klipperLog === "" || Tools.readFile(klipperLog) === "";
        steps = common.concat(bridge ? bridgeSteps : klipperSteps).concat(emojiSteps);
    }

    property Timer timer: Timer {
        interval: 350
        repeat: true
        running: true
        property bool busy: false
        onTriggered: {
            if (busy) return;
            busy = true;
            try { test.run(); } finally { busy = false; }
        }
    }
    function run() {
        if (step >= steps.length) {
            Tools.stopTarget();
            console.warn("RESULT", passed, "passed,", failed, "failed");
            Qt.exit(failed > 0 ? 1 : 0);
            timer.running = false;
            return;
        }
        ++tries;
        let done = false;
        try { done = steps[step]() !== false; }
        catch (e) { failed++; console.warn("FAIL step", step, "threw", e, e.stack); done = true; }
        if (!done && tries >= 25) {
            failed++;
            console.warn("FAIL step", step, "did not finish:", steps[step].toString().replace(/\s+/g, " ").slice(0, 160));
            done = true;
        }
        if (done) { ++step; tries = 0; }
    }
}
