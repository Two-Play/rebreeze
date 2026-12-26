/*
    Test driver for the log-out dialog; added by tests/run.sh to its copy of
    the package only (one Loader line at the end of Logout.qml). What the
    dialog would ask the program to do is only noted here, never passed on
    (and the throw-away session has no session manager and no system bus
    anyway). The last step is Escape: Cancel, which ends the program.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtTest

Item {
    id: t
    TestConfig { id: cfg }
    TestEvent { id: ev }
    property int passed: 0
    property int failed: 0
    property var asked: []
    function check(ok, what) {
        if (ok) { passed += 1; console.log("PASS " + what); }
        else { failed += 1; console.log("FAIL " + what); }
    }
    function key(k) { ev.keyClick(k, 0, -1); }
    function focusedName() { const i = root.Window.activeFocusItem; return i ? i.Accessible.name : ""; }
    function shot(name) {
        if (cfg.shots === "") return;
        root.grabToImage(result => console.log((result.saveToFile(cfg.shots + "/" + name + ".png") ? "SHOT " : "FAIL screenshot ") + name));
    }
    // nothing reaches the program: what the dialog would ask for is only noted
    Component.onCompleted: root.perform = id => { t.asked.push(id); }
    property var steps: [
        () => {
            console.log("INFO the program says: shut down " + maysd + ", log out " + canLogout + ", sleep " + spdMethods.SuspendState);
            // a session that allows nothing: only Cancel is on offer
            root.mayShutDown = false; root.mayLogOut = false; root.maySleep = false; root.mayHibernate = false;
            return 300;
        },
        () => {
            check(root.actions.length === 1 && root.actions[0].id === "cancel", "a session that allows nothing is offered only Cancel");
            check(focusedName() === "Cancel" || (key(Qt.Key_Tab), focusedName() === "Cancel"), "Cancel has the keyboard then");
            // now a session that allows everything
            root.mayShutDown = true; root.mayLogOut = true; root.maySleep = true; root.mayHibernate = true;
            return 400;
        },
        () => {
            const names = root.actions.map(a => a.text).join(" | ");
            console.log("INFO actions: " + names);
            check(names === "Sleep | Hibernate | Restart | Shut down | Log out | Cancel", "every action the session allows is offered");
            check(!root.counting, "no countdown when nothing in particular was asked for");
            const c = content.mapToItem(null, 0, 0);
            check(c.x >= 0 && c.y >= 0 && c.x + content.width <= root.width && c.y + content.height <= root.height, "the dialog fits the screen");
            let unnamed = 0; const seen = [];
            for (let i = 0; i < 6; ++i) { key(Qt.Key_Tab); const n = focusedName(); if (!n) unnamed += 1; seen.push(n); }
            check(unnamed === 0 && seen.indexOf("Cancel") >= 0 && seen.indexOf("Restart") >= 0, "Tab reaches every action, each has a screen-reader name (" + seen.join(", ") + ")");
            buttons.itemAt(0).forceActiveFocus(Qt.TabFocusReason);
            key(Qt.Key_Right); key(Qt.Key_Right);
            check(focusedName() === "Restart", "the arrow keys move between the actions");
            return 300;
        },
        () => { shot("logout-" + cfg.variant); return 500; },
        () => {
            key(Qt.Key_Return);
            check(asked.join(",") === "reboot", "Return asks for exactly the focused action (" + asked.join(",") + ")");
            asked = [];
            // "Restart" was asked for: a countdown, the other actions are gone
            root.kind = ShutdownType.ShutdownTypeReboot; root.remaining = 3; root.counting = true;
            return 400;
        },
        () => {
            check(root.actions.map(a => a.id).join(",") === "reboot,cancel", "asked to restart: only Restart and Cancel");
            check(title.text.indexOf("Restarting in") === 0, "the countdown is announced (" + title.text + ")");
            return 300;
        },
        () => { shot("logout-countdown-" + cfg.variant); return 500; },
        () => { key(Qt.Key_Left); return 3500; },
        () => {
            check(asked.length === 0 && !root.counting, "a key press stops the countdown, nothing happens on its own");
            root.updates = true; root.remaining = 2; root.counting = true;
            return 3200;
        },
        () => {
            check(asked.join(",") === "rebootUpdate", "left alone, the countdown ends in the action that was asked for (" + asked.join(",") + ")");
            console.log("RESULT " + passed + " passed, " + failed + " failed");
            key(Qt.Key_Escape);      // Cancel: the program ends
            return 3000;
        },
        () => { console.log("FAIL Escape did not close the dialog"); return 100; },
    ]
    property int at: 0
    Timer { id: pause; onTriggered: t.next() }
    function next() {
        if (at >= steps.length) return;
        let wait = 300;
        try { const r = steps[at++](); if (typeof r === "number") wait = r; }
        catch (e) { check(false, "step " + at + " threw: " + e); }
        pause.interval = wait; pause.start();
    }
    Timer { interval: 1200; running: true; onTriggered: t.next() }
}
