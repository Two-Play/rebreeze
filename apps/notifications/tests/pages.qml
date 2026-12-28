/*
    Sends notifications to the service over D-Bus, as apps do, and checks
    what the specification asks: the service's name and capabilities, the
    popups shown, an action reaching the app, replacing, closing by the
    app, expiring, the queue when too many come at once, and markup kept
    safe; then what the popups and the notification centre add: the time
    pausing under the pointer, a reply typed into a popup, the popups of
    one app held together, long groups folded, muted apps, quiet hours. With REBREEZE_NOTIFICATIONS_SHOTS=folder it saves pictures of the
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
    function centre() { return Tools.window("notificationCentre"); }
    function toast(id) { return test.find(test.stack().contentItem, "toast-" + id); }
    // the popup in a row of the list (0: the oldest)
    function toastAt(row) { return test.toast(Server.data(Server.index(row, 0), 257)); }
    // the entries of an app the centre shows (not folded away)
    function shownEntries(app) {
        const h = Server.history;
        let n = 0;
        for (let i = 0; i < h.count; ++i) {
            if (h.data(h.index(i, 0), 258) !== app) continue;
            const e = test.find(test.centre().contentItem, "entry-" + h.data(h.index(i, 0), 257));
            if (e && e.visible && e.height > 0) ++n;
        }
        return n;
    }
    function minutesNow() { const t = new Date(); return t.getHours() * 60 + t.getMinutes(); }
    function body(id) {
        for (let i = 0; i < Server.count; ++i) {
            const idx = Server.index(i, 0);
            if (Server.data(idx, 257) === id) return { summary: Server.data(idx, 260), body: Server.data(idx, 261), progress: Server.data(idx, 267), image: Server.data(idx, 264) };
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
                check("capabilities", ["body", "body-markup", "actions", "icon-static", "inline-reply"].every(c => Tools.capabilities().indexOf(c) >= 0), Tools.capabilities());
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
                check("two popups of one app at once, the rest waits", Server.count === 2 && Server.queued === 4, [Server.count, Server.queued]);
                check("the newest says how many wait", test.toastAt(1).more === 4 && test.toastAt(0).more === 0
                      && test.find(test.toastAt(1), "more").visible, [test.toastAt(0).more, test.toastAt(1).more]);
                test.shot("queue");
                for (let i = 0; i < 2; ++i) Tools.close(Server.data(Server.index(0, 0), 257));
                break;
            case 12:
                check("queued ones follow", Server.count === 2 && Server.queued === 2 && test.toastAt(1).more === 2, [Server.count, Server.queued]);
                for (let i = 0; i < 2; ++i) Tools.close(Server.data(Server.index(0, 0), 257));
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
                // plasmashell asks for the name with "replace existing" at every start
                check("keeps the name when another service asks to replace it", !Tools.takeOver() && Tools.serverName() === "ReBreeze Notifications", [Tools.serverName()]);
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
                check("accessible name is the plain title", test.find(c.contentItem, "entry-" + test.ids.mail).Accessible.name === "New mail", test.find(c.contentItem, "entry-" + test.ids.mail).Accessible.name);
                test.find(c.contentItem, "entry-" + test.ids.mail).forceActiveFocus();
                check("cross shows on keyboard focus", test.find(test.find(c.contentItem, "entry-" + test.ids.mail), "close").visible);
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
                // image-data with numbers that do not fit its buffer: no picture, no crash
                // (at most four popups at once, so in two rounds)
                test.ids.bad = [
                    Tools.notifyWithBadImage(8, 8, 0, 8 * 8 * 4),            // stride 0
                    Tools.notifyWithBadImage(8, 8, 8, 8 * 8 * 4),            // stride shorter than a row
                    Tools.notifyWithBadImage(8, 8, 8 * 4, 8 * 4),            // buffer shorter than the rows
                    Tools.notifyWithBadImage(100000, 100000, 400000, 64)];   // huge
                break;
            case 29: {
                const imgs = test.ids.bad.map(id => { const b = test.body(id); return b ? b.image : "missing"; });
                check("image-data with wrong numbers is ignored", test.ids.bad.every(id => id > 0) && imgs.every(i => i === ""), imgs);
                for (const id of test.ids.bad) Tools.close(id);
                test.ids.bad = [
                    Tools.notifyWithBadImage(8, 100000, 1 << 30, 64),        // stride * rows overflows an int
                    Tools.notifyWithBadImage(8, 8, -32, 8 * 8 * 4)];         // negative stride
                test.ids.good = Tools.notifyWithBadImage(8, 8, 8 * 4, 8 * 8 * 4);
                break;
            }
            case 30: {
                const imgs = test.ids.bad.map(id => { const b = test.body(id); return b ? b.image : "missing"; });
                check("image-data with overflowing numbers is ignored", test.ids.bad.every(id => id > 0) && imgs.every(i => i === ""), imgs);
                const g = test.body(test.ids.good);
                check("image-data that fits is kept", g && g.image.indexOf("image://notification/") === 0, g ? g.image : null);
                for (const id of test.ids.bad) Tools.close(id);
                Tools.close(test.ids.good);
                break;
            }
            case 31:
                // markup the sender escaped is text; links only to http, https, mailto
                test.ids.esc = Tools.notify("Test", "dialog-information", "Markup", "&lt;b&gt;not bold&lt;/b&gt; &lt;a href=\"https://x.org\"&gt;y&lt;/a&gt; 1 < 2 & 3", [], {}, 0);
                test.ids.links = Tools.notify("Test", "dialog-information", "Links",
                                              "<a href=\"javascript:alert(1)\">js</a> <a href=\"file:///etc/passwd\">file</a> <a href='mailto:a@b.org'>mail</a> <A HREF=\"HTTP://x.org/?a=1&b=2\">web</A> <a href=\"https://x.org\">open", [], {}, 0);
                break;
            case 32: {
                const e = test.body(test.ids.esc);
                check("escaped markup stays text", e && e.body.indexOf("<b>") < 0 && e.body.indexOf("<a ") < 0 && e.body.indexOf("&lt;b&gt;not bold&lt;/b&gt;") === 0, e ? e.body : null);
                check("loose characters are escaped", e && e.body.indexOf("1 &lt; 2 &amp; 3") > 0, e ? e.body : null);
                const l = test.body(test.ids.links);
                check("links to other schemes are dropped", l && l.body.indexOf("javascript") < 0 && l.body.indexOf("file:") < 0 && l.body.indexOf("js ") === 0, l ? l.body : null);
                check("http, https and mailto links kept, balanced", l && l.body.indexOf("<a href=\"mailto:a@b.org\">mail</a>") > 0
                      && l.body.indexOf("<a href=\"HTTP://x.org/?a=1&amp;b=2\">web</a>") > 0 && l.body.endsWith("<a href=\"https://x.org\">open</a>"), l ? l.body : null);
                Tools.close(test.ids.esc);
                Tools.close(test.ids.links);
                break;
            }
            case 33:
                // pictures and icons: files and icon names only
                test.ids.icon = Tools.notify("Test", "http://example.org/a.png", "Icons", "scheme", [], { "image-path": "qrc:/secret.png" }, 0);
                break;
            case 34: {
                const i = test.body(test.ids.icon);
                check("image-path with another scheme is dropped", i && i.image === "", i ? i.image : null);
                check("app icon with a scheme is dropped", Server.data(Server.index(0, 0), 259) === "" || Server.data(Server.index(0, 0), 259).indexOf("http") < 0, Server.data(Server.index(0, 0), 259));
                Tools.close(test.ids.icon);
                // an update of one in the history pops up again
                test.ids.upd = Tools.notify("Chat", "im-user", "Test User", "first", [], {}, -1);
                break;
            }
            case 35:
                Server.expire(test.ids.upd);
                break;
            case 36:
                check("expired into the history", Server.count === 0 && Server.history.count === 1, [Server.count, Server.history.count]);
                Tools.notify("Chat", "im-user", "Test User", "second", [], {}, -1, test.ids.upd);
                break;
            case 37:
                check("an update of one in the history pops up again", Server.count === 1 && Server.history.count === 0, [Server.count, Server.history.count]);
                Tools.close(test.ids.upd);
                // a group without a name is not "everything"
                test.ids.n1 = Tools.notify("", "im-user", "No app", "x", [], {}, -1);
                test.ids.n2 = Tools.notify("Other", "im-user", "Other app", "y", [], {}, -1);
                break;
            case 38:
                Server.expire(test.ids.n1);
                Server.expire(test.ids.n2);
                break;
            case 39:
                check("two in the history", Server.history.count === 2, Server.history.count);
                Server.clearHistory("");
                break;
            case 40:
                check("clearing the unnamed group keeps the others", Server.history.count === 1 && Server.history.data(Server.history.index(0, 0), 258) === "Other", Server.history.count);
                Server.clearAll();
                // far too many at once: the overflow goes to the history
                for (let i = 1; i <= 16; ++i) Tools.notify("Flood", "mail-unread", "Mail " + i, "x", [], {}, 0);
                break;
            case 41:
                check("the queue is limited, the rest is in the history", Server.count === 2 && Server.queued === 8 && Server.history.count === 6, [Server.count, Server.queued, Server.history.count]);
                Server.hidePopups();
                check("all popups closed at once stay in the history", Server.count === 0 && Server.queued === 0 && Server.history.count === 16, [Server.count, Server.queued, Server.history.count]);
                while (Server.count > 0) Tools.close(Server.data(Server.index(0, 0), 257));
                Server.clearAll();
                break;
            case 42:
                // P-23: what came in while the centre was open counts as seen when it closes
                Server.clearAll();
                Tray.open = true;
                test.ids.late = Tools.notify("Late", "mail-unread", "Late mail", "x", [], {}, -1);
                break;
            case 43:
                // its popup's time is over: it lies in the history, unread (the centre is open)
                Server.expire(test.ids.late);
                break;
            case 44:
                break;
            case 45:
                check("a notification that came in while the centre is open is unread", Server.unread === 1, [Server.unread, Server.history.count, Server.count, Server.queued, Tray.open]);
                Tray.open = false;
                break;
            case 46:
                check("closing the centre marks it as seen", Server.unread === 0 && Tray.iconName === "notifications", [Server.unread, Tray.iconName]);
                while (Server.count > 0) Tools.close(Server.data(Server.index(0, 0), 257));
                Server.clearAll();
                break;
            case 47:
                check("bell closes the centre", !Tray.open && !Tools.window("notificationCentre").visible);
                // ---- the time pauses while the pointer is on the popup ----
                test.ids.timed = Tools.notify("Clock", "chronometer", "Tea is ready", "3 seconds", [], {}, 3000);
                break;
            case 48: {
                const t = test.toast(test.ids.timed);
                check("the time left is shown", t !== null && test.find(t, "countdown").visible && test.find(t, "countdown").width > 0);
                const p = t.mapToItem(s.contentItem, t.width / 2, t.height / 2);
                Tools.hover(s, p.x, p.y);
                break;
            }
            case 49:
                test.ids.left = test.toast(test.ids.timed).remaining;
                check("the pointer is on the popup", test.toast(test.ids.timed).hovered);
                break;
            case 50: case 51: case 52: case 53:
                break;
            case 54: {
                const t = test.toast(test.ids.timed);
                check("the time pauses under the pointer", t !== null && t.remaining === test.ids.left && t.remaining > 0, t ? [t.remaining, test.ids.left] : null);
                Tools.hover(s, 1, 1);
                break;
            }
            case 55: case 56: case 57: case 58:
                break;
            case 59:
                check("and runs on when the pointer leaves", Tools.lastClosed === test.ids.timed && Tools.lastReason === 1 && Server.count === 0, [Tools.lastClosed, Tools.lastReason]);
                // ---- a reply typed into the popup (KDE's inline reply) ----
                test.ids.talk = Tools.notify("Chat", "im-user", "Test User", "Lunch at 12?", ["default", "Open", "inline-reply", "Answer"],
                                             { "x-kde-reply-placeholder-text": "Reply to <b>Test User</b>" }, 0);
                break;
            case 60: {
                const t = test.toast(test.ids.talk);
                const button = test.find(t, "replyButton");
                check("a popup that takes a reply has a button for it", t.canReply && button.visible && button.text === "Answer", button.text);
                check("no keyboard for the popups before", s.replyingId === 0);
                button.clicked();
                break;
            }
            case 61: {
                const t = test.toast(test.ids.talk);
                const field = test.find(t, "replyField");
                check("the reply field opens in place of the buttons", t.replying && test.find(t, "replyRow").visible && !test.find(t, "replyButton").visible);
                check("the popups take the keyboard while replying", s.replyingId === test.ids.talk, s.replyingId);
                check("the app's hint is shown as plain text", field.placeholderText === "Reply to <b>Test User</b>", field.placeholderText);
                t.sendReply();
                check("an empty reply is not sent", Tools.lastReplyId === 0 && Server.count === 1, Tools.lastReplyId);
                field.text = "On my way";
                test.shot("reply");
                test.find(t, "replySend").clicked();
                break;
            }
            case 62:
                check("the reply reaches the app", Tools.lastReplyId === test.ids.talk && Tools.lastReply === "On my way", [Tools.lastReplyId, Tools.lastReply]);
                check("and the popup closes", Tools.lastClosed === test.ids.talk && Tools.lastReason === 2 && Server.count === 0 && s.replyingId === 0, [Tools.lastClosed, s.replyingId]);
                // ---- the popups of one app keep together ----
                for (let i = 1; i <= 5; ++i) Tools.notify("Mail", "mail-unread", "New mail " + i, "From Test User", ["default", "Open"], {}, 0);
                test.ids.urgent = Tools.notify("Mail", "mail-unread", "Mailbox full", "No more mail can be received", [], { urgency: 2 }, 0);
                test.ids.file = Tools.notify("Files", "system-file-manager", "Copied 3 files", "to Test folder", [], {}, 0);
                break;
            case 63: {
                check("other apps and critical ones are not held back", Server.count === 4 && Server.queued === 3
                      && test.toast(test.ids.urgent) !== null && test.toast(test.ids.file) !== null, [Server.count, Server.queued]);
                let withMore = 0, more = 0;
                for (let i = 0; i < Server.count; ++i) {
                    if (test.toastAt(i).more > 0) { ++withMore; more += test.toastAt(i).more; }
                }
                check("one popup of the app counts the waiting ones", withMore === 1 && more === 3 && test.toast(test.ids.urgent).more === 3, [withMore, more]);
                const all = test.find(s.contentItem, "closeAll");
                check("a bar closes all at once", all.visible && all.text.indexOf("7") >= 0, all.text);
                test.shot("grouped");
                test.find(test.toast(test.ids.urgent), "more").clicked();
                break;
            }
            case 64: {
                const c = test.centre();
                check("the count opens the centre with all of the app", Tray.open && c.visible && Server.count === 1 && Server.queued === 0
                      && Server.history.groupSize("Mail") === 6, [Tray.open, Server.count, Server.queued, Server.history.groupSize("Mail")]);
                check("the bar hides with a single popup", !test.find(s.contentItem, "closeAll").visible);
                break;
            }
            case 65: {
                const c = test.centre();
                check("a long group shows its three newest", test.shownEntries("Mail") === 3, test.shownEntries("Mail"));
                const fold = test.find(c.contentItem, "fold-Mail");
                const hl = test.find(c.contentItem, "history");
                check("the centre is as high as its content", hl.contentHeight <= hl.height + 1 && hl.contentHeight > hl.height - 40, [hl.contentHeight, hl.height]);
                check("and says how many more there are", fold !== null && fold.visible && fold.text.indexOf("3") >= 0, fold ? fold.text : null);
                check("the group's size is shown", test.find(test.find(c.contentItem, "group-Mail"), "count").text === "6");
                test.shot("folded");
                fold.clicked();
                break;
            }
            case 66: {
                const c = test.centre();
                check("opened, the group shows all", test.shownEntries("Mail") === 6, test.shownEntries("Mail"));
                // ---- muting an app ----
                test.find(c.contentItem, "mute-Mail").clicked();
                break;
            }
            case 67:
                check("the app is muted", Server.isMuted("Mail") && Server.mutedApps.length === 1, Server.mutedApps);
                Tools.notify("Mail", "mail-unread", "Muted mail", "No popup for this one", [], {}, -1);
                Tools.notify("Mail", "mail-unread", "Muted and urgent", "No popup either", [], { urgency: 2 }, -1);
                break;
            case 68: {
                const c = test.centre();
                check("a muted app does not pop up", Server.count === 1 && Server.queued === 0 && Server.history.groupSize("Mail") === 8,
                      [Server.count, Server.history.groupSize("Mail")]);
                check("and leaves nothing unread", Server.unread === 0 && Tray.iconName === "notifications", [Server.unread, Tray.iconName]);
                check("its group says so", test.find(c.contentItem, "mute-Mail").on === true);
                test.find(c.contentItem, "settingsButton").clicked();
                break;
            }
            case 69: {
                const c = test.centre();
                const app = test.find(c.contentItem, "app-Mail");
                check("the settings open in the centre", c.page === "settings" && test.find(c.contentItem, "settings").visible && !test.find(c.contentItem, "history").visible
                      && test.find(c.contentItem, "back").visible, c.page);
                check("they list the apps, the muted one switched off", app !== null && app.isOn === false && test.find(c.contentItem, "app-Files") === null
                      && test.find(c.contentItem, "noApps").visible === false, app ? app.isOn : null);
                const sp = test.find(c.contentItem, "settings");
                check("the settings fit without scrolling", sp.contentHeight <= sp.height + 1, [sp.contentHeight, sp.height, c.height]);
                test.shot("settings");
                app.switched(true);
                break;
            }
            case 70: {
                const c = test.centre();
                check("switched on again there", !Server.isMuted("Mail") && Server.mutedApps.length === 0 && test.find(c.contentItem, "app-Mail").isOn, Server.mutedApps);
                // ---- quiet hours: around now ----
                check("no quiet hours by default", !Server.scheduleEnabled && !Server.scheduledQuiet && !test.find(c.contentItem, "quietFrom").visible);
                Server.scheduleFrom = (test.minutesNow() + 1440 - 5) % 1440;
                Server.scheduleTo = (test.minutesNow() + 5) % 1440;
                test.find(c.contentItem, "quietHours").switched(true);
                break;
            }
            case 71: {
                const c = test.centre();
                check("quiet hours that include now make it quiet", Server.scheduleEnabled && Server.scheduledQuiet && Server.quiet && !Server.doNotDisturb
                      && Tray.iconName === "notifications-disabled", [Server.scheduleEnabled, Server.scheduledQuiet, Tray.iconName]);
                check("the centre and the bell say until when", c.quietText.indexOf(c.clockOf(Server.scheduleTo)) >= 0 && test.find(c.contentItem, "quietNote").visible
                      && Tray.toolTip.indexOf(c.clockOf(Server.scheduleTo)) >= 0, [c.quietText, Tray.toolTip]);
                check("the times can be picked", test.find(c.contentItem, "quietFrom").visible && test.find(c.contentItem, "quietTo").visible
                      && test.find(c.contentItem, "quietFrom").value === Server.scheduleFrom);
                test.ids.hushed = Tools.notify("Files", "system-file-manager", "Quiet file", "Arrived in the quiet hours", [], {}, -1);
                test.shot("quiet-hours");
                break;
            }
            case 72: {
                const c = test.centre();
                check("nothing pops up in the quiet hours", test.toast(test.ids.hushed) === null
                      && Server.history.groupSize("Files") === 1, Server.history.groupSize("Files"));
                // hours that do not include now
                Server.scheduleFrom = (test.minutesNow() + 120) % 1440;
                Server.scheduleTo = (test.minutesNow() + 180) % 1440;
                break;
            }
            case 73: {
                const c = test.centre();
                check("outside the quiet hours it is not quiet", Server.scheduleEnabled && !Server.scheduledQuiet && !Server.quiet, [Server.scheduledQuiet, Server.quiet]);
                test.find(c.contentItem, "quietHours").switched(false);
                // ---- do not disturb for a while ----
                test.find(c.contentItem, "dndHour").clicked();
                break;
            }
            case 74: {
                const c = test.centre();
                const minutes = (Server.doNotDisturbUntil - new Date()) / 60000;
                check("do not disturb for an hour ends by itself", Server.doNotDisturb && minutes > 58 && minutes < 61, minutes);
                check("the centre says until when", c.quietText.indexOf(c.clock(Server.doNotDisturbUntil)) >= 0
                      && test.find(c.contentItem, "dndSwitch").isOn, c.quietText);
                test.find(c.contentItem, "dndSwitch").switched(false);
                break;
            }
            case 75: {
                const c = test.centre();
                check("switched off in the settings", !Server.doNotDisturb && !Server.quiet && c.quietText === "", c.quietText);
                test.find(c.contentItem, "back").clicked();
                break;
            }
            case 76: {
                const c = test.centre();
                check("back to the notifications", c.page === "" && test.find(c.contentItem, "history").visible && !test.find(c.contentItem, "settings").visible);
                while (Server.count > 0) Tools.close(Server.data(Server.index(0, 0), 257));
                Server.clearAll();
                break;
            }
            case 77: {
                const c = test.centre();
                check("the empty centre says what it is for", test.find(c.contentItem, "empty").visible && test.find(c.contentItem, "emptyHint").text !== "");
                Tray.open = false;
                // ---- a job that is done ----
                test.ids.job = Tools.notify("Backup", "drive-removable-media", "Backing up", "Test folder", [], { value: 100 }, 0);
                break;
            }
            case 78:
                check("a finished job says so", test.find(test.toast(test.ids.job), "percent").text !== "" && test.find(test.toast(test.ids.job), "percent").text.indexOf("100") < 0, test.find(test.toast(test.ids.job), "percent").text);
                Tools.close(test.ids.job);
                break;
            case 79:
                check("nothing left at the end", Server.count === 0 && Server.queued === 0 && Server.history.count === 0 && !Tray.open,
                      [Server.count, Server.queued, Server.history.count]);
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
    }
}
