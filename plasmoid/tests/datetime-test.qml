    // appended by panel.sh (mode "datetime") to its private copy of
    // CalendarPanel.qml. The clock is stopped and set to Thursday, 24 December
    // 2026, 09:05:07; the events come from tests/fakes/datetime/FakeEvents.qml.
    // The links in the footer are not clicked (they start programs).
    TestCase {
        id: keys
        name: "datetime"
        when: false
        visible: false
    }
    Rectangle {
        anchors.fill: parent
        z: -1
        color: Kirigami.Theme.backgroundColor
    }
    Rectangle {
        id: strip
        visible: false
        z: 100
        width: 220
        height: 44
        color: Kirigami.Theme.backgroundColor
    }
    Timer {
        property int step: 0
        property int passed: 0
        property int failed: 0
        property var made: []
        property var button: null
        property var cell: null
        property string before
        property real widthBefore
        interval: 600
        repeat: true
        running: true
        function check(name, ok, detail) {
            if (ok) { passed++; console.warn("PASS", name); }
            else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
        }
        function shot(item, name) {
            if (TEST_SHOTS !== "") item.grabToImage(r => r.saveToFile(TEST_SHOTS + "/" + name + ".png"));
        }
        function find(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = [].concat(Array.from(item.children || []), item.contentItem && item.contentItem !== item ? [item.contentItem] : []);
            for (const k of kids) {
                const f = find(k, name);
                if (f) return f;
            }
            return null;
        }
        function make(file, parent, props) {
            const comp = Qt.createComponent(file);
            if (comp.status !== Component.Ready) { console.warn("FAIL", file, comp.errorString()); failed++; return null; }
            const o = comp.createObject(parent, props);
            made.push(o);
            return o;
        }
        function ymd(d) { return d.getFullYear() + "-" + (d.getMonth() + 1) + "-" + d.getDate(); }
        function geometry(item) {
            return [item.x, item.y, item.width, item.height, item.scale].join();
        }
        readonly property var cfg: Plasmoid.configuration
        onTriggered: {
            switch (step++) {
            case 0: {
                check("the real events backend loads and answers", root.events !== null && typeof root.events.countFor(new Date()) === "number");
                // the events of the ReBreeze calendar app, as "rebreeze-calendar --events" prints them
                const own = root.events;
                own.take('[{"title":"Trip","location":"","start":"2026-12-24T00:00","end":"2026-12-27T00:00","allDay":true,"color":"#3daee9"},'
                         + '{"title":"Late <i>show</i>","location":"Hall","start":"2026-12-28T22:00","end":"2026-12-29T00:00","allDay":false,"color":"red; x"}]');
                const late = own.table["2026-12-28"] || [];
                check("the calendar app's events: an all-day one on each of its days", ["2026-12-24", "2026-12-25", "2026-12-26"].every(d => (own.table[d] || []).length === 1) && own.table["2026-12-27"] === undefined, Object.keys(own.table));
                check("… one that ends at midnight stays on its day, only a colour is taken as one", late.length === 1 && own.table["2026-12-29"] === undefined && late[0].color === "" && late[0].start.getHours() === 22, late);
                own.take("not JSON");
                check("… and nonsense is no event", Object.keys(own.table).length === 0);
                root.clock.running = false;
                root.clock.now = new Date(2026, 11, 24, 9, 5, 7);
                cfg.hourFormat = "24";
                panel.events = make("FakeEvents.qml", panel, {});
                panel.goToday();
                break;
            }
            case 1: {
                // ---- the texts
                const c = root.clock;
                check("time without seconds", root.timeText === "09:05", root.timeText);
                cfg.showSeconds = true;
                check("time with seconds", root.timeText === "09:05:07", root.timeText);
                cfg.showSeconds = false;
                check("12 hours", c.timeText(new Date(2026, 11, 24, 15, 4), false) === "15:04" && (cfg.hourFormat = "12", c.timeText(new Date(2026, 11, 24, 15, 4), false)).indexOf("3:04") === 0, c.timeText(new Date(2026, 11, 24, 15, 4), false));
                cfg.hourFormat = "24";
                cfg.dateFormat = "iso";
                check("date format: ISO", root.dateText === "2026-12-24", root.dateText);
                cfg.dateFormat = "custom";
                cfg.customDateFormat = "dd.MM.";
                check("date format: custom", root.dateText === "24.12.", root.dateText);
                cfg.customDateFormat = "";
                check("an empty custom format falls back to the short date", root.dateText !== "", root.dateText);
                cfg.dateFormat = "long";
                check("date format: long has the month's name", root.dateText.indexOf("December") >= 0, root.dateText);
                cfg.dateFormat = "weekday";
                check("date format: with the weekday", /Thu/.test(root.dateText) && /Dec/.test(root.dateText), root.dateText);
                cfg.dateFormat = "short";
                check("ISO week numbers", c.weekNumber(new Date(2026, 11, 24)) === 52 && c.weekNumber(new Date(2027, 0, 1)) === 53
                      && c.weekNumber(new Date(2026, 0, 1)) === 1 && c.weekNumber(new Date(2025, 11, 29)) === 1 && c.weekNumber(new Date(2027, 0, 4)) === 1);
                check("the tooltip names the week and today's events", root.toolTipSubText.indexOf("Week 52") === 0, root.toolTipSubText);
                // ---- the popup
                check("large time with seconds", find(content, "bigTime").text === "09:05:07", find(content, "bigTime").text);
                check("the month is shown", panel.monthTitle === "December 2026", panel.monthTitle);
                check("42 days, starting on the locale's first day of the week", panel.days.length === 42 && panel.days[0].getDay() === panel.firstDay
                      && panel.days.some(d => ymd(d) === "2026-12-1") && panel.days.some(d => ymd(d) === "2026-12-31"), ymd(panel.days[0]));
                const today = find(grid, "day-2026-12-24");
                check("today is marked and selected", today !== null && today.today && today.current && today.inMonth);
                check("a day of the next month is dimmed", find(grid, "day-2027-1-1") !== null && !find(grid, "day-2027-1-1").inMonth);
                check("days have a name for screen readers", today.Accessible.name.indexOf("2 events") >= 0 && today.Accessible.name.indexOf("December") >= 0, today.Accessible.name);
                // ---- events
                check("today's events, the all-day one first", panel.selectedEvents.length === 2 && panel.selectedEvents[0].title === "Christmas Eve", panel.selectedEvents.map(e => e.title));
                check("times of events", panel.eventTime(panel.selectedEvents[0]) === "All day" && panel.eventTime(panel.selectedEvents[1]) === "10:00 – 11:00", panel.eventTime(panel.selectedEvents[1]));
                check("days with events have a dot", today.eventCount === 2 && find(grid, "day-2026-12-25").eventCount === 1 && find(grid, "day-2026-12-10").eventCount === 0);
                check("the agenda says Today", find(agenda, "agendaTitle").text === "Today" && !find(agenda, "noEvents").visible);
                check("the Today button is hidden on today", find(content, "todayButton").enabled === false);
                shot(panel, "calendar");
                break;
            }
            case 2: {
                // ---- keyboard
                grid.forceActiveFocus(Qt.TabFocusReason);
                keys.keyClick(Qt.Key_Right);
                check("Right: the next day", ymd(panel.selected) === "2026-12-25", ymd(panel.selected));
                keys.keyClick(Qt.Key_Down);
                check("Down: a week on, into the next month", ymd(panel.selected) === "2027-1-1" && panel.shownMonth === 0 && panel.shownYear === 2027, [ymd(panel.selected), panel.shownMonth]);
                keys.keyClick(Qt.Key_Up);
                keys.keyClick(Qt.Key_Left);
                check("Up and Left lead back", ymd(panel.selected) === "2026-12-24" && panel.shownMonth === 11);
                keys.keyClick(Qt.Key_PageDown);
                check("Page Down: a month on", ymd(panel.selected) === "2027-1-24", ymd(panel.selected));
                keys.keyClick(Qt.Key_PageDown, Qt.ShiftModifier);
                check("Shift+Page Down: a year on", ymd(panel.selected) === "2028-1-24", ymd(panel.selected));
                keys.keyClick(Qt.Key_Home);
                check("Home: today", ymd(panel.selected) === "2026-12-24" && panel.onToday);
                panel.select(new Date(2027, 0, 31));
                keys.keyClick(Qt.Key_PageDown);
                check("a month without that day: its last day", ymd(panel.selected) === "2027-2-28", ymd(panel.selected));
                keys.keyClick(Qt.Key_T);
                check("T: today", panel.onToday);
                check("the calendar is one focus stop with a name", grid.activeFocusOnTab && grid.Accessible.name.indexOf("December") >= 0, grid.Accessible.name);
                break;
            }
            case 3: {
                // ---- mouse: hovering and pressing a day moves nothing
                cell = find(grid, "day-2026-12-10");
                before = geometry(cell) + "/" + geometry(cell.children[0]);
                keys.mouseMove(cell, cell.width / 2, cell.height / 2);
                break;
            }
            case 4:
                check("hovering a day moves and resizes nothing", cell.hovered && geometry(cell) + "/" + geometry(cell.children[0]) === before, before);
                check("hover has the strength of the panel buttons", Math.abs(cell.children[0].opacity - 0.10) < 0.001, cell.children[0].opacity);
                keys.mousePress(cell, cell.width / 2, cell.height / 2);
                break;
            case 5:
                check("pressing a day moves and resizes nothing", cell.pressed && geometry(cell) + "/" + geometry(cell.children[0]) === before, before);
                check("pressed: 0.14", Math.abs(cell.children[0].opacity - 0.14) < 0.001, cell.children[0].opacity);
                keys.mouseRelease(cell, cell.width / 2, cell.height / 2);
                check("a click selects the day", ymd(panel.selected) === "2026-12-10" && cell.current);
                check("a day without events says so", find(agenda, "noEvents").visible && find(agenda, "agendaTitle").text.indexOf("December") >= 0, find(agenda, "agendaTitle").text);
                check("the Today button appears", find(content, "todayButton").enabled === true);
                break;
            case 6:
                shot(panel, "calendar-other-day");
                keys.mouseClick(find(content, "nextMonth"));
                check("the arrows turn the month, the selection stays", panel.shownMonth === 0 && panel.shownYear === 2027 && ymd(panel.selected) === "2026-12-10", [panel.shownMonth, ymd(panel.selected)]);
                keys.mouseClick(find(content, "previousMonth"));
                keys.mouseClick(find(content, "previousMonth"));
                check("and back", panel.shownMonth === 10 && panel.shownYear === 2026, panel.shownMonth);
                keys.mouseWheel(grid, grid.width / 2, grid.height / 2, 0, -120);
                check("the wheel turns the month too", panel.shownMonth === 11, panel.shownMonth);
                keys.mouseClick(find(content, "todayButton"));
                check("Today leads back", panel.onToday);
                break;
            case 7:
                // ---- week numbers
                check("no week numbers by default", grid.columns === 7 && find(grid, "week-0") === null);
                cfg.showWeekNumbers = true;
                break;
            case 8: {
                const w = find(grid, "week-0"), last = find(grid, "week-5");
                check("week numbers: a column of their own", grid.columns === 8 && w !== null && last !== null);
                // the row of 24 December is week 52 whatever the first day of the week
                const row = Math.floor(panel.days.findIndex(d => ymd(d) === "2026-12-24") / 7);
                check("the week of 24 December 2026 is 52", String(find(grid, "week-" + row).text) === "52", find(grid, "week-" + row).text);
                shot(panel, "calendar-weeks");
                break;
            }
            case 9:
                cfg.showWeekNumbers = false;
                // ---- midnight: a selection on "today" follows, another stays
                root.clock.now = new Date(2026, 11, 25, 0, 0, 1);
                check("a new day: today's selection moves along", ymd(panel.selected) === "2026-12-25" && find(grid, "day-2026-12-25").today);
                panel.select(new Date(2026, 11, 10));
                root.clock.now = new Date(2026, 11, 26, 0, 0, 1);
                check("another selection stays", ymd(panel.selected) === "2026-12-10");
                root.clock.now = new Date(2026, 11, 24, 9, 5, 7);
                panel.goToday();
                break;
            case 10:
                // ---- the button in the panel
                strip.visible = true;
                button = make("CompactClock.qml", strip, { height: 44, x: 20 });
                if (button) button.width = Qt.binding(() => button.Layout.minimumWidth);
                break;
            case 11:
                check("the button shows time and date", button.timeItem.text === "09:05" && button.dateItem.visible && button.dateItem.text !== "", [button.timeItem.text, button.dateItem.text]);
                check("it has a role and says the time", button.Accessible.role === Accessible.Button && button.Accessible.description.indexOf("09:05") === 0, button.Accessible.description);
                check("both lines fit the panel", button.width > 20 && button.timeItem.height + button.dateItem.height <= 44, [button.width, button.timeItem.height, button.dateItem.height]);
                before = geometry(button) + "/" + geometry(button.timeItem) + "/" + geometry(button.dateItem);
                shot(strip, "clock");
                keys.mouseMove(button, button.width / 2, 22);
                break;
            case 12:
                check("hover: the plate of the task bar, nothing moves", button.children[0].level === 0.10 && geometry(button) + "/" + geometry(button.timeItem) + "/" + geometry(button.dateItem) === before, [button.children[0].level, before]);
                shot(strip, "clock-hover");
                keys.mousePress(button, button.width / 2, 22);
                break;
            case 13:
                check("pressed: 0.14, nothing moves", button.children[0].level === 0.14 && geometry(button) + "/" + geometry(button.timeItem) + "/" + geometry(button.dateItem) === before);
                shot(strip, "clock-pressed");
                keys.mouseMove(strip, 215, 40);
                keys.mouseRelease(strip, 215, 40);
                button.forceActiveFocus(Qt.TabFocusReason);
                break;
            case 14:
                check("keyboard focus shows the ring", button.children[0].focused && button.children[0].children[1].visible);
                shot(strip, "clock-focus");
                cfg.showSeconds = true;
                break;
            case 15:
                check("seconds in the panel", button.timeItem.text === "09:05:07", button.timeItem.text);
                widthBefore = button.width;
                root.clock.now = new Date(2026, 11, 24, 9, 5, 18);
                break;
            case 16:
                check("the button keeps its width as the seconds change", button.timeItem.text === "09:05:18" && button.width === widthBefore, [button.width, widthBefore]);
                cfg.showSeconds = false;
                cfg.showDate = false;
                break;
            case 17:
                check("without the date: one line", !button.dateItem.visible && button.timeItem.text === "09:05");
                shot(strip, "clock-time-only");
                cfg.showDate = true;
                strip.visible = false;
                break;
            case 18: {
                // ---- configuration page
                const page = make("ConfigGeneral.qml", panel, { visible: false });
                check("config page loads", page !== null);
                if (page) {
                    check("config page knows the defaults", page.cfg_showDateDefault === true && page.cfg_dateFormatDefault === "short"
                          && page.cfg_showSecondsDefault === false && page.cfg_showWeekNumbersDefault === false && page.cfg_hourFormatDefault === "locale");
                    page.cfg_showWeekNumbers = true;
                    page.cfg_showSeconds = true;
                    page.cfg_dateFormat = "custom";
                    page.cfg_customDateFormat = "d/M";
                    check("config page: values reach the controls", page.cfg_showWeekNumbers === true && page.cfg_showSeconds === true && page.cfg_customDateFormat === "d/M");
                }
                const cm = Qt.createComponent(Qt.resolvedUrl("../config/config.qml"));
                check("config model loads", cm.status === Component.Ready, cm.errorString());
                check("the footer links to the calendar app, the clock app and the settings", find(footer, "openCalendar") !== null && find(footer, "openClock") !== null && find(footer, "openSettings") !== null && find(footer, "openSettings").text !== "");
                break;
            }
            case 19:
                for (const o of made) if (o) o.destroy();
                running = false;
                console.warn("RESULT", passed, "passed,", failed, "failed");
                break;
            }
        }
    }
