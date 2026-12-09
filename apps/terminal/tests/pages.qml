/*
    Opens the terminal window and uses it: a command and its output,
    colours, copy and paste, find, the context menu, the font size, a
    second tab with a full-screen program, closing tabs, the question
    before closing a running program, and the settings. With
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
            case 22:
            case 23:
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                win.quitting = true;
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
