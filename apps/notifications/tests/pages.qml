/*
    Sends notifications to the service over D-Bus, as apps do, and checks
    what the specification asks: the service's name and capabilities, the
    popups shown, an action reaching the app, replacing, closing by the
    app, expiring, the queue when too many come at once, and markup kept
    safe. With REBREEZE_NOTIFICATIONS_SHOTS=folder it saves pictures of the
    popups. Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Notifications

QtObject {
    id: test
    property int failed: 0
    property int passed: 0
    property int step: 0
    property var ids: ({})

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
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
        // the delegates of a ListView live in its contentItem
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name);
        return null;
    }
    function stack() { return Tools.window("notificationStack"); }
    function body(id) {
        for (let i = 0; i < Server.count; ++i) {
            const idx = Server.index(i, 0);
            if (Server.data(idx, 257) === id) return { summary: Server.data(idx, 260), body: Server.data(idx, 261), progress: Server.data(idx, 267) };
        }
        return null;
    }

    property Timer timer: Timer {
        interval: 900
        repeat: true
        running: true
        // a D-Bus call waits with the event loop running: the next tick must
        // not start while a step is still sending
        property bool busy: false
        onTriggered: {
            if (busy) return;
            busy = true;
            try { test.run(); } finally { busy = false; }
        }
    }
    function run() {
            const s = test.stack();
            switch (test.step++) {
            case 0:
                check("service registered", Server.registered);
                check("server information", Tools.serverName() === "ReBreeze Notifications", Tools.serverName());
                check("capabilities", ["body", "body-markup", "actions", "icon-static"].every(c => Tools.capabilities().indexOf(c) >= 0), Tools.capabilities());
                check("no popup without notifications", s !== null && !s.visible);
                test.ids.files = Tools.notify("Files", "system-file-manager", "Copied 12 files", "to <b>Test folder</b>",
                                              ["default", "Open", "open", "Open folder"], {}, 0);
                break;
            case 1:
                check("notification gets an id", test.ids.files > 0, test.ids.files);
                check("popup shown", Server.count === 1 && s.visible && test.find(s.contentItem, "toast-" + test.ids.files) !== null, Server.count);
                test.shot("one");
                test.ids.message = Tools.notifyWithImage("Messages", "Test User", "Are we still meeting at 3?\nI booked the small room.", "#4fb3d9", "#1d4e89");
                test.ids.update = Tools.notify("Updates", "system-software-update", "Updates ready",
                                               "5 updates can be installed. The computer restarts afterwards.",
                                               ["install", "Restart and install", "later", "Later"], { urgency: 2 }, -1);
                test.ids.backup = Tools.notify("Backup", "drive-removable-media", "Backing up", "Test folder › Pictures", [], { value: 40 }, 0);
                break;
            case 2: {
                check("four popups", Server.count === 4, [Server.count, Server.queued, Tools.lastClosed, Tools.lastReason]);
                const toast = test.find(s.contentItem, "toast-" + test.ids.message);
                check("a picture as image-data", toast !== null && toast.image.indexOf("image://notification/") === 0, toast ? toast.image : null);
                check("critical stays", test.find(s.contentItem, "toast-" + test.ids.update).timeout === 0);
                check("newest at the bottom", test.find(s.contentItem, "toast-" + test.ids.backup).y > test.find(s.contentItem, "toast-" + test.ids.files).y);
                test.shot("four");
                // an action button, as a click would
                test.find(test.find(s.contentItem, "toast-" + test.ids.update), "action-install").clicked();
                break;
            }
            case 3:
                check("action reaches the app", Tools.lastAction === "install" && Tools.lastActionId === test.ids.update, [Tools.lastAction, Tools.lastActionId]);
                check("closed after the action", Tools.lastClosed === test.ids.update && Tools.lastReason === 2 && Server.count === 3, [Tools.lastClosed, Tools.lastReason]);
                // replace: the same id, the new progress
                check("replace keeps the id", Tools.notify("Backup", "drive-removable-media", "Backing up", "Test folder › Music", [], { value: 90 }, 0, test.ids.backup) === test.ids.backup);
                break;
            case 4: {
                const b = test.body(test.ids.backup);
                check("replaced in place", Server.count === 3 && b && b.progress === 90 && b.body.indexOf("Music") > 0, b);
                test.shot("replaced");
                Tools.close(test.ids.backup);
                break;
            }
            case 5:
                check("closed by the app", Tools.lastClosed === test.ids.backup && Tools.lastReason === 3 && Server.count === 2, [Tools.lastClosed, Tools.lastReason, Server.count]);
                test.find(test.find(s.contentItem, "toast-" + test.ids.files), "close").clicked();
                break;
            case 6:
                check("dismissed by the user", Tools.lastClosed === test.ids.files && Tools.lastReason === 2, [Tools.lastClosed, Tools.lastReason]);
                // markup kept safe
                test.ids.markup = Tools.notify("Test", "dialog-information", "<i>Title</i> & more",
                                               "<script>alert(1)</script> <b>bold</b> <a href=\"https://example.org\">link</a> <img src=\"x\" alt=\"pic\"/>", [], {}, 0);
                break;
            case 7: {
                const b = test.body(test.ids.markup);
                check("unknown tags shown as text", b && b.body.indexOf("&lt;script&gt;") >= 0 && b.body.indexOf("<script>") < 0, b ? b.body : null);
                check("allowed tags kept", b && b.body.indexOf("<b>bold</b>") >= 0 && b.body.indexOf("<a href=\"https://example.org\">") >= 0, b ? b.body : null);
                check("title is plain text", b && b.summary === "&lt;i&gt;Title&lt;/i&gt; &amp; more", b ? b.summary : null);
                Tools.close(test.ids.markup);
                Tools.close(test.ids.message);
                // expiring: a short time of its own
                test.ids.short = Tools.notify("Clock", "chronometer", "Timer done", "2 seconds are over", [], {}, 2000);
                break;
            }
            case 8: case 9:
                break;
            case 10:
                check("expires", Tools.lastClosed === test.ids.short && Tools.lastReason === 1 && Server.count === 0, [Tools.lastClosed, Tools.lastReason, Server.count]);
                // more than fit at once
                for (let i = 1; i <= 6; ++i) Tools.notify("Mail", "mail-unread", "New mail " + i, "From Test User", [], {}, 0);
                break;
            case 11:
                check("at most four at once", Server.count === 4 && Server.queued === 2, [Server.count, Server.queued]);
                test.shot("queue");
                for (let i = 0; i < 2; ++i) Tools.close(Server.data(Server.index(0, 0), 257));
                break;
            case 12:
                check("queued ones follow", Server.count === 4 && Server.queued === 0, [Server.count, Server.queued]);
                while (Server.count > 0) Tools.close(Server.data(Server.index(0, 0), 257));
                break;
            case 13:
                check("popup hides when empty", Server.count === 0 && !s.visible, [Server.count, s.visible]);
                // another service holds the name without allowing a
                // takeover, as Plasma does: --replace waits in the queue
                Server.releaseName();
                check("other service holds the name", Tools.occupy());
                check("replace waits for the name", Server.registerOn(true) && Server.waiting && !Server.registered, [Server.waiting, Server.registered]);
                break;
            case 14:
                Tools.vacate();
                break;
            case 15:
                check("gets the name when it is free", Server.registered && !Server.waiting && Tools.serverName() === "ReBreeze Notifications", [Server.registered, Server.waiting]);
                // ---- the history: popups whose time is over stay there ----
                check("bell without notifications", Tray.iconName === "notifications" && Server.history.count === 0, [Tray.iconName, Server.history.count]);
                test.ids.chat = Tools.notify("Chat", "im-user", "Test User", "Lunch at 12?", ["default", "Open", "reply", "Reply"], {}, -1);
                test.ids.mail = Tools.notify("Mail", "mail-unread", "New mail", "Invoice for the test order", ["default", "Open"], {}, -1);
                test.ids.chat2 = Tools.notify("Chat", "im-user", "Test User", "I booked a table.", ["default", "Open"], {}, -1);
                test.ids.gone = Tools.notify("Clock", "chronometer", "Tick", "transient", [], { transient: true }, -1);
                break;
            case 16:
                for (const k of ["chat", "mail", "chat2", "gone"]) Server.expire(test.ids[k]);
                break;
            case 17: {
                const h = Server.history;
                check("expired popups go into the history", h.count === 3 && Server.count === 0, [h.count, Server.count]);
                check("transient ones are closed", Tools.lastClosed === test.ids.gone && Tools.lastReason === 1, [Tools.lastClosed, Tools.lastReason]);
                const apps = [0, 1, 2].map(i => h.data(h.index(i, 0), 258));
                check("grouped by app, newest app on top", apps.join() === "Chat,Chat,Mail" && h.data(h.index(0, 0), 257) === test.ids.chat2, apps);
                check("unread counted, bell with a dot", Server.unread === 3 && Tray.iconName === "notifications-new", [Server.unread, Tray.iconName]);
                check("tooltip says how many", Tray.toolTip.indexOf("3") >= 0, Tray.toolTip);
                Tray.activate();
                break;
            }
            case 18: {
                const c = Tools.window("notificationCentre");
                check("bell opens the centre", c !== null && c.visible && Tray.open, c ? c.visible : null);
                check("opening marks all as seen", Server.unread === 0 && Tray.iconName === "notifications", [Server.unread, Tray.iconName]);
                check("centre lists them", test.find(c.contentItem, "entry-" + test.ids.mail) !== null && test.find(c.contentItem, "entry-" + test.ids.chat2) !== null);
                test.shot("centre");
                test.find(c.contentItem, "entry-" + test.ids.chat2).clicked();
                break;
            }
            case 19:
                check("click runs the default action", Tools.lastAction === "default" && Tools.lastActionId === test.ids.chat2, [Tools.lastAction, Tools.lastActionId]);
                check("and closes it", Tools.lastClosed === test.ids.chat2 && Tools.lastReason === 2 && Server.history.count === 2, [Tools.lastClosed, Server.history.count]);
                // an update of one in the history: changed there, no popup
                Tools.notify("Mail", "mail-unread", "New mail", "Invoice for the test order (2 attachments)", ["default", "Open"], { value: 50 }, -1, test.ids.mail);
                break;
            case 20: {
                const h = Server.history;
                const row = [0, 1].find(i => h.data(h.index(i, 0), 257) === test.ids.mail);
                check("replaced in the history, no popup", Server.count === 0 && h.count === 2 && h.data(h.index(row, 0), 267) === 50, [Server.count, h.count]);
                // ---- do not disturb ----
                Server.doNotDisturb = true;
                break;
            }
            case 21:
                check("do not disturb on", Server.quiet && Tray.iconName === "notifications-disabled", [Server.quiet, Tray.iconName]);
                test.ids.quiet = Tools.notify("Mail", "mail-unread", "Quiet mail", "Read it later", [], {}, -1);
                test.ids.loud = Tools.notify("Updates", "system-software-update", "Battery low", "Plug in the test laptop", [], { urgency: 2 }, -1);
                break;
            case 22:
                check("quiet: straight into the history", Server.history.count === 3 && test.find(test.stack().contentItem, "toast-" + test.ids.quiet) === null, Server.history.count);
                check("critical ones still pop up", Server.count === 1 && test.find(test.stack().contentItem, "toast-" + test.ids.loud) !== null, Server.count);
                test.shot("dnd");
                Tools.close(test.ids.loud);
                Server.doNotDisturb = false;
                break;
            case 23:
                check("do not disturb off", !Server.quiet && Tray.iconName !== "notifications-disabled", Tray.iconName);
                // an app asks for quiet (a video in full screen)
                test.ids.cookie = Tools.inhibit("org.kde.test.player", "Watching a video");
                break;
            case 24:
                check("an app can ask for quiet", test.ids.cookie > 0 && Server.inhibitedByApps && Server.quiet, [test.ids.cookie, Server.inhibitedByApps]);
                Tools.uninhibit(test.ids.cookie);
                break;
            case 25: {
                check("and end it", !Server.inhibitedByApps && !Server.quiet);
                const c = Tools.window("notificationCentre");
                test.find(c.contentItem, "clearGroup-Mail").clicked();
                break;
            }
            case 26: {
                check("clear one app's group", Server.history.count === 1 && Server.history.data(Server.history.index(0, 0), 258) === "Chat", Server.history.count);
                const c = Tools.window("notificationCentre");
                test.find(c.contentItem, "clearAll").clicked();
                break;
            }
            case 27: {
                const c = Tools.window("notificationCentre");
                check("clear all", Server.history.count === 0 && Tools.lastClosed === test.ids.chat && Tools.lastReason === 2, [Server.history.count, Tools.lastClosed]);
                check("empty centre says so", test.find(c.contentItem, "empty").visible);
                test.shot("empty");
                Tray.activate();
                break;
            }
            case 28:
                check("bell closes the centre", !Tray.open && !Tools.window("notificationCentre").visible);
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
    }
}
