/*
    Goes through the assistant as a dry run (tests/run.sh): what it finds
    in the made-up system, every page and its choices, the plan they make,
    the remove mode, running the steps (one made to fail), cancelling,
    the window staying while a step runs, and signing out. With
    REBREEZE_INSTALLER_SHOTS=folder it saves a picture of every page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Installer

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property bool loggedOut: false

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
    function page() { return win.pageItem; }
    function ids(plan) { return plan.map(s => s.id); }
    function command(plan, id) {
        const s = plan.find(x => x.id === id);
        return s ? s.command.join(" ") : "";
    }
    function stepState(id) {
        const s = Installer.steps.find(x => x.id === id);
        return s ? s.state : "";
    }

    Connections {
        target: Installer
        function onLoggedOut() { test.loggedOut = true; }
    }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            // the steps of a run go through first
            if (Installer.detecting || (Installer.running && test.step >= 7)) return;
            switch (test.step++) {
            case 0: {
                // ---- what was found ----
                const sys = Installer.system;
                check("earlier installation found", sys.installed === true);
                check("accent and mode read", sys.accent === "Petrol" && sys.light === false, [sys.accent, sys.light]);
                check("sound theme read", sys.sound === "aura", sys.sound);
                check("panel widgets read", sys.taskbar === "kde" && sys.startMenu === "kde" && sys.quickSettings === "kde",
                      [sys.taskbar, sys.startMenu, sys.quickSettings]);
                check("installed apps found", JSON.stringify(sys.programs) === JSON.stringify(["files"]), sys.programs);
                check("toolbox answer", sys.toolbox === true);
                check("choices prefilled", win.accent === "Petrol" && !win.light && win.sound === "aura"
                      && win.taskbar && win.startMenu && win.quickSettings, [win.accent, win.light, win.sound]);
                check("installed app kept", JSON.stringify(win.apps) === JSON.stringify(["files"]), win.apps);
                check("welcome page", test.page().objectName === "welcomePage");
                const railStep = test.find(win.contentItem, "step-" + win.pages[0].id);
                check("step rail: entries have a name and a position", railStep !== null && railStep.Accessible.name === win.pages[0].name
                      && railStep.Accessible.description.indexOf("1") >= 0, railStep ? [railStep.Accessible.name, railStep.Accessible.description] : null);
                check("mode choice shown", test.find(test.page(), "modeCard").visible);
                check("scheme colours read", Installer.scheme("Bernstein", true).accent !== undefined
                      && Installer.scheme("Bernstein", true).name === "ReBreezeBernsteinLight");
                test.shot("1-welcome");
                // ---- remove mode ----
                win.mode = "remove";
                check("remove: three pages", win.pages.length === 3 && win.pages[1].id === "summary");
                let plan = win.plan();
                check("remove: apps, then the theme", JSON.stringify(test.ids(plan)) === JSON.stringify(["app-files", "uninstall"]), test.ids(plan));
                win.removeApps = false;
                check("remove: theme only", JSON.stringify(test.ids(win.plan())) === JSON.stringify(["uninstall"]));
                win.removeApps = true;
                win.next();
                break;
            }
            case 1: {
                check("remove: summary next", test.page().objectName === "summaryPage" && win.nextButton.text === "Remove", win.nextButton.text);
                check("remove: apps switch", test.find(test.page(), "removeAppsCard").visible);
                test.shot("2-remove");
                win.go(0);
                win.mode = "install";
                win.next();
                break;
            }
            case 2: {
                // ---- appearance ----
                check("appearance page", test.page().objectName === "lookPage");
                test.find(test.page(), "lightTile").clicked();
                test.find(test.page(), "accent-Bernstein").clicked();
                check("light chosen", win.light === true);
                check("accent chosen", win.accent === "Bernstein");
                test.shot("3-look");
                win.next();
                break;
            }
            case 3: {
                // ---- desktop ----
                check("desktop page", test.page().objectName === "desktopPage");
                const taskbar = test.find(test.page(), "taskbarCard");
                check("taskbar switch on", taskbar.enabled && taskbar.isOn);
                check("no warning yet", !test.find(test.page(), "layoutWarning").visible);
                win.replacePanels = true;
                check("panel warning", test.find(test.page(), "layoutWarning").visible);
                test.shot("4-desktop");
                win.replacePanels = false;
                win.next();
                break;
            }
            case 4: {
                // ---- apps ----
                check("apps page", test.page().objectName === "appsPage");
                check("no toolbox warning", !test.find(test.page(), "noToolbox").visible);
                check("files switch on", test.find(test.page(), "app-files").isOn);
                win.setApp("terminal", true);
                win.setApp("imageviewer", true);
                check("apps in catalogue order", JSON.stringify(win.apps) === JSON.stringify(["files", "terminal", "imageviewer"]), win.apps);
                check("defaults switch usable", test.find(test.page(), "defaultsCard").enabled);
                win.filePicker = true;
                test.shot("5-apps");
                // scrolled to the end: room below the last card
                const flick = test.page().contentItem;
                flick.contentY = flick.contentHeight - flick.height;
                const last = test.find(test.page(), "pickerCard");
                const gap = flick.height - last.mapToItem(flick, 0, last.height).y;
                check("room below the last card", flick.contentHeight > flick.height && gap >= 20, gap);
                test.shot("5-apps-end");
                win.next();
                break;
            }
            case 5: {
                // ---- summary and plan ----
                check("summary page", test.page().objectName === "summaryPage" && win.nextButton.text === "Install");
                const plan = win.plan();
                check("plan order", JSON.stringify(test.ids(plan)) === JSON.stringify(
                          ["theme", "taskbar", "startmenu", "tray", "app-files", "app-terminal", "app-imageviewer", "picker", "defaults"]), test.ids(plan));
                check("theme command", test.command(plan, "theme") === "install.sh --accent Bernstein --light --sound aura", test.command(plan, "theme"));
                check("taskbar command", test.command(plan, "taskbar") === "taskbar.sh enable");
                check("defaults command", test.command(plan, "defaults") === "tools/default-apps.sh imageviewer files terminal", test.command(plan, "defaults"));
                win.replacePanels = true;
                check("panel replaced: --layout --yes", test.command(win.plan(), "theme").endsWith("--layout --yes"));
                win.replacePanels = false;
                test.shot("6-summary");
                win.next();
                break;
            }
            case 6: {
                // ---- running ----
                check("progress page", test.page().objectName === "progressPage");
                check("running", Installer.running && Installer.steps.length === 9);
                check("rail locked", !win.backButton.visible || !win.nextButton.visible);
                win.close();
                check("window stays while running", win.visible && test.find(win.contentItem, "stillRunning").visible);
                test.shot("7-running");
                break;
            }
            case 7: {
                check("finished", Installer.finished && !Installer.running);
                check("one step failed", Installer.failedCount === 1 && test.stepState("taskbar") === "failed", Installer.steps);
                check("the others ran", Installer.steps.filter(s => s.state === "done").length === 8);
                check("output kept", Installer.log.indexOf("would run: install.sh --accent Bernstein") >= 0
                      && Installer.log.indexOf("simulated failure") >= 0);
                check("message of a step", Installer.steps[0].message.indexOf("would run") === 0, Installer.steps[0].message);
                check("title says problems", test.find(test.page(), "progressTitle").title === "Finished with problems");
                check("output opened on failure", test.find(test.page(), "logCard").expanded);
                test.shot("8-failed");
                // ---- cancelling ----
                Installer.run([{ id: "a", title: "A", command: ["install.sh"] }, { id: "b", title: "B", command: ["icons.sh", "install"] },
                               { id: "c", title: "C", command: ["tray.sh", "quick"] }]);
                Installer.cancel();
                break;
            }
            case 8: {
                check("cancel: the running step ends", test.stepState("a") === "done", Installer.steps);
                check("cancel: the rest skipped", test.stepState("b") === "skipped" && test.stepState("c") === "skipped");
                check("cancel: finished", Installer.finished && test.find(test.page(), "progressTitle").title === "Cancelled");
                // ---- all well: sign out ----
                Installer.run([{ id: "theme", title: "Theme", command: ["install.sh"] }]);
                break;
            }
            case 9: {
                check("all well", Installer.finished && Installer.failedCount === 0);
                const logout = test.find(test.page(), "logoutButton");
                check("sign out offered", logout && logout.visible);
                check("title says ready", test.find(test.page(), "progressTitle").title === "ReBreeze is ready");
                test.shot("9-done");
                logout.clicked();
                break;
            }
            case 10: {
                check("sign out asked for", test.loggedOut);
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
            }
        }
    }
}
