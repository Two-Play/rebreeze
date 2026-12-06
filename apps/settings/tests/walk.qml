/*
    Works every control of every own page once: switches are flipped,
    lists get another choice, number fields and sliders another value,
    colours, texts and folders a new one, the first theme or wallpaper
    not chosen is chosen. What arrives in the configuration and on
    the buses is compared with KDE's modules afterwards (see
    tests/walk-compare.py). Buttons and cards that open or remove
    something are left alone.

    Only in the fully cut-off session:
    REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_OUT=folder REBREEZE_TEST_QML=tests/walk.qml tests/run.sh

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import ReBreeze.Settings

QQC2.ApplicationWindow {
    id: win
    width: 1200
    height: 800
    visible: true

    property var page: null
    property var queue: []      // [{file, level}]
    property int done: 0
    property int controls: 0

    // what path cards are given: a picture, or a folder next to the
    // test's own home (one inside it would already be indexed, …)
    readonly property string picture: Sys.run("sh", ["-c", "ls /usr/share/wallpapers/*/contents/images/*.png | head -1"]).trim()
    readonly property string folder: Sys.run("sh", ["-c", "mkdir -p \"$HOME/../rbtest-folder\" && realpath \"$HOME/../rbtest-folder\""]).trim()

    // inCard: below a card that is worked as a whole, its own inner
    // controls (the switch of a SwitchCard, …) are not worked again
    function controlsBelow(root, out, seen, inCard) {
        if (!root || typeof root !== "object" || seen.indexOf(root) >= 0) return;
        seen.push(root);
        // a dialog of the page (not one that removes something): worked
        // like the page, then accepted
        if (root.acceptText !== undefined && typeof root.accepted === "function" && root.destructive !== undefined) {
            if (!root.destructive) out.push({ kind: "dialog", item: root });
        }
        let card = true;
        if (typeof root.switched === "function" && root.isOn !== undefined && root.switchable !== false) out.push({ kind: "switch", item: root });
        else if (typeof root.activated === "function" && root.model !== undefined && root.value !== undefined && root.title !== undefined) out.push({ kind: "combo", item: root });
        else if (typeof root.changed === "function" && root.from !== undefined && root.to !== undefined && root.value !== undefined) out.push({ kind: "number", item: root });
        else if (typeof root.picked === "function" && root.color !== undefined) out.push({ kind: "color", item: root });
        else if (typeof root.picked === "function" && root.path !== undefined && root.folder !== undefined) out.push({ kind: "path", item: root });
        else if (typeof root.accepted === "function" && root.text !== undefined && root.title !== undefined) out.push({ kind: "text", item: root });
        else {
            card = false;
            // the plain controls a page uses itself
            // (also when switched off: the walk sets what a user would set
            // after switching it on)
            if (!inCard) {
                if (typeof root.moved === "function" && root.from !== undefined && root.stepSize !== undefined && typeof root.pressedChanged === "function") out.push({ kind: "slider", item: root });
                else if (typeof root.valueModified === "function" && root.from !== undefined && root.editable !== undefined) out.push({ kind: "spin", item: root });
                else if (typeof root.activated === "function" && root.currentIndex !== undefined && root.count !== undefined && root.textRole !== undefined) out.push({ kind: "list", item: root });
                else if (typeof root.toggled === "function" && root.checkable === true && root.checked !== undefined && root.autoExclusive !== true) out.push({ kind: "toggle", item: root });
                else if (typeof root.editingFinished === "function" && typeof root.accepted === "function" && root.readOnly === false && root.echoMode === 0 && root.placeholderText !== undefined && root.objectName !== "search") out.push({ kind: "field", item: root });
            }
            // a tile that is not chosen (a theme, a wallpaper): the first of
            // its row is clicked
            if ((root.current === false || root.isCurrent === false) && typeof root.clicked === "function" && root.modelData !== undefined && root.parent
                && !out.some(c => c.kind === "tile" && c.item.parent === root.parent)) out.push({ kind: "tile", item: root });
            // (file and folder dialogs are left alone: Qt's dialogs take no
            // file from outside; tests/targeted.qml covers what they set)
        }
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        // non-visual children too: dialogs, popups
        for (let i = 0; i < (root.data ? root.data.length : 0); ++i) kids.push(root.data[i]);
        for (const k of kids) controlsBelow(k, out, seen, inCard || card);
    }
    function work(c) {
        const it = c.item;
        switch (c.kind) {
        case "switch":
            it.switched(!it.isOn);
            break;
        case "combo": {
            const m = Array.isArray(it.model) ? it.model : [];
            const other = m.find(o => (o && o.value !== undefined ? o.value : o) !== it.value);
            if (other === undefined) return false;
            it.activated(other && other.value !== undefined ? other.value : other);
            break;
        }
        case "number": {
            const step = it.stepSize || 1;
            const v = Number(it.value) + step <= it.to ? Number(it.value) + step : Number(it.value) - step;
            it.changed(v);
            break;
        }
        case "color":
            try { it.picked(Qt.rgba(0.2, 0.4, 0.6, 1)); }
            catch (e) { it.picked(52.52, 13.40); }   // a place instead of a colour
            break;
        case "path":
            it.picked(it.folder ? win.folder : win.picture);
            break;
        case "dialog":
            if (!it.acceptEnabled) return false;
            it.accepted();
            break;
        case "text":
            it.accepted(String(it.text) === "" ? "rbtest" : String(it.text) + "x");
            break;
        case "slider": {
            // dragged: the value moves, then the handle is let go
            const step = it.stepSize || (it.to - it.from) / 10;
            it.value = it.value + step <= it.to ? it.value + step : it.value - step;
            it.moved();
            it.pressedChanged();
            break;
        }
        case "spin":
            it.value = it.value + (it.stepSize || 1) <= it.to ? it.value + (it.stepSize || 1) : it.value - (it.stepSize || 1);
            it.valueModified();
            break;
        case "list": {
            if (it.count < 2) return false;
            it.currentIndex = it.currentIndex === 0 ? 1 : 0;
            it.activated(it.currentIndex);
            break;
        }
        case "toggle":
            it.toggle();
            it.toggled();
            break;
        case "field":
            it.text = it.text === "" ? "rbtest" : it.text + "x";
            it.editingFinished();
            it.accepted();
            break;
        case "tile":
            it.clicked();
            break;
        }
        return true;
    }
    // the levels a page has: every `level === "…"` in its source
    function levels(file) {
        const src = Sys.readFile(":/qml/" + file) || "";
        const out = [""];
        const re = /level\s*===\s*"([a-zA-Z0-9_-]+)"/g;
        let m;
        while ((m = re.exec(src)) !== null) if (out.indexOf(m[1]) < 0) out.push(m[1]);
        // levels opened from a list (level = modelData[0]): the first
        // entries of the page's lists of the form ["KEY", i18n("Title"), …]
        if (/level\s*=\s*modelData\[0\]/.test(src)) {
            const re2 = /\[\s*"([A-Za-z0-9_-]+)"\s*,\s*i18n/g;
            while ((m = re2.exec(src)) !== null) if (out.indexOf(m[1]) < 0) out.push(m[1]);
        }
        return out;
    }

    Component.onCompleted: {
        const q = [];
        for (const id in Nav.own) {
            const file = Nav.own[id][4] + ".qml";
            for (const l of levels(file)) q.push({ file: file, level: l, id: id });
        }
        queue = q;
        console.warn("WALK", q.length, "pages and levels");
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        property bool loaded: false
        onTriggered: {
            if (win.done >= win.queue.length) {
                stop();
                console.warn("RESULT", win.controls, "controls worked on", win.queue.length, "pages and levels");
                Qt.exit(0);
                return;
            }
            const q = win.queue[win.done];
            if (!loaded) {
                if (win.page) win.page.destroy();
                const c = Qt.createComponent("qrc:/qml/" + q.file);
                win.page = c.status === Component.Ready ? c.createObject(win.contentItem, { width: 1100, height: 760 }) : null;
                if (!win.page) { console.warn("SKIP", q.file, c.errorString()); win.done++; return; }
                if (q.level !== "") { try { win.page.level = q.level; } catch (e) {} }
                loaded = true;
                return;
            }
            // second tick: the page has settled, work its controls
            const found = [];
            controlsBelow(win.page, found, [], false);
            // dialogs last: their fields first, then they are accepted;
            // tiles before everything (choosing a theme resets what was
            // set in it)
            const list = found.filter(c => c.kind === "tile")
                .concat(found.filter(c => c.kind !== "dialog" && c.kind !== "tile"))
                .concat(found.filter(c => c.kind === "dialog"));
            let n = 0;
            for (const c of list) {
                try {
                    if (work(c)) { ++n; console.warn("WORKED", q.id, q.level, c.kind, c.item.title || c.item.objectName || ""); }
                } catch (e) {
                    console.warn("ERROR", q.id, q.level, c.kind, c.item.title || "", String(e));
                }
            }
            // pages with an Apply button keep the changes until then (an
            // apply(…) that takes a value is a helper of a tile, not that)
            if (typeof win.page.apply === "function" && win.page.apply.length === 0) {
                try { win.page.apply(); console.warn("APPLIED", q.id, q.level); }
                catch (e) { console.warn("ERROR", q.id, q.level, "apply", String(e)); }
            }
            // pages that save through the system helper: what goes to it is
            // written down (the helper itself is not there in the cut-off
            // session)
            if (typeof win.page.save === "function" && win.page.save.length === 0) {
                try {
                    if (typeof win.page.saveArgs === "function") console.warn("ARGS", q.id, JSON.stringify(win.page.saveArgs()));
                    win.page.save();
                    console.warn("SAVED", q.id, q.level);
                } catch (e) { console.warn("ERROR", q.id, q.level, "save", String(e)); }
            }
            // the folder page: each folder gets one picked in the dialog
            if (q.id === "@folders" && q.level === "" && Array.isArray(win.page.folders)) {
                for (const f of win.page.folders) {
                    const dir = Sys.run("sh", ["-c", "mkdir -p \"$HOME/rbtest-" + f[0] + "\" && echo \"$HOME/rbtest-" + f[0] + "\""]).trim();
                    try { win.page.picked(f[0], f[1], dir); console.warn("WORKED", q.id, "", "folder", f[0]); }
                    catch (e) { console.warn("ERROR", q.id, "", "folder", String(e)); }
                }
            }
            win.controls += n;
            console.warn("PAGE", q.id, q.level || "-", n);
            loaded = false;
            win.done++;
        }
    }
}
