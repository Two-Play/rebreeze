/*
    Opens the terminal window and uses it: a command and its output,
    colours, copy and paste, find, the context menu, the font size, a
    second tab with a full-screen program, closing tabs, the question
    before closing a running program, and the settings; at the end the
    review fixes (titles, tabs that end, closing the others, thirty tabs,
    the environment of the shell). With
    REBREEZE_TERMINAL_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Terminal
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property real cellHeight: 0
    property string login: ""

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
    property int tabsBefore: 0
    property int uid1: 0
    property int uid2: 0
    // is the tab in the visible part of the tab row (left of + and ⌄)?
    function visibleCheck(name, i) {
        const strip = win.tabStrip, t = strip.tabAt(i), plus = find(strip, "newTab");
        const r = t ? t.mapToItem(strip, 0, 0) : null;
        const p = plus ? plus.mapToItem(strip, 0, 0) : null;
        const ok = r && p && r.x >= -1 && r.x + t.width <= p.x + 1 && p.x + plus.width <= strip.width + 1 && plus.visible;
        check(name, !!ok, r && p ? { tabX: r.x, tabW: t.width, plusX: p.x, plusW: plus.width, strip: strip.width } : null);
    }
    function page() { return win.currentPage; }
    function view() { return win.currentPage ? win.currentPage.view : null; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: {
            const v = test.view();
            switch (test.step++) {
            case 0:
                check("one tab", win.tabs.count === 1, win.tabs.count);
                check("shell runs", v && v.running);
                check("size in cells", v && v.columns > 40 && v.rows > 10, v ? [v.columns, v.rows] : null);
                // the shell chosen in the settings wins over the default
                check("chosen shell wins", Config.effectiveShell === "/bin/bash" && v.foregroundProcess() === "bash",
                      [Config.effectiveShell, v.foregroundProcess()]);
                v.sendText("cd Projekte && echo hello-$((40+2))\r");
                break;
            case 1: {
                // the see-through layer of ReBreeze.Ui (draws Mica), not the
                // bare KWin request of ReBreeze.Ui.Native
                const glass = win.windowGlass;
                check("window glass layer under the window", glass && glass.parent !== null && glass.z < 0 && glass.wallpaper !== undefined,
                      glass ? String(glass) : null);
                if (TestTools.env("REBREEZE_TEST_GLASS") !== "off") {
                    check("glass on", Native.Glass.active && Native.Glass.blurActive, [Native.Glass.active, Native.Glass.blurActive]);
                    check("mica: the wallpaper under the window", glass && glass.mica && String(glass.wallpaper).indexOf("wallpaper.png") > 0,
                          glass ? [glass.mica, String(glass.wallpaper)] : null);
                }
            }
                check("command output", v.screenText().indexOf("hello-42") >= 0, v.screenText());
                check("tab title", win.tabs.get(0).title !== "", win.tabs.get(0).title);
                v.sendText("clear; ls --color=always; printf '\\e[1;34mblue \\e[0;32mgreen \\e[33myellow \\e[31mred\\e[0m  \\e[7m reverse \\e[0m \\e[4munderline\\e[0m \\e[3mitalic\\e[0m\\n'; "
                           + "for i in $(seq 16 51); do printf \"\\e[48;5;${i}m  \"; done; printf '\\e[0m\\n'; "
                           + "printf '\\e[38;2;255;120;0mtrue colour\\e[0m  ┌─┬─┐ ╭──╮ ═║ █▓▒░▄▀ äöü ß 中文\\n'; echo hello-$((40+2))\r");
                break;
            case 2:
                check("ls shows files", v.screenText().indexOf("README.md") >= 0, v.screenText());
                test.shot("terminal");
                v.selectAll();
                check("selection", v.hasSelection);
                v.copy();
                check("copy", TestTools.clipboardText().indexOf("hello-42") >= 0, TestTools.clipboardText());
                v.clearSelection();
                TestTools.setClipboardText("echo pasted-$((6*7))");
                v.paste();
                v.sendText("\r");
                break;
            case 3:
                check("paste", v.screenText().indexOf("pasted-42") >= 0, v.screenText());
                test.page().openFind();
                test.find(test.page(), "findField").text = "pasted";
                break;
            case 4:
                check("find", v.matchCount >= 2 && v.matchIndex === v.matchCount, [v.matchCount, v.matchIndex]);
                test.page().findBar.next(false);
                check("find goes up", v.matchIndex === v.matchCount - 1, v.matchIndex);
                test.shot("find");
                test.page().findBar.close();
                check("find closed", v.matchCount === 0 && !test.page().findBar.visible);
                test.page().openContextMenu(v.width / 2, v.height / 3);
                if (testOutput !== "") console.warn("SHOT", "contextmenu", test.page().contextMenu.saveImage(testOutput + "/contextmenu.png"));
                break;
            case 5: {
                const menu = test.page().contextMenu;
                check("context menu", ["copy", "paste", "find", "newTab", "settings"].every(id => menu.lastIds.indexOf(id) >= 0), menu.lastIds);
                menu.close();
                test.cellHeight = v.cellHeight;
                Config.fontSize = Config.fontSize + 4;
                break;
            }
            case 6:
                check("font size grows", v.cellHeight > test.cellHeight, [test.cellHeight, v.cellHeight]);
                test.shot("bigger");
                Config.fontSize = Config.fontSize - 4;
                win.newTab("", "");
                break;
            case 7:
                check("second tab", win.tabs.count === 2 && win.currentIndex === 1, [win.tabs.count, win.currentIndex]);
                check("new shell", v.running && v !== win.pageAt(0).view);
                v.sendText("printf '\\e[?1049h\\e[2J\\e[H\\e[7m full screen \\e[0m\\n'; sleep 2; printf '\\e[?1049l'\r");
                break;
            case 8:
                check("alternate screen", v.altScreen && v.screenText().indexOf("full screen") >= 0, v.screenText());
                test.shot("two-tabs");
                break;
            case 9:
                check("back from the alternate screen", !v.altScreen && /test@rebreeze:~\$ *$/.test(v.screenText()), v.screenText());
                v.sendText("exit\r");
                break;
            case 10:
                check("exit closes the tab", win.tabs.count === 1 && win.currentIndex === 0, win.tabs.count);
                win.openSettings();
                break;
            case 11:
                check("settings tab", win.tabs.count === 2 && win.tabs.get(1).kind === "settings");
                check("shell choice", test.find(win.currentPage, "shellCard") !== null);
                test.shot("settings");
                win.openSettings();
                check("settings only once", win.tabs.count === 2);
                const sp = test.find(win.currentPage, "settingsScroll");
                sp.contentItem.contentY = sp.contentItem.contentHeight - sp.height;
                break;
            case 12:
                test.shot("settings-bottom");
                win.closeTab(1, false);
                check("settings closed", win.tabs.count === 1);
                win.pageAt(0).view.sendText("sleep 30\r");
                break;
            case 13:
                check("running program seen", test.page().hasRunningProcess(), v.foregroundProcess());
                win.closeTab(0, false);
                break;
            case 14: {
                check("asks before closing", win.tabs.count === 1 && win.closeQuestion.opened);
                test.shot("ask-close");
                win.closeQuestion.close();
                // Ctrl+C ends sleep
                v.sendText("\x03");
                break;
            }
            case 15:
                check("program ended", !test.page().hasRunningProcess(), v.foregroundProcess());
                check("system title bar at first", (win.flags & Qt.FramelessWindowHint) === 0 && win.corners === 0);
                // the own title bar: the window is made anew without the system's frame
                Config.ownTitleBar = true;
                break;
            case 16: {
                check("own title bar", (win.flags & Qt.FramelessWindowHint) !== 0 && win.visible && win.reframed === 1, [win.flags, win.reframed]);
                check("rounded corners", win.corners > 0, win.corners);
                const buttons = test.find(win.contentItem, "windowButtons");
                check("window buttons", buttons !== null && buttons.visible);
                check("shell survives the new frame", v.running && win.tabs.count === 1);
                test.shot("titlebar");
                win.openSettings();
                break;
            }
            case 17: {
                const card = test.find(win.currentPage, "titleBarCard");
                check("title bar switch", card !== null && card.isOn);
                // the sliders of the library (ReBreeze.Style) in view
                const sizeCard = test.find(win.currentPage, "fontSizeCard");
                const sp = test.find(win.currentPage, "settingsScroll");
                sp.contentItem.contentY = sizeCard.mapToItem(sp.contentItem.contentItem, 0, 0).y - Kirigami.Units.gridUnit * 6;
                test.shot("titlebar-settings");
                // back to the system's frame, from the switch
                card.switched(false);
                break;
            }
            case 18: {
                check("system title bar again", (win.flags & Qt.FramelessWindowHint) === 0 && win.visible && win.reframed === 2 && win.corners === 0,
                      [win.flags, win.reframed]);
                const buttons = test.find(win.contentItem, "windowButtons");
                check("no own window buttons", buttons !== null && !buttons.visible);
                test.shot("systembar-settings");
                break;
            }
            case 19:
                // the system's default shell of the test user (passwd entry)
                if (TestTools.env("REBREEZE_TEST_FAKE_PASSWD") !== "1") {
                    test.step = 22;
                    break;
                }
                test.login = TestTools.env("REBREEZE_TEST_LOGIN_SHELL");
                check("login shell from the passwd entry", Config.loginShell === test.login, [Config.loginShell, test.login]);
                check("login shell in the list", Config.shells.some(s => s.value === test.login), Config.shells.map(s => s.value));
                Config.defaultShell = "";
                check("default without a choice", Config.effectiveShell === test.login, Config.effectiveShell);
                win.closeTab(win.currentIndex, true);
                win.newTab("", "");
                break;
            case 20: {
                const name = test.login.substring(test.login.lastIndexOf("/") + 1);
                check("new tab starts the default shell", v.running && v.foregroundProcess() === name, v.foregroundProcess());
                check("its prompt", v.screenText().indexOf("test@rebreeze") >= 0, v.screenText());
                test.shot("default-shell");
                win.tabStrip.openMoreMenu();
                const menu = win.tabStrip.moreMenu;
                check("shell menu lists the default", menu.lastIds.indexOf("shell:" + test.login) >= 0, menu.lastIds);
                if (testOutput !== "") console.warn("SHOT", "shell-menu", menu.saveImage(testOutput + "/shell-menu.png"));
                menu.close();
                win.openSettings();
                break;
            }
            case 21: {
                const card = test.find(win.currentPage, "shellCard");
                const entry = card.model.find(e => e.value === test.login);
                check("settings mark the default", card.value === test.login && entry && entry.text.indexOf("(") > 0, entry ? entry.text : null);
                test.shot("default-shell-settings");
                break;
            }
            // ---- the review fixes (X-02 … X-14): from one terminal tab ----
            case 22:
                // only one terminal tab (and no settings), whatever the steps before left
                for (let i = win.tabs.count - 1; i >= 0; --i)
                    if (win.tabs.get(i).kind === "settings") win.closeTab(i, true);
                while (win.tabs.count > 1) win.closeTab(win.tabs.count - 1, true);
                win.activate(0);
                break;
            case 23:
                check("one terminal tab", win.tabs.count === 1 && win.tabs.get(0).kind === "terminal", win.tabs.count);
                test.view().forceActiveFocus();
                // X-09: SHELL, and none of this program's test switches in the shell; X-02: a title with markup
                test.view().sendText("echo \"SHELLVAR=[$SHELL] SWITCH=[${REBREEZE_TERMINAL_TEST-none}]\"; printf '\\033]0;<b>bold</b>\\a'\r");
                break;
            case 24: {
                const v = test.view();
                check("X-09 SHELL is the shell that was started, and no REBREEZE_ variable", v.screenText().indexOf("SHELLVAR=[/bin/bash] SWITCH=[none]") >= 0, v.screenText());
                check("X-02 the title is kept as text", win.tabs.get(0).title === "<b>bold</b>", win.tabs.get(0).title);
                const tab = win.tabStrip.tabAt(0);
                let label = null;
                for (const c of tab.contentItem.children) if (c.text === "<b>bold</b>") label = c;
                check("X-02 the tab shows it as plain text", label !== null && label.textFormat === Text.PlainText, label ? label.textFormat : null);
                check("X-02 window title too", win.title === "<b>bold</b>", win.title);
                // control and direction characters are dropped from a title
                v.sendText("printf '\\033]0;ev\\001il\\342\\200\\256dir\\a'\r");
                break;
            }
            case 25: {
                const v = test.view();
                check("X-02 control and direction characters left out of the title", win.tabs.get(0).title === "evildir", win.tabs.get(0).title);
                check("X-05 the terminal has the Terminal role and a name", v.Accessible.role === Accessible.Terminal && v.Accessible.name === "evildir",
                      [v.Accessible.role, v.Accessible.name]);
                // X-08: the window's own shortcuts get Ctrl+Page Up/Down (and the others), the program gets the rest
                check("X-08 Ctrl+Page Down/Up go to the window", TestTools.shortcutPasses(v, Qt.Key_PageDown, Qt.ControlModifier)
                      && TestTools.shortcutPasses(v, Qt.Key_PageUp, Qt.ControlModifier));
                check("X-08 Ctrl+Tab and Ctrl+Shift+T too", TestTools.shortcutPasses(v, Qt.Key_Tab, Qt.ControlModifier)
                      && TestTools.shortcutPasses(v, Qt.Key_T, Qt.ControlModifier | Qt.ShiftModifier));
                check("X-08 Ctrl+C and Ctrl+Left stay with the program", !TestTools.shortcutPasses(v, Qt.Key_C, Qt.ControlModifier)
                      && !TestTools.shortcutPasses(v, Qt.Key_Left, Qt.ControlModifier) && !TestTools.shortcutPasses(v, Qt.Key_PageUp, Qt.ShiftModifier));
                check("X-13 Config.shellName is gone", Config.shellName === undefined);
                // X-14: Shift+Insert pastes the selection
                TestTools.setPrimaryText("echo sel-$((3*5))");
                v.forceActiveFocus();
                TestTools.key(win, Qt.Key_Insert, Qt.ShiftModifier);
                v.sendText("\r");
                break;
            }
            case 26:
                check("X-14 Shift+Insert pastes the selection", test.view().screenText().indexOf("sel-15") >= 0, test.view().screenText());
                // X-06: a program that ends with an error code closes its tab
                test.tabsBefore = win.tabs.count;
                win.newTab("/bin/sh", "", ["-c", "exit 3"]);
                break;
            case 27:
                check("X-06 exit code 3 closes the tab", win.tabs.count === test.tabsBefore, win.tabs.count);
                // 127 (could not run): stays, with the message
                win.newTab("/bin/sh", "", ["-c", "exit 127"]);
                break;
            case 28: {
                const page = test.page();
                check("X-06 code 127 keeps the tab with a message", win.tabs.count === test.tabsBefore + 1 && page.ended
                      && page.view.screenText().indexOf("code 127") >= 0, [win.tabs.count, page.ended, page.view.screenText()]);
                test.shot("ended-127");
                page.view.forceActiveFocus();
                TestTools.key(win, Qt.Key_Return);
                break;
            }
            case 29:
                check("X-06 Enter closes it", win.tabs.count === test.tabsBefore, win.tabs.count);
                // killed by a signal (SIGKILL: code 137): stays
                win.newTab("/bin/sh", "", ["-c", "kill -9 $$"]);
                break;
            case 30: {
                const page = test.page();
                check("X-06 killed by a signal keeps the tab", win.tabs.count === test.tabsBefore + 1 && page.ended
                      && page.view.screenText().indexOf("code 137") >= 0, [win.tabs.count, page.ended, page.view.screenText()]);
                page.view.forceActiveFocus();
                TestTools.key(win, Qt.Key_Escape);
                break;
            }
            case 31:
                check("X-06 Escape closes it", win.tabs.count === test.tabsBefore, win.tabs.count);
                // X-14: the message for a program that is not there is translated
                win.newTab("/nonexistent/program", "");
                break;
            case 32: {
                const page = test.page();
                check("X-14 not found: translated message, tab stays", page.ended && page.view.screenText().indexOf(i18n("%1: not found", "/nonexistent/program")) >= 0,
                      [page.ended, page.view.screenText()]);
                win.closeTab(win.currentIndex, true);
                // X-12, X-07, X-04: three tabs, the second runs a program that is no shell
                win.newTab("/bin/sleep", "", ["30"]);
                win.newTab("/bin/sh", "");
                break;
            }
            case 33: {
                check("three tabs", win.tabs.count === 3, win.tabs.count);
                check("X-12 a program started with -e that is no shell counts as running", win.pageAt(1).hasRunningProcess(), win.pageAt(1).view.foregroundProcess());
                check("X-12 idle shells do not", !win.pageAt(0).hasRunningProcess() && !win.pageAt(2).hasRunningProcess());
                test.uid1 = win.tabs.get(1).uid;
                test.uid2 = win.tabs.get(2).uid;
                // X-07: the question names the tab by its uid: another tab closes meanwhile
                win.closeTab(1, false);
                check("X-07 asks before closing it", win.closeQuestion.visible && win.closeQuestion.tabUid === test.uid1 && win.closeQuestion.title === i18n("Close this tab?"),
                      [win.closeQuestion.visible, win.closeQuestion.tabUid]);
                win.closeTab(0, true);
                break;
            }
            case 34:
                check("X-07 the tab moved up while asking", win.tabs.count === 2 && win.tabs.get(0).uid === test.uid1, win.tabs.count);
                win.closeQuestion.accept();
                check("X-07 accepting closes the tab that was asked about, not the one now at its old place",
                      win.tabs.count === 1 && win.tabs.get(0).uid === test.uid2, [win.tabs.count, win.tabs.get(0).uid, test.uid2]);
                // X-04: with a running program in another tab and a settings tab
                win.newTab("/bin/sleep", "", ["30"]);
                win.newTab("/bin/sh", "");
                win.openSettings();
                break;
            case 35:
                check("four tabs", win.tabs.count === 4 && win.tabs.get(3).kind === "settings", win.tabs.count);
                win.closeOtherTabs(0, false);
                break;
            case 36: {
                const q = win.closeQuestion;
                check("X-04 closing the others asks when a program runs", q.opened && win.tabs.count === 4 && q.keepUid === win.tabs.get(0).uid
                      && q.title === i18n("Close the other tabs?") && q.text === i18np("A program is still running in one of them and will be ended.",
                                                                                      "Programs are still running in %1 of them and will be ended.", 1), [q.opened, win.tabs.count, q.title, q.text]);
                test.shot("ask-close-others");
                q.reject();
                break;
            }
            case 37:
                check("X-04 refusing closes nothing", win.tabs.count === 4, win.tabs.count);
                win.closeOtherTabs(0, false);
                break;
            case 38:
                win.closeQuestion.accept();
                check("X-04 accepting closes the other terminals, the settings tab stays", win.tabs.count === 2
                      && win.tabs.get(0).kind === "terminal" && win.tabs.get(1).kind === "settings", [win.tabs.count, win.tabs.get(1).kind]);
                break;
            case 39:
                // nothing running now: no question; from the settings tab all terminals go
                check("X-04 the question is gone", !win.closeQuestion.visible, win.closeQuestion.visible);
                win.closeOtherTabs(1, false);
                check("X-04 without a running program there is no question", !win.closeQuestion.visible && win.tabs.count === 1 && win.tabs.get(0).kind === "settings",
                      [win.closeQuestion.visible, win.tabs.count]);
                win.newTab("", "");
                win.closeTab(0, true);
                break;
            case 40:
                // X-10: many tabs
                check("one tab again", win.tabs.count === 1 && win.tabs.get(0).kind === "terminal", win.tabs.count);
                for (let i = 0; i < 29; ++i) win.newTab("/bin/sh", "");
                break;
            case 41:
                check("30 tabs", win.tabs.count === 30 && win.currentIndex === 29, [win.tabs.count, win.currentIndex]);
                check("X-10 the row overflows: tabs stay at their smallest width", win.tabStrip.tabsOverflow > 0, win.tabStrip.tabsOverflow);
                test.visibleCheck("X-10 the last (active) tab is in view", 29);
                test.shot("many-tabs-last");
                win.activate(0);
                break;
            case 42:
                test.visibleCheck("X-10 the first tab is in view when it is active", 0);
                win.activate(14);
                break;
            case 43:
                test.visibleCheck("X-10 a tab in the middle is in view when it is active", 14);
                test.shot("many-tabs-middle");
                test.find(win.tabStrip, "newTab").clicked();
                break;
            case 44:
                check("X-10 + opens a tab at the end", win.tabs.count === 31 && win.currentIndex === 30, [win.tabs.count, win.currentIndex]);
                test.visibleCheck("X-10 and it is in view", 30);
                win.closeOtherTabs(win.currentIndex, true);
                break;
            case 45:
                check("closed the others again", win.tabs.count === 1, win.tabs.count);
                win.openSettings();
                break;
            case 46: {
                // X-14: the shortcut list
                const labels = [];
                const walk = item => { if (!item) return; if (item.label !== undefined && typeof item.label === "string") labels.push(item.label); for (const c of item.children) walk(c); };
                walk(win.currentPage);
                check("X-14 the shortcut list has the two new entries", labels.indexOf(i18n("Paste the selection")) >= 0
                      && labels.indexOf(i18n("Next and previous tab (alternative)")) >= 0, labels);
                break;
            }
            case 47:
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                win.quitting = true;
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
