/*
    Test driver for the lock screen. tests/run.sh copies the package into
    its throw-away folder and adds this file there (one Loader line at the
    end of the copy of LockUi.qml); the package in the repository and the
    installed one never contain it. Loaded from inside LockUi.qml, it sees
    that file's ids (ui, field, card, …) and drives them with real key and
    mouse events (QtTest). The password it types is the test password of the
    private PAM stack that run.sh sets up for the test user.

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
    property var steps: []
    property int at: 0
    readonly property Item rootItem: ui.parent

    function check(ok, what) {
        if (ok) { passed += 1; console.log("PASS " + what); }
        else { failed += 1; console.log("FAIL " + what); }
    }
    function key(k, modifiers) { ev.keyClick(k, modifiers || 0, -1); }
    function type(text) { for (const c of text) ev.keyClickChar(c, 0, -1); }
    function click(item) { ev.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, 0, -1); }
    function focused() { return ui.Window.activeFocusItem; }
    function shot(name) {
        if (cfg.shots === "") return;
        rootItem.grabToImage(result => {
            const file = cfg.shots + "/" + name + ".png";
            console.log((result.saveToFile(file) ? "SHOT " : "FAIL screenshot ") + file);
        });
    }
    function inside(item, what) {
        const p = item.mapToItem(null, 0, 0);
        check(p.x >= 0 && p.y >= 0 && p.x + item.width <= ui.width + 0.5 && p.y + item.height <= ui.height + 0.5,
              what + " is inside the screen (" + Math.round(p.x) + "," + Math.round(p.y) + " " + Math.round(item.width) + "x" + Math.round(item.height)
              + " in " + ui.width + "x" + ui.height + ")");
    }

    // stand-ins for parts the throw-away session cannot offer (no logind, one layout)
    QtObject {
        id: fakeSessions
        property bool canSuspend: true
        property bool canHibernate: false
        property bool canReboot: true
        property bool canShutdown: true
        property bool canSwitchUser: true
        property int suspends: 0
        property int reboots: 0
        property int shutdowns: 0
        property int switches: 0
        signal aboutToSuspend()
        function suspend() { suspends += 1; }
        function hibernate() {}
        function reboot() { reboots += 1; }
        function shutdown() { shutdowns += 1; }
        function switchUser() { switches += 1; }
    }
    QtObject {
        id: fakeKeyboard
        property int count: 2
        property int index: 0
        readonly property string longName: index === 0 ? "English (US)" : "German"
        readonly property string shortName: index === 0 ? "us" : "de"
        function next() { index = (index + 1) % 2; }
    }
    QtObject { id: fakeCaps; property bool on: false }

    function standIns() {
        ui.sessions = fakeSessions;
        ui.keyboard = fakeKeyboard;
        ui.capsLock = fakeCaps;
    }

    // ---- Scenarios: lists of steps; a step returns the pause before the next ------
    function lockViewSteps() {
        return [
            () => {
                check(!ui.prompt, "starts on the lock view");
                check(clock.visible && clock.opacity === 1, "lock view shows the clock");
                check(hint.visible, "lock view shows the hint");
                check(card.opacity === 0 && !card.enabled, "sign-in controls are hidden and switched off on the lock view");
                check(ui.wallpaperItem !== null, "the greeter's wallpaper is used");
                check(String(kscreenlocker_userName) === "Test User", "runs as the test user (" + kscreenlocker_userName + ")");
                inside(clock, "clock");
                shot("lock-" + cfg.variant);
                return 500;
            },
        ];
    }
    function layoutSteps() {
        return [
            () => { standIns(); key(Qt.Key_Space); return 900; },
            () => {
                check(ui.prompt, "a key press moves to the sign-in view");
                check(field.text === "", "Space wakes without typing a character");
                inside(card, "sign-in");
                inside(powerRow, "power buttons");
                inside(leftRow, "keyboard layout");
                const c = card.mapToItem(null, 0, 0), p = powerRow.mapToItem(null, 0, 0);
                check(c.y + card.height <= p.y, "sign-in does not overlap the bottom row");
                check(field.width >= 200, "password field is wide enough (" + Math.round(field.width) + ")");
                if (cfg.reader === "none")
                    check(!other.fingerprint && !other.visible, "no fingerprint hint where PAM says there is no reader");
                shot("sign-in-" + cfg.variant);
                return 500;
            },
        ];
    }
    function mainSteps() {
        return [
            // wake by typing: the character lands in the password field
            () => { type("a"); return 800; },
            () => {
                check(ui.prompt, "typing moves to the sign-in view");
                check(field.text === "a", "the typed character is in the password field");
                check(field.input.activeFocus, "the password field has the keyboard");
                check(field.input.echoMode === TextInput.Password, "the password is hidden");
                key(Qt.Key_Escape); return 300;
            },
            () => { check(field.text === "" && ui.prompt, "Escape empties the field first"); key(Qt.Key_Escape); return 800; },
            () => {
                check(!ui.prompt, "Escape on the empty field returns to the lock view");
                ev.mouseClick(ui, 100, 100, Qt.LeftButton, 0, -1); return 800;
            },
            () => {
                check(ui.prompt && field.input.activeFocus, "a click moves to the sign-in view, keyboard in the password field");
                standIns();
                fakeCaps.on = true;
                return 400;
            },
            // keyboard only: Tab reaches every control, each has a name for screen readers
            () => {
                const names = [];
                let unnamed = 0;
                for (let i = 0; i < 12; ++i) {
                    key(Qt.Key_Tab);
                    const item = focused();
                    if (!item) { unnamed += 1; continue; }
                    const name = item.Accessible.name || item.Accessible.description;
                    if (!name) unnamed += 1;
                    if (names.indexOf(name) >= 0) break;
                    names.push(name);
                }
                console.log("INFO tab order: " + names.join(" | "));
                check(unnamed === 0, "every control in the tab order has a screen-reader name");
                for (const want of ["Unlock", "Switch user", "Sleep", "Restart", "Shut down", "Password"])
                    check(names.some(n => n.indexOf(want) === 0), "Tab reaches \"" + want + "\"");
                check(names.some(n => n.indexOf("Keyboard layout: English (US)") === 0), "Tab reaches the keyboard layout switch");
                return 200;
            },
            () => {
                layoutButton.forceActiveFocus(Qt.TabFocusReason);
                key(Qt.Key_Return);
                check(fakeKeyboard.index === 1, "Return on the layout switch goes to the next layout");
                return 300;
            },
            () => { shot("focus-" + cfg.variant); return 500; },
            // restart asks first; Escape and Cancel leave everything as it is
            () => { rebootButton.forceActiveFocus(Qt.TabFocusReason); key(Qt.Key_Return); return 400; },
            () => {
                check(ui.confirm === "reboot" && confirmBox.visible, "Restart asks first");
                check(cancelButton.activeFocus, "the question starts on Cancel");
                check(!card.enabled && !powerRow.enabled, "the controls behind the question are switched off");
                shot("confirm-" + cfg.variant);
                key(Qt.Key_Tab);
                check(okButton.activeFocus, "Tab goes to Restart");
                key(Qt.Key_Tab);
                check(cancelButton.activeFocus, "Tab stays inside the question");
                key(Qt.Key_Escape);
                return 500;
            },
            () => {
                check(ui.confirm === "" && fakeSessions.reboots === 0, "Escape closes the question, nothing restarts");
                check(rebootButton.activeFocus, "the keyboard is back on the Restart button");
                shutdownButton.forceActiveFocus(Qt.TabFocusReason); key(Qt.Key_Space); return 400;
            },
            () => {
                check(ui.confirm === "shutdown", "Shut down asks first");
                key(Qt.Key_Tab); key(Qt.Key_Return); return 400;
            },
            () => {
                check(fakeSessions.shutdowns === 1 && fakeSessions.reboots === 0, "confirming shuts down, once");
                field.input.forceActiveFocus();
                // show password
                type("wrong-one");
                return 300;
            },
            () => {
                key(Qt.Key_Tab);
                check(focused() && focused().Accessible.name === "Show password", "Tab from the field reaches \"Show password\"");
                key(Qt.Key_Space);
                check(field.input.echoMode === TextInput.Normal, "\"Show password\" shows the typed text");
                check(focused().Accessible.name === "Hide password", "the button is now called \"Hide password\"");
                return 300;
            },
            () => { shot("show-password-" + cfg.variant); return 400; },
            // wrong password
            () => { field.input.forceActiveFocus(); key(Qt.Key_Return); return 2500; },
            () => {
                check(field.input.echoMode === TextInput.Password, "sending hides the password again");
                check(ui.message.indexOf("Wrong password") === 0, "a wrong password is said clearly (" + ui.message + ")");
                check(errorText.visible, "the message is on screen");
                check(field.text === "", "the field is emptied after a wrong password");
                check(ui.prompt && field.input.activeFocus, "still locked, keyboard in the password field");
                check(!authenticator.unlocked, "the greeter says: not unlocked");
                check(other.fingerprint || other.said === "", "nothing is said about a sign-in method this computer does not have (" + other.said + ")");
                shot("wrong-password-" + cfg.variant);
                return 500;
            },
            () => { type("x"); return 300; },
            () => { check(ui.message === "", "typing again clears the message"); key(Qt.Key_Return); return 2500; },
            () => { type("y"); key(Qt.Key_Return); return 2500; },
            () => {
                check(ui.failures === 3, "three wrong passwords counted");
                check(ui.message.indexOf("Caps Lock") > 0, "after three failures the message points to Caps Lock and the layout");
                // an empty password is sent to PAM like any other: no shortcut
                key(Qt.Key_Return); return 2500;
            },
            () => {
                check(ui.failures === 4 && !authenticator.unlocked, "an empty password does not unlock");
                // idle: back to the lock view, a typed password is dropped
                type("left-behind");
                idle.interval = 400; idle.restart();
                return 2500;
            },
            () => {
                check(!ui.prompt && field.text === "", "left alone, the screen returns to the lock view and forgets what was typed");
                idle.interval = 30000;
                key(Qt.Key_Space); return 800;
            },
        ];
    }
    function attemptsSteps() {
        return [
            () => { type("no"); key(Qt.Key_Return); return 1500; },
            () => {
                // PAM pauses for five seconds and reports the failure only afterwards
                check(ui.failures === 1 && ui.message.indexOf("Wrong password") === 0, "the wrong password is reported at once, not after PAM's pause");
                check(ui.delayLeft >= 3 && ui.inDelay, "PAM's pause is known (" + ui.delayLeft + " s)");
                check(field.text === "" && field.input.activeFocus && field.enabled, "the field is empty and ready for the next try");
                return 300;
            },
            () => { shot("pause-" + cfg.variant); return 400; },
            // typed during the pause: kept, sent when PAM asks again
            () => { type("no2"); key(Qt.Key_Return); return 700; },
            () => {
                check(ui.failures === 1 && ui.queued !== "" && ui.checking, "nothing is sent to PAM during its pause, the password waits");
                return 6000;
            },
            () => {
                check(ui.failures === 2, "the second attempt went through after the pause");
                console.log("INFO note: " + ui.note + " | message: " + ui.message);
                check(ui.note.indexOf("account is locked") >= 0, "PAM's own text about the locked account is shown");
                check(!authenticator.unlocked && ui.prompt, "still locked");
                return 300;
            },
            () => { shot("account-locked-" + cfg.variant); return 6500; },
        ];
    }
    function fingerSteps() {
        return [
            () => { key(Qt.Key_Space); return 3500; },
            () => {
                console.log("INFO other: " + other.said + " types " + authenticator.authenticatorTypes);
                check(other.visible, "the fingerprint line shows");
                check(other.said.indexOf("finger") >= 0 || other.fingerprint, "the reader's prompt is shown");
                shot("fingerprint-" + cfg.variant);
                return 500;
            },
            () => {
                console.log("RESULT " + passed + " passed, " + failed + " failed");
                console.log("STEP finger");     // run.sh now "puts the finger on the reader"
                return 8000;
            },
            () => { check(false, "the fingerprint did not unlock"); return 100; },
        ];
    }
    function noPasswordSteps() {
        return [
            () => { key(Qt.Key_Space); return 2500; },
            () => {
                check(ui.noPassword, "PAM agreed without asking: an account without a password");
                check(ui.prompt && unlockButton.visible && !field.visible, "an Unlock button replaces the password field");
                check(unlockButton.activeFocus, "the Unlock button has the keyboard");
                shot("no-password-" + cfg.variant);
                console.log("RESULT " + passed + " passed, " + failed + " failed");
                key(Qt.Key_Return);
                return 3000;
            },
            () => { check(false, "the Unlock button did not unlock"); return 100; },
        ];
    }

    function finish() {
        console.log("RESULT " + passed + " passed, " + failed + " failed");
        // the way out: the test password. The greeter ends only if PAM agrees.
        if (!ui.prompt) key(Qt.Key_Space);
        field.input.forceActiveFocus();
        Shared.password = "";
        type(cfg.password);
        key(Qt.Key_Return);
    }

    Timer { id: pause; onTriggered: t.runNext() }
    function runNext() {
        if (at >= steps.length) { finish(); return; }
        let wait = 300;
        try {
            const r = steps[at++]();
            if (typeof r === "number") wait = r;
        } catch (e) {
            check(false, "step " + at + " threw: " + e);
        }
        pause.interval = wait;
        pause.start();
    }
    function start() {
        let list = lockViewSteps();
        switch (cfg.scenario) {
        case "main": list = list.concat(mainSteps()); break;
        case "layout": list = list.concat(layoutSteps()); break;
        case "attempts": list = list.concat(attemptsSteps()); break;
        case "finger": list = list.concat(fingerSteps()); break;
        case "nopassword": list = list.concat(noPasswordSteps()); break;
        case "softfail":
            list = list.concat([() => {
                check(sessionsLoader.status === Loader.Error, "the broken part failed to load");
                check(ui.sessions === null, "and is simply missing");
                key(Qt.Key_Space); return 800;
            }, () => { check(ui.prompt && field.input.activeFocus, "the sign-in view works without it"); return 200; }]);
            break;
        }
        steps = list;
        runNext();
    }
    Timer {
        interval: 1200
        running: ui.viewVisible
        onTriggered: t.start()
    }
}
