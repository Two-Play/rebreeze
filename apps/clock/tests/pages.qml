/*
    Opens the clock window on a test clock (Monday, 7 December 2026,
    06:00 in Berlin) and uses it like a person: alarms added, ringing
    (notification, ring window, sound), snoozed and dismissed, also
    during do not disturb, and missed while the computer was off; several
    timers ending, a mini window; the stopwatch's laps and the copy; the
    world clock's search and differences; a focus session; the settings
    and the own title bar. The clock only moves when the test moves it.
    With REBREEZE_CLOCK_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    readonly property int minute: 60000
    property var ids: ({})

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name, window) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(window || win, testOutput + "/" + name + ".png"));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const f = find(kids[i], name);
            if (f) return f;
        }
        // the content of popups (dialogs) and their header and footer
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) {
            const f = find(item.contentItem, name);
            if (f) return f;
        }
        return null;
    }
    function page() { return win.pageLoader.item; }
    function lastSent(kind) {
        const s = win.ringer.sent.filter(n => kind === undefined || n.kind === kind);
        return s.length > 0 ? s[s.length - 1] : null;
    }
    function count(kind) { return win.ringer.sent.filter(n => n.kind === kind).length; }
    function tr(en, de) { return german ? de : en; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    readonly property var steps: [
        // ---- alarms ------------------------------------------------------------------
        function () {
            check("test clock", Clock.fake && Clock.zoneId === "Europe/Berlin" && Config.format(Clock.nowMs, "yyyy-MM-dd HH:mm") === "2026-12-07 06:00",
                  Config.format(Clock.nowMs, "yyyy-MM-dd HH:mm"));
            check("starts with the alarms", win.page === "alarms" && page().objectName === "alarmsPage", win.page);
            check("no sound", System.muted && System.playing === "");
            check("24 hours from the language", Config.use24 === (german ? true : false), Config.use24);
            const glass = win.windowGlass;
            check("window glass layer under the window", glass && glass.z < 0);
            if (TestTools.env("REBREEZE_TEST_GLASS") !== "off")
                check("glass on", Native.Glass.active && Native.Glass.blurActive, [Native.Glass.active, Native.Glass.blurActive]);
            check("all pages in the navigation", ["alarms", "timer", "stopwatch", "world", "focus", "settings"].every(p => test.find(win.sidebar, "nav-" + p)));
            if (german) check("German navigation", test.find(win.sidebar, "nav-alarms").text === "Wecker", test.find(win.sidebar, "nav-alarms").text);
            test.shot("alarms-empty");
            test.find(page(), "addAlarm").clicked();
        },
        function () {
            const d = page().dialog;
            check("new alarm dialog", d.visible && d.alarmId === "", [d.visible, d.opened, d.alarmId]);
            d.picker.hour = 6;
            d.picker.minute = 30;
            d.nameField.text = "Wake up";
            // weekdays, clicked one by one
            for (const day of [1, 2, 4, 8, 16]) test.find(d, "day-" + day).toggle(), test.find(d, "day-" + day).toggled();
            d.snooze = 5;
            check("weekdays chosen", d.days === 31, d.days);
            check("preview", test.find(d, "preview").text.indexOf(tr("in 30 min", "in 30 Min.")) > 0, test.find(d, "preview").text);
            test.shot("alarm-dialog");
            d.accept();
        },
        function () {
            check("alarm added", Alarms.count === 1);
            const card = test.find(page(), "alarm-" + Alarms.data(Alarms.index(0, 0), 257));
            test.ids.wake = Alarms.data(Alarms.index(0, 0), 257);
            check("rings in", card && test.find(card, "when").text === tr("Rings in 30 min", "Klingelt in 30 Min."), card ? test.find(card, "when").text : "");
            check("time shown", card && test.find(card, "time").text === (Config.use24 ? "06:30" : "6:30 AM"), card ? test.find(card, "time").text : "");
            check("next in the sidebar", test.find(win.sidebar, "nextAlarm").visible);
            test.ids.gym = Alarms.add(7, 45, "Gym", 127, "", 10);
            test.ids.bins = Alarms.add(21, 0, "Bins out", 0, "", 0);
            Alarms.setEnabled(test.ids.bins, false);
        },
        function () {
            const bins = test.find(page(), "alarm-" + test.ids.bins);
            check("turned off", bins && test.find(bins, "when").text === tr("Off", "Aus"), bins ? test.find(bins, "when").text : "");
            test.shot("alarms");
            // the edit dialog of the first
            page().dialog.openEdit(test.ids.wake);
        },
        function () {
            const d = page().dialog;
            check("edit dialog", d.visible && d.nameField.text === "Wake up" && d.days === 31 && d.snooze === 5, [d.nameField.text, d.days, d.snooze]);
            check("delete only when editing", test.find(d, "deleteButton").visible);
            check("delete asks first", !d.confirmDelete && test.find(d, "deleteButton").text === tr("Delete alarm", "Wecker löschen"), test.find(d, "deleteButton").text);
            test.find(d, "deleteButton").clicked();
            check("first click only asks", d.confirmDelete && Alarms.count === 3 && d.visible, [d.confirmDelete, Alarms.count]);
            test.shot("alarm-edit");
            d.reject();
            Clock.advance(30 * test.minute);
        },
        function () {
            check("rings at 06:30", Alarms.ringing.length === 1 && Alarms.isRinging(test.ids.wake));
            const n = test.lastSent("alarm");
            check("notification: critical, Snooze and Dismiss", n && n.urgency === 2 && n.actions.indexOf("snooze") >= 0 && n.actions.indexOf("dismiss") >= 0 && n.summary === "Wake up", n);
            check("ring window", win.ringer.ringWindow.visible);
            const ringCard = test.find(page(), "alarm-" + test.ids.wake);
            check("ringing: Stop and Snooze on the card", ringCard && test.find(ringCard, "stopRinging").visible && test.find(ringCard, "snoozeNow").visible);
            check("sound plays", System.playing !== "" && System.playing.indexOf("alarm-clock-elapsed") >= 0, System.playing);
            test.shot("ring-window", win.ringer.ringWindow);
            // Snooze on the notification
            System.invokeAction(n.id, "snooze");
        },
        function () {
            check("snoozed", Alarms.ringing.length === 0 && !win.ringer.ringWindow.visible && System.playing === "");
            const card = test.find(page(), "alarm-" + test.ids.wake);
            check("snoozed until", card && test.find(card, "when").text === tr("Snoozed until ", "Schlummern bis ") + (Config.use24 ? "06:35" : "6:35 AM"),
                  card ? test.find(card, "when").text : "");
            check("snoozed: Cancel snooze on the card", test.find(card, "cancelSnooze").visible && !test.find(card, "stopRinging").visible);
            test.shot("alarm-snoozed");
            Clock.advance(5 * test.minute);
        },
        function () {
            check("rings again after the snooze", Alarms.isRinging(test.ids.wake) && win.ringer.ringWindow.visible);
            check("a second notification", test.count("alarm") === 2);
            test.find(win.ringer.ringWindow.contentItem, "dismissButton").clicked();
        },
        function () {
            check("dismissed in the ring window", Alarms.ringing.length === 0 && !win.ringer.ringWindow.visible && System.playing === "");
            check("next: tomorrow", Config.format(Alarms.get(test.ids.wake).next, "ddd HH:mm") === Config.format(Clock.nowMs + 86400000, "ddd") + " 06:30",
                  Config.format(Alarms.get(test.ids.wake).next, "ddd HH:mm"));
            // do not disturb, as Plasma writes it
            TestTools.writeConfig("plasmanotifyrc", "DoNotDisturb", "Until", "2027,1,1,0,0,0");
            Clock.advance(1000);
        },
        function () {
            check("do not disturb read", System.doNotDisturb);
            check("do not disturb notice", test.find(page(), "dndNotice").visible);
            test.shot("alarms-dnd");
            // the gym alarm at 07:45 rings all the same
            Clock.setNow("2026-12-07T07:45");
        },
        function () {
            check("alarm rings during do not disturb", Alarms.isRinging(test.ids.gym) && System.playing !== "" && test.lastSent("alarm").urgency === 2);
            Alarms.dismiss(test.ids.gym);
            check("once alarm off stays quiet", !Alarms.get(test.ids.bins).active);
            win.openPage("timer");
        },
        // ---- timers --------------------------------------------------------------------
        function () {
            check("timer page", page().objectName === "timerPage");
            test.shot("timer-empty");
            test.find(page(), "preset-1").clicked();
            test.find(page(), "preset-3").clicked();
            page().dialog.openNew();
        },
        function () {
            const d = page().dialog;
            d.setLength(2 * test.minute);
            d.nameField.text = "Tea";
            test.shot("timer-dialog");
            d.accept();
        },
        function () {
            check("three timers running", Timers.count === 3 && Timers.runningCount === 3, [Timers.count, Timers.runningCount]);
            test.ids.t1 = Timers.data(Timers.index(0, 0), 257);
            test.ids.t3 = Timers.data(Timers.index(1, 0), 257);
            test.ids.tea = Timers.data(Timers.index(2, 0), 257);
            check("named by length", Timers.get(test.ids.t1).name === tr("1 min", "1 Min."), Timers.get(test.ids.t1).name);
            Clock.advance(30000);
        },
        function () {
            const card = test.find(page(), "timer-" + test.ids.t3);
            check("time left", card && test.find(card, "remaining").text === "2:30", card ? test.find(card, "remaining").text : "");
            test.shot("timers-running");
            Clock.advance(30000);
        },
        function () {
            check("the first timer ends", Timers.get(test.ids.t1).timerState === 3 && Timers.ringingCount === 1);
            const n = test.lastSent("timer");
            check("timer notification, quiet during do not disturb", n && n.urgency === 1 && n.actions.indexOf("restart") >= 0 && System.playing === "", [n, System.playing]);
            TestTools.writeConfig("plasmanotifyrc", "DoNotDisturb", "Until", "");
            Clock.advance(1000);
        },
        function () {
            check("do not disturb off", !System.doNotDisturb);
            check("timer sound without do not disturb", System.playing !== "", System.playing);
            test.shot("timer-ringing");
            Clock.advance(60000);
        },
        function () {
            check("the tea ends too", Timers.ringingCount === 2 && test.count("timer") === 2, [Timers.ringingCount, test.count("timer")]);
            // Stop on one notification, Restart on the other
            const notes = win.ringer.sent.filter(n => n.kind === "timer");
            System.invokeAction(notes[0].id, "stop");
            System.invokeAction(notes[1].id, "restart");
            Timers.addMinute(test.ids.t3);
        },
        function () {
            check("stopped and restarted", Timers.get(test.ids.t1).timerState === 0 && Timers.get(test.ids.tea).timerState === 1 && Timers.ringingCount === 0,
                  [Timers.get(test.ids.t1).timerState, Timers.get(test.ids.tea).timerState]);
            check("quiet again", System.playing === "");
            check("a minute more", Timers.get(test.ids.t3).remaining === 119000, Timers.get(test.ids.t3).remaining);
            test.find(test.find(page(), "timer-" + test.ids.t3), "miniButton").clicked();
        },
        function () {
            check("mini window", win.ringer.miniWindows.count === 1);
            const mini = win.ringer.miniWindows.objectAt(0);
            check("mini window on top", mini && (mini.flags & Qt.WindowStaysOnTopHint) && test.find(mini.contentItem, "miniTime").text === "1:59",
                  mini ? test.find(mini.contentItem, "miniTime").text : "");
            test.shot("mini-timer", mini);
            mini.closeRequested();
            Clock.advance(120000);
        },
        function () {
            check("mini window closed", win.ringer.miniWindows.count === 0);
            check("both left end at once", Timers.ringingCount === 2, Timers.ringingCount);
            for (const id of [test.ids.t3, test.ids.tea]) Timers.reset(id);
            win.openPage("stopwatch");
        },
        // ---- stopwatch -----------------------------------------------------------------
        function () {
            check("stopwatch page", page().objectName === "stopwatchPage");
            test.find(page(), "startButton").clicked();
            Clock.advance(10000);
            test.find(page(), "lapButton").clicked();
            Clock.advance(12500);
            Stopwatch.lap();
            Clock.advance(9750);
            TestTools.press(win, Qt.Key_L, 0, "l");
            Clock.advance(1230);
            TestTools.press(win, Qt.Key_Space, 0, " ");
        },
        function () {
            check("stopped by Space", !Stopwatch.running);
            const sep = Qt.locale().decimalPoint;
            check("hundredths", test.find(page(), "elapsed").text === "00:33" + sep + "48", test.find(page(), "elapsed").text);
            check("three laps", Stopwatch.lapCount === 3 && page().lapList.count === 3);
            const laps = Stopwatch.laps;
            check("best and worst", laps[0].best && laps[1].worst && !laps[2].best && !laps[2].worst);
            test.find(page(), "copyLaps").clicked();
            check("laps copied", System.clipboard() === Stopwatch.lapsText() && System.clipboard().split("\n").length === 5, System.clipboard());
            test.shot("stopwatch");
            win.openPage("world");
        },
        // ---- world clock ---------------------------------------------------------------
        function () {
            check("world page", page().objectName === "worldPage");
            test.shot("world-empty");
            page().dialog.openSearch();
            page().dialog.field.text = "new y";
        },
        function () {
            const d = page().dialog;
            check("search", d.found.length > 0 && d.found[0].zoneId === "America/New_York", d.found.length > 0 ? d.found[0].zoneId : "");
            test.shot("city-search");
            d.accept();
            for (const z of ["Asia/Kolkata", "Australia/Sydney", "Asia/Kathmandu", "Europe/London"]) World.add(z);
        },
        function () {
            check("five cities", World.count === 5);
            check("city has a menu button for moving", test.find(page(), "moreCity") !== null);
            const ny = test.find(page(), "city-America/New_York");
            check("New York: −6 h", ny && test.find(ny, "offset").text.indexOf(tr("−6 h", "−6 Std.")) > 0, ny ? test.find(ny, "offset").text : "");
            const kol = test.find(page(), "city-Asia/Kolkata");
            check("Kolkata: +4 h 30 min", kol && test.find(kol, "offset").text.indexOf(tr("+4 h 30 min", "+4 Std. 30 Min.")) > 0, kol ? test.find(kol, "offset").text : "");
            check("night in New York, day in Sydney", !World.get("America/New_York").isDay && World.get("Australia/Sydney").isDay);
            check("today in Sydney", World.get("Australia/Sydney").dayText === tr("Today", "Heute"));
            test.shot("world-analog");
            Config.worldFace = "digital";
        },
        function () {
            test.shot("world-digital");
            Config.worldFace = "analog";
            win.openPage("focus");
        },
        // ---- focus ----------------------------------------------------------------------
        function () {
            check("focus page", page().objectName === "focusPage");
            test.find(page(), "focusStart").clicked();
            Clock.advance(10 * test.minute);
        },
        function () {
            check("focus counts down", test.find(page(), "focusRemaining").text === "15:00", test.find(page(), "focusRemaining").text);
            test.shot("focus");
            Clock.advance(15 * test.minute);
        },
        function () {
            check("focus session done", Focus.doneToday === 1 && Focus.phase === "break" && test.count("focus") === 1);
            win.openPage("settings");
        },
        // ---- settings -----------------------------------------------------------------
        function () {
            check("settings page", page().objectName === "settingsPage");
            test.shot("settings");
            Config.timeFormat = 12;
        },
        function () {
            check("12 hours written", TestTools.readConfig("General", "TimeFormat") === "12");
            win.openPage("alarms");
        },
        function () {
            const card = test.find(page(), "alarm-" + test.ids.wake);
            check("12-hour alarm", card && test.find(card, "time").text === "6:30 " + Qt.locale().amText, card ? test.find(card, "time").text : "");
            check("12-hour in the sidebar", test.find(win.sidebar, "nextAlarm").children[1].text.indexOf(Qt.locale().amText) > 0,
                  test.find(win.sidebar, "nextAlarm").children[1].text);
            test.shot("alarms-12h");
            Config.timeFormat = 24;
            Config.snoozeMinutes = 15;
            Config.ringMinutes = 5;
            Config.theme = TestTools.env("REBREEZE_TEST_SCHEME") === "light" ? "dark" : "light";
        },
        function () {
            check("settings written", TestTools.readConfig("General", "TimeFormat") === "24" && TestTools.readConfig("General", "SnoozeMinutes") === "15"
                  && TestTools.readConfig("General", "RingMinutes") === "5" && TestTools.readConfig("General", "Theme") === Config.theme);
            Config.reload();
            check("and read back", Config.timeFormat === 24 && Config.snoozeMinutes === 15 && Config.ringMinutes === 5);
            test.shot("alarms-other-theme");
            Config.theme = "system";
        },
        function () {
            check("theme back to the system's", TestTools.readConfig("General", "Theme") === "system");
            Config.ownTitleBar = true;
        },
        function () {
            check("own title bar", win.ownFrame && win.reframed === 1 && test.find(win.contentItem, "titleBar").visible,
                  [win.ownFrame, win.reframed, String(test.find(win.contentItem, "titleBar"))]);
        },
        // a fresh platform window: grab it only once it has drawn a frame
        function () { test.shot("own-titlebar"); },
        function () { Config.ownTitleBar = false; },
        function () {
            check("system title bar again", !win.ownFrame && win.reframed === 2, [win.ownFrame, win.reframed]);
            check("the page is remembered", Config.page === "alarms");
            // the computer was off through Tuesday morning
            Clock.setNow("2026-12-08T09:00");
        },
        function () {
            const n = test.lastSent("missed");
            check("missed alarm", n && n.summary === tr("Missed alarm", "Verpasster Wecker") && Alarms.ringing.length === 0, n);
            check("next: Wednesday", Config.format(Alarms.get(test.ids.wake).next, "yyyy-MM-dd HH:mm") === "2026-12-09 06:30");
            // an alarm nobody answers falls silent after the ring length
            Clock.setNow("2026-12-09T06:30");
        },
        function () {
            check("rings on Wednesday", Alarms.isRinging(test.ids.wake));
            Clock.advance(5 * test.minute);
        },
        function () {
            check("falls silent after 5 minutes", Alarms.ringing.length === 0 && System.playing === "" && test.lastSent().kind === "missed");
            Alarms.remove(test.ids.bins);
            check("alarm removed", Alarms.count === 2);
            // U-12: two alarms ring at once; closing the ring window answers both
            Clock.setNow("2026-12-09T08:59");
            test.ids.a1 = Alarms.add(9, 0, "One", 0, "", 5);
            test.ids.a2 = Alarms.add(9, 0, "Two", 0, "", 5);
        },
        function () { Clock.advance(test.minute); },
        function () {
            check("two alarms ring", Alarms.ringing.length === 2 && win.ringer.ringWindow.visible, Alarms.ringing.length);
            win.ringer.ringWindow.close();
        },
        function () {
            check("closing the window answers all of them", Alarms.ringing.length === 0 && Alarms.get(test.ids.a1).snoozed && Alarms.get(test.ids.a2).snoozed,
                  [Alarms.ringing.length, Alarms.get(test.ids.a1).snoozed, Alarms.get(test.ids.a2).snoozed]);
            Alarms.remove(test.ids.a1);
            Alarms.remove(test.ids.a2);
        },
    ]

    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            if (test.step < test.steps.length) {
                try {
                    test.steps[test.step]();
                } catch (e) {
                    test.check("step " + test.step + " ran", false, String(e) + " " + e.stack);
                }
                test.step++;
                return;
            }
            running = false;
            console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
            Qt.exit(test.failed > 0 ? 1 : 0);
        }
    }
}
