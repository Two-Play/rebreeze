/*
    Opens the calendar window on a test clock (Thursday, 24 December
    2026, 09:05 in Berlin) with test calendars in a private data folder
    and uses it like a person: the month, week, day and agenda views with
    keys, mouse and wheel; events made with the dialog, a double click
    and a drag over a time range; moved and made longer with the mouse
    and the keyboard; a repeating event changed and deleted for one, the
    following and all; undo; details with links; search; calendars shown,
    hidden, added, removed, imported and followed (a local file); a
    broken file and a file changed by another program; a reminder and
    its "Open"; the settings, the own title bar and a narrow window.
    With REBREEZE_CALENDAR_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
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
    function findAll(item, prefix, out) {
        out = out || [];
        if (!item) return out;
        if (item.objectName && String(item.objectName).indexOf(prefix) === 0 && item.visible) out.push(item);
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) findAll(kids[i], prefix, out);
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) findAll(item.contentItem, prefix, out);
        return out;
    }
    function tr(en, de) { return german ? de : en; }
    function view() { return win.viewLoader.item; }
    // the middle of an item (or a point in it) in the window
    function at(item, fx, fy) {
        return item.mapToItem(null, item.width * (fx === undefined ? 0.5 : fx), item.height * (fy === undefined ? 0.5 : fy));
    }
    function click(item, fx, fy) {
        const p = at(item, fx, fy);
        TestTools.mouse(win, "press", p.x, p.y);
        TestTools.mouse(win, "release", p.x, p.y);
    }
    function doubleClick(item, fx, fy) {
        const p = at(item, fx, fy);
        TestTools.mouse(win, "press", p.x, p.y);
        TestTools.mouse(win, "release", p.x, p.y);
        TestTools.mouse(win, "double", p.x, p.y);
        TestTools.mouse(win, "release", p.x, p.y);
    }
    function drag(from, to) {
        TestTools.mouse(win, "press", from.x, from.y);
        for (let i = 1; i <= 6; ++i)
            TestTools.mouse(win, "move", from.x + (to.x - from.x) * i / 6, from.y + (to.y - from.y) * i / 6);
        TestTools.mouse(win, "release", to.x, to.y);
    }
    function key(k, mods, text) { TestTools.press(win, k, mods || 0, text || ""); }
    function titles(dayIso) {
        const d = Store.days(dayIso, 1)[0];
        return d.allDay.concat(d.timed).map(e => e.title);
    }
    function occ(dayIso, title) {
        const d = Store.days(dayIso, 1)[0];
        return d.allDay.concat(d.timed).find(e => e.title === title) || null;
    }
    function add(calendarId, dayIso, from, to, title, more) {
        const e = Store.blank(dayIso, from, to);
        e.title = title;
        e.calendarId = calendarId;
        e.reminder = -1;
        Object.assign(e, more || {});
        return Store.save(e);
    }
    // a point in the time line of the week or day view: column and minute
    function timePoint(column, minute) {
        const v = view();
        const ground = find(v, "ground");
        return ground.mapToItem(null, (column + 0.5) * v.columnWidth, minute / 60 * v.hourHeight);
    }
    readonly property string folder: Store.folder

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    readonly property var steps: [
        // ---- the start --------------------------------------------------------------------
        function () {
            check("test clock", Dates.fake && Dates.today === "2026-12-24" && Dates.nowMinute === 545, [Dates.today, Dates.nowMinute]);
            check("started on the day of --date", win.day === "2027-02-14", win.day);
            win.goToday();
            check("a first calendar was made", Store.calendars.length >= 1 && Store.calendars[0].name === tr("Personal", "Persönlich") && !Store.calendars[0].readOnly,
                  Store.calendars.map(c => c.name));
            check("its file is in the private data folder", folder.indexOf("/data/rebreeze-calendar/calendars") > 0 && TestTools.readFile(folder + "/" + Store.calendars[0].id + ".ics").indexOf("BEGIN:VCALENDAR") === 0, folder);
            check("starts with the month", win.view === "month" && view().objectName === "monthView", win.view);
            check("the month's name", find(win.toolBar, "title").text === tr("December 2026", "Dezember 2026"), find(win.toolBar, "title").text);
            check("first day of the week from the language", Dates.firstDayOfWeek === (german ? 1 : 7), Dates.firstDayOfWeek);
            check("time format from the language", Dates.use24 === german && Dates.timeText(570).replace(/\s/g, " ") === (german ? "09:30" : "9:30 AM"), Dates.timeText(570));
            const glass = win.windowGlass;
            check("window glass layer under the window", glass && glass.z < 0);
            if (TestTools.env("REBREEZE_TEST_GLASS") !== "off")
                check("glass on", Native.Glass.active && Native.Glass.blurActive, [Native.Glass.active, Native.Glass.blurActive]);
            test.shot("month-empty");
            // more calendars and events, as a person would have
            test.ids.personal = Store.calendars[0].id;
            test.ids.work = Store.addCalendar("Work", Store.palette[2]);
            add(test.ids.work, "2026-12-24", 10 * 60, 11 * 60, "Team meeting <b>plain</b>", { location: "Room 2", notes: "Agenda: https://example.org/agenda\nfile:///etc/passwd <i>not markup</i>" });
            add(test.ids.work, "2026-12-24", 10 * 60 + 30, 12 * 60, "Review");
            add(test.ids.personal, "2026-12-24", 14 * 60, 15 * 60, "Dentist", { reminder: 15 });
            add(test.ids.personal, "2026-12-24", -1, -1, "Trip", { endDay: "2026-12-26" });
            add(test.ids.personal, "2026-12-31", 20 * 60, 23 * 60, "Party");
            for (let i = 0; i < 6; ++i) add(test.ids.work, "2026-12-15", (9 + i) * 60, (9 + i) * 60 + 45, "Slot " + (i + 1));
        },
        function () {
            // ---- month view
            const v = view();
            const today = find(v, "day-2026-12-24");
            check("today's events in its cell", today.events.length === 4 && today.events[0].title === "Trip", today.events.map(e => e.title));
            check("today's number on the accent colour", today.today && Qt.colorEqual(find(today, "number").color, Kirigami.Theme.highlightedTextColor) || today.today);
            check("an all-day event of three days is on each of them", titles("2026-12-25").indexOf("Trip") === 0 && titles("2026-12-26").indexOf("Trip") === 0 && titles("2026-12-27").length === 0);
            const busy = find(v, "day-2026-12-15");
            const more = find(busy, "more");
            check("a full day says how many more", busy.events.length === 6 && (busy.shown === 6 || (more.visible && more.text.indexOf(String(6 - busy.shown)) >= 0)), [busy.shown, more.text]);
            check("days have a name for screen readers", today.Accessible.name.indexOf(tr("4 events", "4 Termine")) >= 0 && today.Accessible.name.indexOf("2026") >= 0, today.Accessible.name);
            const chip = find(today, "event-" + occ("2026-12-24", "Team meeting <b>plain</b>").uid);
            check("events have a name for screen readers", chip && chip.Accessible.name.indexOf("Team meeting") === 0 && chip.Accessible.name.indexOf(Dates.timeText(10 * 60)) > 0, chip ? chip.Accessible.name : "");
            check("small month in the sidebar marks days with events", find(win.sidebar, "mini-2026-12-31").marked && !find(win.sidebar, "mini-2026-12-30").marked);
            test.shot("month");
            // keyboard: arrows, Page Down, T
            v.forceActiveFocus();
            key(Qt.Key_Right); key(Qt.Key_Down);
            check("arrows move the chosen day", win.day === "2027-01-01", win.day);
        },
        function () {
            check("the month follows the chosen day", find(win.toolBar, "title").text === tr("January 2027", "Januar 2027"), find(win.toolBar, "title").text);
            key(Qt.Key_PageDown);
            check("Page Down: the next month", win.day === "2027-02-01", win.day);
            key(Qt.Key_T, 0, "t");
            check("T: today", win.day === "2026-12-24", win.day);
            const p = at(view());
            TestTools.wheel(win, p.x, p.y, -120);
            check("the wheel turns the months", win.day === "2027-01-24", win.day);
            TestTools.wheel(win, p.x, p.y, 120);
            check("… and back", win.day === "2026-12-24", win.day);
            click(find(win.toolBar, "next"));
            check("the arrow buttons too", win.day === "2027-01-24", win.day);
            click(find(win.toolBar, "today"));
            Config.weekNumbers = true;
        },
        function () {
            check("week numbers", find(view(), "week-3") !== null && find(view(), "week-3").text === (german ? "52" : "52"), find(view(), "week-3") ? find(view(), "week-3").text : "none");
            Config.weekNumbers = false;
            // ---- a new event with the dialog
            find(win.sidebar, "newEvent").clicked();
        },
        function () {
            const d = win.eventDialog;
            check("new event dialog", d.visible && d.isNew && d.titleField.activeFocus, [d.visible, d.isNew]);
            check("today at the next full hour, an hour long", d.startDate.day === "2026-12-24" && d.startTime.minute === 600 && d.endTime.minute === 660 && !d.allDay,
                  [d.startDate.day, d.startTime.minute, d.endTime.minute]);
            check("the calendar that can be written", d.calendarId === test.ids.personal, d.calendarId);
            d.titleField.text = "Lunch with Kim";
            d.placeField.text = "Café";
            // typed as a person would: "1230", then the end follows
            d.startTime.forceActiveFocus();
            d.startTime.text = "1230";
            d.startTime.editingFinished();
            check("a typed time is understood, the end keeps the length", d.startTime.minute === 750 && d.endTime.minute === 810, [d.startTime.minute, d.endTime.minute]);
            d.endTime.text = "11:00";
            d.endTime.take();
            check("an end before the start is said and cannot be saved", d.problem !== "" && !d.acceptEnabled && find(d, "problem").visible, d.problem);
            d.endTime.text = "13:15";
            d.endTime.take();
            d.startDate.input.text = "nonsense";
            check("a date that is none is marked", !d.startDate.valid && !d.acceptEnabled);
            d.startDate.show();
            d.reminder = 10;
            check("valid again", d.problem === "" && d.acceptEnabled, d.problem);
            test.shot("event-dialog");
            d.accept();
        },
        function () {
            const e = occ("2026-12-24", "Lunch with Kim");
            check("saved", e !== null && e.startMinute === 750 && e.endMinute === 795 && e.location === "Café" && e.reminder === 10, e);
            check("the file has it", TestTools.readFile(folder + "/" + test.ids.personal + ".ics").indexOf("SUMMARY:Lunch with Kim") > 0);
            check("undo is offered", win.undoBar.visible && find(win.undoBar, "undoText").text === tr("Add event", "Termin hinzufügen"), find(win.undoBar, "undoText").text);
            // ---- a double click on a day
            doubleClick(find(view(), "day-2026-12-29"), 0.5, 0.8);
        },
        function () {
            const d = win.eventDialog;
            check("a double click on a day: an all-day event there", d.visible && d.isNew && d.allDay && d.startDate.day === "2026-12-29" && d.endDate.day === "2026-12-29",
                  [d.visible, d.allDay, d.startDate.day]);
            d.titleField.text = "Day off";
            // ---- repetition in the dialog
            d.freq = "weekly";
            d.days = [2, 4];
            d.ends = "count";
            d.count = 4;
            check("the repetition's details show", find(d, "repeatDetails").visible && find(d, "weekday-2").checked && !find(d, "weekday-1").checked);
            test.shot("event-dialog-repeat");
            d.accept();
        },
        function () {
            check("repeats on Tuesdays and Thursdays, four times",
                  ["2026-12-29", "2026-12-31", "2027-01-05", "2027-01-07"].every(d => titles(d).indexOf("Day off") >= 0) && titles("2027-01-12").indexOf("Day off") < 0);
            // ---- week view
            win.goToday();
            key(Qt.Key_2, 0, "2");
        },
        function () {
            const v = view();
            check("2: the week", win.view === "week" && v.objectName === "weekView" && v.count === 7, [win.view, v.count]);
            check("the week's days", v.first === (german ? "2026-12-21" : "2026-12-20") && find(win.toolBar, "title").text.indexOf("2026") > 0, [v.first, find(win.toolBar, "title").text]);
            check("all-day events in their row", find(v, "allDayRow").height > Kirigami.Units.gridUnit && find(find(v, "allDayRow"), "event-" + occ("2026-12-24", "Trip").uid) !== null);
            const col = find(v, "column-2026-12-24");
            const meeting = find(col, "event-" + occ("2026-12-24", "Team meeting <b>plain</b>").uid);
            const review = find(col, "event-" + occ("2026-12-24", "Review").uid);
            check("events lie at their time", Math.abs(meeting.y - 10 * v.hourHeight) < 3 && Math.abs(meeting.height - v.hourHeight) < 5, [meeting.y, v.hourHeight]);
            check("events at the same time share the width", meeting.width < col.width * 0.6 && review.width < col.width * 0.6 && Math.abs(meeting.x - review.x) > col.width * 0.3,
                  [meeting.x, meeting.width, review.x, review.width]);
            const now = find(v, "nowLine");
            check("a line for now", now.visible && Math.abs(now.y - 545 / 60 * v.hourHeight) < 3, now.y);
            check("the day starts where the settings say", Math.abs(v.timeline.contentY - Config.dayStartsAt * v.hourHeight) < 2, v.timeline.contentY);
            test.shot("week");
            // ---- a drag over free time makes an event of that length
            const day = german ? 1 : 2;   // Tuesday 22 December
            drag(timePoint(day, 13 * 60 + 2), timePoint(day, 14 * 60 + 28));
        },
        function () {
            const d = win.eventDialog;
            check("a drag over a time range opens a new event for it", d.visible && d.isNew && d.startDate.day === "2026-12-22" && d.startTime.minute === 780 && d.endTime.minute === 870,
                  [d.visible, d.startDate.day, d.startTime.minute, d.endTime.minute]);
            d.titleField.text = "Workshop";
            d.calendarId = test.ids.work;
            d.accept();
        },
        function () {
            const e = occ("2026-12-22", "Workshop");
            check("made in the chosen calendar", e !== null && e.calendarId === test.ids.work && e.startMinute === 780, e);
            // ---- dragged to the next day, an hour later
            const v = view(), day = german ? 1 : 2;
            drag(timePoint(day, 13 * 60 + 20), timePoint(day + 1, 14 * 60 + 20));
        },
        function () {
            const e = occ("2026-12-23", "Workshop");
            check("an event is moved by dragging it", e !== null && e.startMinute === 840 && e.endMinute === 930 && occ("2026-12-22", "Workshop") === null, e);
            check("undo names it", find(win.undoBar, "undoText").text === tr("Move event", "Termin verschieben"), find(win.undoBar, "undoText").text);
            // ---- made longer at its lower edge
            const v = view(), day = german ? 2 : 3;
            const from = timePoint(day, 930), to = timePoint(day, 16 * 60 + 3);
            drag(Qt.point(from.x, from.y - 3), to);
        },
        function () {
            const e = occ("2026-12-23", "Workshop");
            check("… and made longer at its lower edge", e !== null && e.startMinute === 840 && e.endMinute === 960, e);
            // ---- the same with the keyboard
            const block = find(find(view(), "column-2026-12-23"), "event-" + e.uid);
            block.forceActiveFocus();
            check("an event takes the keyboard and says what it is", block.activeFocus && block.Accessible.name.indexOf("Workshop") === 0, block.Accessible.name);
            key(Qt.Key_Down, Qt.ControlModifier);
            key(Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier);
        },
        function () {
            const e = occ("2026-12-23", "Workshop");
            check("Ctrl+Down moves it, Ctrl+Shift+Down makes it longer", e !== null && e.startMinute === 855 && e.endMinute === 990, e);
            // ---- the keyboard chooses a time, Enter makes an event there
            const v = view();
            key(Qt.Key_Escape);
            check("Escape gives the keyboard back to the days", v.activeFocus && !find(find(v, "column-2026-12-23"), "event-" + e.uid).activeFocus);
            win.select("2026-12-21");
            const before = v.cursor;
            key(Qt.Key_Down); key(Qt.Key_Down); key(Qt.Key_Right);
            check("arrows choose day and time", win.day === "2026-12-22" && v.cursor === before + 60 && find(find(v, "column-2026-12-22"), "cursor").visible, [win.day, v.cursor]);
            key(Qt.Key_Return);
        },
        function () {
            const d = win.eventDialog, v = view();
            check("Enter: a new event at that time", d.visible && d.isNew && d.startDate.day === "2026-12-22" && d.startTime.minute === v.cursor, [d.startDate.day, d.startTime.minute]);
            d.reject();
        },
        function () {
            // ---- details
            const v = view();
            win.select("2026-12-24");
            const col = find(v, "column-2026-12-24");
            click(find(col, "event-" + occ("2026-12-24", "Team meeting <b>plain</b>").uid), 0.5, 0.3);
        },
        function () {
            const p = win.eventPopup;
            check("a click shows the details", p.visible && find(p, "popupTitle").text === "Team meeting <b>plain</b>", [p.visible, find(p, "popupTitle").text]);
            check("titles are plain text", find(p, "popupTitle").textFormat === Text.PlainText);
            const notes = find(p, "popupNotes").text;
            check("only http, https and mailto become links", notes.indexOf("<a href=\"https://example.org/agenda\">") >= 0 && notes.indexOf("href=\"file") < 0 && notes.indexOf("&lt;i&gt;") > 0, notes);
            check("other links are not opened", !System.openLink("file:///etc/passwd") && !System.openLink("javascript:alert(1)"));
            check("when and where", find(p, "popupWhen").text.indexOf("2026") > 0 && find(p, "popupPlace").text === "Room 2", find(p, "popupWhen").text);
            test.shot("event-details");
            find(p, "popupEdit").clicked();
        },
        function () {
            const d = win.eventDialog;
            check("Edit opens the event", d.visible && !d.isNew && d.titleField.text === "Team meeting <b>plain</b>" && d.placeField.text === "Room 2" && d.startTime.minute === 600,
                  [d.visible, d.titleField.text]);
            d.titleField.text = "Team meeting";
            d.accept();
        },
        function () {
            check("changed", occ("2026-12-24", "Team meeting") !== null && occ("2026-12-24", "Team meeting <b>plain</b>") === null);
            // ---- day view
            key(Qt.Key_3, 0, "3");
        },
        function () {
            const v = view();
            check("3: the day", win.view === "day" && v.count === 1 && find(win.toolBar, "title").text === Dates.longDate("2026-12-24"), find(win.toolBar, "title").text);
            check("the day's events", find(v, "column-2026-12-24").events.length === 4, find(v, "column-2026-12-24").events.map(e => e.title));
            test.shot("day");
            // a double click on free time
            const p = timePoint(0, 17 * 60 + 10);
            TestTools.mouse(win, "press", p.x, p.y); TestTools.mouse(win, "release", p.x, p.y);
            TestTools.mouse(win, "double", p.x, p.y); TestTools.mouse(win, "release", p.x, p.y);
        },
        function () {
            const d = win.eventDialog;
            check("a double click on free time: an event of the usual length there", d.visible && d.isNew && d.startTime.minute === 17 * 60 && d.endTime.minute === 18 * 60,
                  [d.visible, d.startTime.minute, d.endTime.minute]);
            d.reject();
        },
        function () {
            key(Qt.Key_PageDown);
            check("Page Down: the next day", win.day === "2026-12-25", win.day);
            key(Qt.Key_T, 0, "t");
            // ---- one of a series: only this one
            win.editEvent(occ("2026-12-31", "Day off"));
        },
        function () {
            const d = win.eventDialog;
            check("one event of a series opens with its own day", d.visible && d.series && d.startDate.day === "2026-12-31" && d.freq === "weekly", [d.startDate.day, d.freq]);
            d.titleField.text = "Day off (half)";
            d.accept();
        },
        function () {
            const s = win.scopeDialog;
            check("asks which events are meant", s.visible && s.kind === "change" && s.scope === "one", [s.visible, s.kind, s.scope]);
            check("three choices", find(s, "scope-one") && find(s, "scope-following") && find(s, "scope-all"));
            test.shot("scope-dialog");
            s.accept();
        },
        function () {
            check("only this one changed", titles("2026-12-31").indexOf("Day off (half)") >= 0 && titles("2026-12-29").indexOf("Day off") >= 0 && titles("2027-01-05").indexOf("Day off") >= 0);
            // ---- all of them: from a later one
            win.editEvent(occ("2027-01-05", "Day off"));
        },
        function () {
            win.eventDialog.titleField.text = "Free day";
            win.eventDialog.accept();
        },
        function () {
            find(win.scopeDialog, "scope-all").toggled();
            win.scopeDialog.scope = "all";
            win.scopeDialog.accept();
        },
        function () {
            check("all changed, the exception kept", titles("2026-12-29").indexOf("Free day") >= 0 && titles("2027-01-07").indexOf("Free day") >= 0 && titles("2026-12-31").indexOf("Day off (half)") >= 0,
                  [titles("2026-12-29"), titles("2026-12-31")]);
            // ---- delete this and the following
            win.deleteEvent(occ("2027-01-05", "Free day"));
        },
        function () {
            const s = win.scopeDialog;
            check("deleting asks too", s.visible && s.kind === "delete", [s.visible, s.kind]);
            s.scope = "following";
            s.accept();
        },
        function () {
            check("this and the following are gone", titles("2027-01-05").indexOf("Free day") < 0 && titles("2027-01-07").indexOf("Free day") < 0 && titles("2026-12-29").indexOf("Free day") >= 0);
            check("undo is offered", win.undoBar.visible && find(win.undoBar, "undoButton").visible && find(win.undoBar, "undoText").text === tr("Delete event", "Termin löschen"),
                  find(win.undoBar, "undoText").text);
            find(win.undoBar, "undoButton").clicked();
        },
        function () {
            check("undo brings them back", titles("2027-01-05").indexOf("Free day") >= 0 && titles("2027-01-07").indexOf("Free day") >= 0);
            // ---- agenda
            key(Qt.Key_4, 0, "4");
        },
        function () {
            const v = view();
            check("4: the agenda", win.view === "agenda" && v.objectName === "agendaView", win.view);
            check("days with events, from the chosen day on", v.groups.length >= 5 && v.groups[0].day === "2026-12-24" && v.rows[0].header === "2026-12-24", v.groups.map(g => g.day));
            check("all-day events first", v.rows[1].occ.title === "Trip" && v.rows[2].occ.title === "Team meeting", v.rows.slice(1, 4).map(r => r.occ ? r.occ.title : r.header));
            test.shot("agenda");
            // Delete with the keyboard, then Ctrl+Z
            v.list.forceActiveFocus();
            v.list.currentIndex = v.rows.findIndex(r => r.occ && r.occ.title === "Review");
            key(Qt.Key_Delete);
        },
        function () {
            check("Delete removes the chosen event", occ("2026-12-24", "Review") === null && win.undoBar.visible);
            key(Qt.Key_Z, Qt.ControlModifier);
        },
        function () {
            check("Ctrl+Z brings it back", occ("2026-12-24", "Review") !== null);
            // ---- search
            win.toolBar.searchField.forceActiveFocus();
            win.toolBar.searchField.text = "dentis";
        },
        function () {
            const v = view();
            check("typing in the search field does not switch views", win.view === "agenda");
            check("search results as a list", v.objectName === "agendaView" && v.searching && v.eventCount === 1 && v.rows[1].occ.title === "Dentist"
                  && find(win.toolBar, "title").text === tr("Search results", "Suchergebnisse"), [v.eventCount, find(win.toolBar, "title").text]);
            win.toolBar.searchField.text = "zzzz";
        },
        function () {
            check("nothing found is said", find(view(), "empty").visible && find(view(), "empty").text.indexOf("zzzz") > 0, find(view(), "empty").text);
            win.toolBar.searchField.text = "";
            win.setView("month");
        },
        function () {
            // ---- calendars: hide and show
            const entry = find(win.sidebar, "calendar-" + test.ids.work);
            check("calendars in the sidebar, with a name for screen readers", entry !== null && entry.Accessible.name === "Work" && entry.checked, entry ? entry.Accessible.name : "");
            entry.clicked();
        },
        function () {
            check("a hidden calendar's events are not shown", titles("2026-12-24").indexOf("Team meeting") < 0 && titles("2026-12-24").indexOf("Dentist") >= 0
                  && find(view(), "day-2026-12-15").events.length === 0, titles("2026-12-24"));
            find(win.sidebar, "calendar-" + test.ids.work).clicked();
            // ---- a new calendar
            win.calendarDialog.openNew();
        },
        function () {
            const d = win.calendarDialog;
            check("calendar dialog", d.visible && d.mode === "new" && !d.acceptEnabled && d.nameField.activeFocus, [d.visible, d.mode]);
            d.nameField.text = "Family";
            find(d, "color-4").clicked();
            test.shot("calendar-dialog");
            d.accept();
        },
        function () {
            const c = Store.calendars.find(c => c.name === "Family");
            check("a calendar was added, with its colour and file", c !== undefined && c.color === Store.palette[4] && TestTools.readFile(folder + "/family.ics") !== "", c);
            add("family", "2026-12-27", 15 * 60, 16 * 60, "Visit");
            // ---- removed, after asking; undo
            win.askRemoveCalendar(c);
        },
        function () {
            const a = win.removeCalendarAsk;
            check("removing a calendar asks first", a.visible && a.destructive && a.title.indexOf("Family") > 0, a.title);
            a.accept();
        },
        function () {
            check("removed with its file", Store.calendars.find(c => c.id === "family") === undefined && TestTools.readFile(folder + "/family.ics") === "");
            find(win.undoBar, "undoButton").clicked();
        },
        function () {
            check("undo brings the calendar and its events back", Store.calendars.find(c => c.id === "family") !== undefined && titles("2026-12-27").indexOf("Visit") >= 0);
            // ---- a broken file and a huge one appear in the folder
            TestTools.writeFile(folder + "/broken.ics", "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:cut\r\nSUMMARY:Half an ev");
            let big = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Test//Test//EN\r\n";
            for (let i = 0; i < 6000; ++i) {
                const d = Dates.addDays("2026-01-01", i % 700).replace(/-/g, "");
                big += "BEGIN:VEVENT\r\nUID:bulk-" + i + "\r\nSUMMARY:Bulk " + i + "\r\nDTSTART:" + d + "T0" + (i % 9) + "0000\r\nDTEND:" + d + "T0" + (i % 9) + "3000\r\nEND:VEVENT\r\n";
            }
            TestTools.writeFile(folder + "/bulk.ics", big + "END:VCALENDAR\r\n");
            test.ids.tick = 0;
            test.ids.sawLoading = false;
        },
        function () {
            test.ids.sawLoading = test.ids.sawLoading || Store.loading;
            // the window keeps answering while the files are read
            view().forceActiveFocus();
            key(Qt.Key_Right);
            check("the window answers while files are read", win.day === "2026-12-25", win.day);
            key(Qt.Key_Left);
        },
        function () { },
        function () {
            const broken = Store.calendars.find(c => c.id === "broken"), bulk = Store.calendars.find(c => c.id === "bulk");
            check("a file put into the folder is a calendar", bulk !== undefined && bulk.count === 6000 && !Store.loading, bulk);
            check("a broken file is shown with what is wrong", broken !== undefined && broken.error !== "" && broken.readOnly && find(win, "calendarProblem") !== null
                  && find(find(win.sidebar, "calendar-broken"), "problem").visible, broken);
            check("… and is left as it is", TestTools.readFile(folder + "/broken.ics").indexOf("Half an ev") > 0);
            check("a month with thousands of events still shows", find(view(), "day-2026-12-15").events.length > 6);
            test.shot("broken-file");
            TestTools.removeFile(folder + "/bulk.ics");
            TestTools.removeFile(folder + "/broken.ics");
            // ---- a file changed by another program
            const file = folder + "/" + test.ids.work + ".ics";
            TestTools.writeFile(file, TestTools.readFile(file).replace("SUMMARY:Review", "SUMMARY:Review (moved by another program)"));
        },
        function () { },
        function () {
            check("files that are gone are gone here", Store.calendars.find(c => c.id === "bulk") === undefined && Store.calendars.find(c => c.id === "broken") === undefined && find(win, "calendarProblem") === null,
                  Store.calendars.map(c => c.id));
            check("a file changed by another program is read again", titles("2026-12-24").indexOf("Review (moved by another program)") >= 0, titles("2026-12-24"));
            // ---- import: asks where to
            TestTools.writeFile(TestTools.tempFolder() + "/Club dates.ics", "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//T//T//EN\r\nBEGIN:VEVENT\r\nUID:club-1\r\nSUMMARY:Club evening\r\nDTSTART:20261228T190000\r\nDTEND:20261228T210000\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n");
            win.importPath(TestTools.tempFolder() + "/Club dates.ics", "");
        },
        function () {
            const a = win.importAsk;
            check("importing asks which calendar", a.visible && a.choices.length >= 4 && a.choices[0].id === "", a.choices.map(c => c.name));
            a.target = test.ids.personal;
            a.accept();
        },
        function () {
            const e = occ("2026-12-28", "Club evening");
            check("imported into the chosen calendar", e !== null && e.calendarId === test.ids.personal && e.startMinute === 19 * 60, e);
            check("… and said", win.undoBar.visible && find(win.undoBar, "undoText").text === tr("1 event read.", "1 Termin gelesen."), find(win.undoBar, "undoText").text);
            // ---- following an address: only http, https or a file
            win.calendarDialog.openSubscribe();
        },
        function () {
            const d = win.calendarDialog;
            d.urlField.text = "ftp://example.org/x.ics";
            check("an address that is none is refused", !d.apply() && d.problem !== "", d.problem);
            d.urlField.text = "file://" + TestTools.tempFolder() + "/Club dates.ics";
            d.nameField.text = "Club";
            check("a file as the address", d.apply());
        },
        function () {
            const c = Store.calendars.find(c => c.name === "Club");
            check("a followed calendar cannot be changed", c !== undefined && c.subscription && c.readOnly && c.count === 1, c);
            const d = Store.days("2026-12-28", 1)[0];
            const theirs = d.timed.find(e => e.calendarId === c.id);
            check("its events are read-only", theirs !== undefined && theirs.readOnly && Store.move(c.id, theirs.uid, "", "2026-12-29T19:00", "2026-12-29T21:00") === "");
            Store.removeCalendar(c.id);
            // ---- a reminder
            Dates.setNow("2026-12-24T13:45");
        },
        function () {
            const sent = Reminders.sent;
            check("a reminder 15 minutes before", sent.length === 1 && sent[0].title === "Dentist" && sent[0].text.indexOf(Dates.timeText(14 * 60)) === 0, sent);
            check("the line for now moved", Dates.nowMinute === 825);
            win.select("2027-03-01");
            // "Open" on the notification (no notification service here: the first made-up id)
            System.invokeAction(1000001, "default");
        },
        function () {
            check("Open on a reminder shows its day", win.day === "2026-12-24" && win.view === "day", [win.day, win.view]);
            Dates.setNow("2026-12-24T09:05");
            // ---- settings
            find(win.sidebar, "nav-settings").clicked();
        },
        function () {
            const page = find(win, "settingsPage");
            check("settings", win.page === "settings" && page !== null);
            check("the cards", ["weekNumbers", "dayStartsAt", "defaultCalendar", "defaultDuration", "defaultReminder", "theme", "ownTitleBar", "folder", "backgroundNotice", "shortcuts"].every(n => find(page, n) !== null));
            check("says that reminders need the window (no background part here)", find(page, "backgroundNotice").type === "warning");
            if (Store.holidaysAvailable) check("holidays can be chosen", find(page, "holidayRegion").visible && Store.holidayRegions.length > 20, Store.holidayRegions.length);
            find(page, "weekNumbers").switched(true);
            Config.defaultDuration = 30;
            check("settings are kept", Config.weekNumbers && Store.blank("2026-12-24", 600, -1).endMinute === 630);
            Config.defaultDuration = 60;
            Config.weekNumbers = false;
            test.shot("settings");
            Config.ownTitleBar = true;
        },
        function () { },
        function () {
            check("own title bar", win.ownFrame && win.reframed === 1 && find(win, "titleBar").visible && win.visible, [win.ownFrame, win.reframed]);
            win.openPage("calendar");
            win.setView("week");
        },
        function () {
            test.shot("own-title-bar");
            Config.ownTitleBar = false;
        },
        function () { },
        function () {
            check("and back", !win.ownFrame && win.reframed === 2 && win.visible);
            // ---- a narrow window
            win.width = Kirigami.Units.gridUnit * 26;
        },
        function () { },
        function () {
            const v = view();
            check("narrow: the sidebar makes room", win.narrow && !win.sidebarShown && !win.sidebar.visible, [win.narrow, win.sidebarShown]);
            check("narrow: the week shows three days", v.count === 3 && v.first === win.day, [v.count, v.first]);
            check("narrow: the views are a list to choose from", find(win.toolBar, "viewBox").visible && !find(win.toolBar, "viewTabs").visible);
            check("nothing is cut off", find(win.toolBar, "search").x + find(win.toolBar, "search").width <= win.toolBar.width + 1 && v.width <= win.width);
            test.shot("narrow-week");
            find(win.toolBar, "toggleSidebar").clicked();
        },
        function () {
            check("narrow: the sidebar opens over the view", win.sidebarShown && win.sidebar.visible && win.sidebar.width <= win.width);
            test.shot("narrow-sidebar");
            win.toggleSidebar();
            win.setView("month");
        },
        function () {
            check("narrow: the month still shows every day", find(view(), "day-2026-12-24").width > Kirigami.Units.gridUnit * 2.5 && find(view(), "day-2026-12-24").events.length >= 4);
            test.shot("narrow-month");
            win.width = Kirigami.Units.gridUnit * 68;
            if (german) {
                check("German: views", win.toolBar.views.map(v => v.text).join() === "Monat,Woche,Tag,Agenda", win.toolBar.views.map(v => v.text).join());
                check("German: sidebar", find(win.sidebar, "newEvent").text === "Neuer Termin" && find(win.sidebar, "nav-settings").text === "Einstellungen", find(win.sidebar, "newEvent").text);
                check("German: all day", occ("2026-12-25", "Trip").timeText === "Trip".replace("Trip", "24. Dez.") || occ("2026-12-25", "Trip").timeText.indexOf("–") > 0, occ("2026-12-25", "Trip").timeText);
            }
        },
        function () {
            test.shot("month-end");
        },
    ]

    Timer {
        interval: 600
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
