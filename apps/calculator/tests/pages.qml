/*
    Opens the calculator window and uses it like a person: keys typed on
    the keyboard, copy and paste, memory and history (beside and over
    the keypad), Scientific with brackets, trigonometry and an error,
    Programmer in all bases, the date calculation with its calendar, two
    converters, the navigation, the settings and the own title bar. With
    REBREEZE_CALCULATOR_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    // a number as the language writes it: "1,234.5" or "1.234,5"
    function loc(s) {
        const point = Qt.locale().decimalPoint, group = Qt.locale().groupSeparator;
        return s.replace(/[.,]/g, c => c === "." ? point : group);
    }

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(win, testOutput + "/" + name + ".png"));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = find(item.children[i], name);
            if (f) return f;
        }
        return null;
    }
    // keys as typed: {Return}, {Escape}, {F9} … for the others
    function type(keys, modifiers) {
        for (let i = 0; i < keys.length; ++i) {
            if (keys[i] === "{") {
                const end = keys.indexOf("}", i);
                const name = keys.substring(i + 1, end);
                i = end;
                TestTools.press(win, Qt["Key_" + name], modifiers || 0, name === "Return" ? "\r" : "");
                continue;
            }
            const c = keys[i];
            TestTools.press(win, c.toUpperCase().charCodeAt(0), modifiers || 0, modifiers ? "" : c);
        }
    }
    function page() { return win.pageLoader.item; }
    function number() { return Calc.display; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    readonly property var steps: [
        function () {
            check("starts in Standard", win.page === "standard" && Calc.mode === 0, win.page);
            check("key focus", win.keyRoot.activeFocus);
            const glass = win.windowGlass;
            check("window glass layer under the window", glass && glass.z < 0 && glass.wallpaper !== undefined);
            if (TestTools.env("REBREEZE_TEST_GLASS") !== "off") {
                check("glass on", Native.Glass.active && Native.Glass.blurActive, [Native.Glass.active, Native.Glass.blurActive]);
                check("mica: the wallpaper under the window", glass.mica && String(glass.wallpaper).indexOf("wallpaper.png") > 0,
                      [glass.mica, String(glass.wallpaper)]);
            }
            type("1234.5*2{Return}");
        },
        function () {
            check("typed and calculated", number() === loc("2,469"), number());
            check("expression line", Calc.expression === loc("1,234.5 × 2 ="), Calc.expression);
            type("0.1+0.2=");
        },
        function () {
            check("exact decimals", number() === loc("0.3"), number());
            type("c", Qt.ControlModifier);
            check("copy", TestTools.clipboardText() === loc("0.3"), TestTools.clipboardText());
            TestTools.setClipboardText(german ? "1.000.000,25" : "1,000,000.25");
            type("v", Qt.ControlModifier);
            check("paste", number() === loc("1,000,000.25"), number());
            type("{Escape}7");
            type("m", Qt.ControlModifier);
            type("3");
            type("p", Qt.ControlModifier);
            check("memory", Calc.memory.length === 1 && Calc.memory[0].text === "10", Calc.memory);
            type("{Escape}144@");
            check("square root key", number() === "12" && Calc.expression === "√(144)", [number(), Calc.expression]);
            type("+5{Return}");
            check("function then operator", number() === "17", number());
            type("1/0{Return}");
        },
        function () {
            check("division by zero", Calc.error && number() === (german ? "Division durch Null nicht möglich" : "Cannot divide by zero"), number());
            const add = test.find(page(), "key:op:add");
            check("operators off after an error", add && !add.enabled);
            test.shot("standard-error");
            type("{Escape}");
            check("escape clears the error", !Calc.error && number() === "0");
            type("9876*5{Return}");
            win.showPanel("history");
        },
        function () {
            check("history over the keypad", win.panelOpen && win.overlayPanel.visible);
            check("history entries", win.overlayPanel.list.count >= 3, win.overlayPanel.list.count);
            test.shot("standard-history");
            win.overlayPanel.tab = "memory";
        },
        function () {
            check("memory list", win.overlayPanel.list.count === 1, win.overlayPanel.list.count);
            test.shot("standard-memory");
            win.overlayPanel.tab = "history";
            type("{Escape}");
            check("escape closes the panel", !win.panelOpen);
            test.shot("standard");
            win.width = Kirigami.Units.gridUnit * 40;
        },
        function () {
            check("wide: history beside", win.dockedPanel.visible && !test.find(win.contentItem, "historyButton").visible);
            // a click on a result takes it back
            const list = win.dockedPanel.list;
            check("docked history", list.count >= 3, list.count);
            const at = Calc.history.findIndex(e => e.result === loc("2,469"));
            Calc.recallHistory(at);
            check("history recall", number() === loc("2,469") && Calc.expression === loc("1,234.5 × 2 ="), [number(), Calc.expression]);
            test.shot("standard-wide");
            type("2", Qt.AltModifier);
        },
        function () {
            check("Alt+2: Scientific", win.page === "scientific" && Calc.mode === 1, win.page);
            type("2+3*4{Return}");
            check("precedence", number() === "14", number());
            type("(2+3)*4=");
            check("brackets", number() === "20" && Calc.expression === "(2 + 3) × 4 =", [number(), Calc.expression]);
            Calc.angleUnit = 0;
            type("30s");
            check("sin 30°", number() === loc("0.5") && Calc.expression === "sin(30°)", [number(), Calc.expression]);
            type("{Escape}2^64=");
            check("power", number() === loc("18,446,744,073,709,551,616"), number());
            // the 2nd key changes the keys
            page().act("2nd");
            check("2nd", test.find(page(), "key:fn:cube") !== null && test.find(page(), "key:fn:sqr") === null);
            type("{Escape}(1+2");
            test.shot("scientific");
            page().act("2nd");
            type(")*p=");
            check("pi", Calc.value.startsWith("9.42477796076937971538793014983850865"), Calc.value);
            win.width = Kirigami.Units.gridUnit * 21;
            page().menu.close();
            const trig = test.find(page(), "trigMenu");
            trig.clicked();
        },
        function () {
            check("trigonometry menu", page().menu.lastIds.indexOf("fn:sin") >= 0 && page().menu.lastIds.indexOf("fn:acosh") >= 0, page().menu.lastIds);
            page().menu.close();
            type("3", Qt.AltModifier);
        },
        function () {
            check("Alt+3: Programmer", win.page === "programmer" && Calc.mode === 2);
            type("{F5}ff");
            check("hex typed", number() === "FF" && Calc.decText === "255" && Calc.binText === "1111 1111", [number(), Calc.decText, Calc.binText]);
            check("hex keys on", test.find(page(), "key:d:a").enabled);
            type("&f0={F6}");
            check("AND, then decimal", Calc.radix === 10 && number() === "240", number());
            check("hex keys off in decimal", !test.find(page(), "key:d:a").enabled);
            type("{Escape}1<3+1=");
            check("shift after addition, as in C", number() === "16", number());
            type("{Escape}(1<3)+1=");
            check("shift in brackets", number() === "9", number());
            type("{Escape}1{F9}");
            check("two's complement", Calc.hexText === "FFFF FFFF FFFF FFFF", Calc.hexText);
            type("{Escape}1234*56=");
            test.shot("programmer");
            type("{Escape}");
            type("4", Qt.AltModifier);
        },
        function () {
            check("Alt+4: date calculation", win.page === "date");
            const p = page();
            p.from = "2024-01-31";
            p.to = "2026-03-15";
            check("difference", p.difference.years === 2 && p.difference.months === 1 && p.difference.weeks === 2 && p.difference.days === 1,
                  p.difference);
            check("difference text", test.find(p, "differenceText").text
                  === (german ? "2 Jahre, 1 Monat, 2 Wochen, 1 Tag" : "2 years, 1 month, 2 weeks, 1 day"), test.find(p, "differenceText").text);
            check("total days", p.difference.totalDays === 774, p.difference.totalDays);
            test.shot("date-difference");
            test.find(p, "fromDate").clicked();
        },
        function () {
            const p = page();
            const cal = test.find(p, "fromDate").popup;
            check("calendar opens", cal.opened);
            test.shot("date-calendar");
            // R-06: the days by keyboard: arrows, Enter picks
            check("keyboard starts on the date", cal.cursor === "2024-01-31", cal.cursor);
            type("{Right}{Down}");
            check("arrow keys move the day, also into the next month", cal.cursor === "2024-02-08"
                  && test.find(cal.contentItem, "monthGrid").month === 1, [cal.cursor, test.find(cal.contentItem, "monthGrid").month]);
            type("{Left}{Up}{Up}");
            check("and back", cal.cursor === "2024-01-24", cal.cursor);
            type("{Down}{Down}{Return}");
            check("Enter picks the day and closes", p.from === "2024-02-07" && !cal.opened, [p.from, cal.opened]);
            // the date typed
            const f = test.find(p, "fromDate");
            check("typed dates are checked", f.parse("2025-12-24") === "2025-12-24" && f.parse("24.12.2025") === "2025-12-24"
                  && f.parse("2025-02-30") === "" && f.parse("tomorrow") === "" && f.parse("5.1.2026") === "2026-01-05",
                  [f.parse("2025-12-24"), f.parse("24.12.2025"), f.parse("2025-02-30"), f.parse("5.1.2026")]);
            f.clicked();
        },
        function () {
            const p = page();
            const f = test.find(p, "fromDate"), typed = test.find(f.popup.contentItem, "typedDate");
            typed.text = "31.02.2025";
            typed.accepted();
            check("an impossible date is not taken", p.from === "2024-02-07" && f.popup.opened, p.from);
            typed.text = "24.12.2025";
            typed.accepted();
            check("a typed date is taken", p.from === "2025-12-24" && !f.popup.opened, [p.from, f.popup.opened]);
            test.shot("date-typed");
        },
        function () {
            const p = page();
            p.kind = "add";
            p.from = "2026-12-09";
            p.months = 2;
            p.days = 25;
            check("adding", p.resultDate === "2027-03-06", p.resultDate);
            p.subtract = true;
            check("subtracting", p.resultDate === "2026-09-14", p.resultDate);
            test.shot("date-add");
            win.openPage("length");
        },
        function () {
            check("converter", win.page === "length" && page().category === "length");
            const p = page();
            p.setUnit(0, "cm");
            p.setUnit(1, "in");
            type("12.7");
            check("converted", p.lowerText === loc("5"), [p.upperText, p.lowerText]);
            type("{Backspace}{Backspace}");
            check("backspace", p.upperText === "12" && p.lowerText === loc("4.724409448818898"), [p.upperText, p.lowerText]);
            p.activate(1);
            type("{Escape}100");
            check("other side typed", p.upperText === "254", p.upperText);
            test.shot("converter-length");
            win.openPage("temperature");
        },
        function () {
            const p = page();
            p.setUnit(0, "c");
            p.setUnit(1, "f");
            type("100");
            check("100 °C", p.lowerText === "212", p.lowerText);
            type("{F9}");
            check("-100 °C", p.lowerText === "-148", p.lowerText);
            test.shot("converter-temperature");
            win.nav.open();
        },
        function () {
            check("navigation open", win.nav.opened);
            check("all pages in the navigation", test.find(win.nav, "nav:programmer") && test.find(win.nav, "nav:angle") && test.find(win.nav, "nav:settings"));
            if (german) check("German navigation", test.find(win.nav, "nav:scientific").text === "Wissenschaftlich", test.find(win.nav, "nav:scientific").text);
            test.shot("navigation");
            test.find(win.nav, "nav:settings").clicked();
        },
        function () {
            check("settings", win.page === "settings" && !win.nav.opened);
            test.shot("settings");
            Config.ownTitleBar = true;
        },
        function () {
            check("own title bar", win.ownFrame && win.reframed === 1 && test.find(win.contentItem, "titleBar").visible);
            win.openPage("standard");
            type("{Escape}355/113=");
        },
        function () {
            check("own frame, standard", number() === loc("3.141592920353982"), number());
            test.shot("own-titlebar");
            Config.ownTitleBar = false;
        },
        function () {
            check("system title bar again", !win.ownFrame && win.reframed === 2);
            check("the page is remembered", Config.page === "standard");
        },
    ]

    Timer {
        interval: 900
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
