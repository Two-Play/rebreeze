/*
    Opens the storage window on the test world (tests/fixture.sh) and uses
    it like a person: the overview with its disks, breakdown and largest
    files ("Show in Files"), the clean-up with its confirmations (Cancel
    removes nothing), a clean-up of the person's own files and one that
    needs administrator rights (the fake pkexec only writes down), the
    snapshots (made by hand stays unchosen, the timeline limits), and the
    automatic clean-up. With REBREEZE_STORAGE_SHOTS=folder it saves a
    picture of each step. Run it with tests/run.sh window.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Storage

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int waited: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    readonly property string dir: TestTools.env("STORAGE_TEST_DIR")
    readonly property string home: dir + "/home"
    property var cleanedIds: []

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
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const f = find(kids[i], name);
            if (f) return f;
        }
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) {
            const f = find(item.contentItem, name);
            if (f) return f;
        }
        return null;
    }
    function page() { return win.pageLoader.item; }
    function fakeLog() { return TestTools.read(dir + "/fake.log"); }
    function tr(en, de) { return german ? de : en; }
    function busy() {
        return Storage.scanning || Storage.cleaning !== "" || Storage.categories.some(c => c.state === "scanning" || c.state === "cleaning");
    }
    function scrollToEnd() {
        const p = page();
        p.contentItem.contentY = Math.max(0, p.contentHeight - p.height);
    }

    Connections {
        target: Storage
        function onCleaned(id, ok, freed, count, message) { test.cleanedIds = test.cleanedIds.concat([id + ":" + ok]); }
    }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    // a step returns false to be asked again (waiting for a scan)
    readonly property var steps: [
        // ---- overview ---------------------------------------------------------------------
        function () {
            if (busy()) return false;
            check("starts on the overview", win.page === "overview" && page().objectName === "overviewPage", win.page);
            check("test mode", Storage.testMode);
            check("four disks, / and /home one", Storage.volumes.length === 4 && Storage.volumes[0].mountPoints.join(",") === "/,/home",
                  Storage.volumes.map(v => v.mountPoints.join(",")));
            check("low space (8 %)", Storage.spaceLevel === 1 && find(page(), "lowSpaceNotice").visible, Storage.spaceLevel);
            const docs = Storage.breakdown.find(p => p.id === "documents");
            check("documents measured", docs && docs.bytes === 304 * 1024, docs);
            const used = Storage.breakdown.reduce((s, p) => s + p.bytes, 0);
            check("breakdown adds up to the used space", used === Storage.systemUsed, [used, Storage.systemUsed]);
            // the session itself writes caches into the test home: among the largest
            check("large folders", Storage.largeFolders.some(f => f.path === home + "/Projects"), Storage.largeFolders.map(f => f.path));
            check("large files", Storage.largeFiles.some(f => f.name === "bigold.bin"), Storage.largeFiles.map(f => f.name));
            if (german) {
                check("German navigation", find(win.sidebar, "nav-overview").text === "Übersicht", find(win.sidebar, "nav-overview").text);
                check("German free text", find(page(), "freeText").text.indexOf("frei") >= 0, find(page(), "freeText").text);
            }
            test.shot("overview");
            return true;
        },
        function () {
            scrollToEnd();
            return true;
        },
        function () {
            test.shot("overview-largest");
            const row = find(page(), "folder-" + Storage.largeFolders.slice(0, 8).findIndex(f => f.path === home + "/Projects"));
            find(row, "showButton").clicked();
            check("show in Files", Storage.lastShown === home + "/Projects", Storage.lastShown);
            win.openPage("cleanup");
            return true;
        },
        // ---- clean-up -----------------------------------------------------------------------
        function () {
            if (busy()) return false;
            check("clean-up page", page().objectName === "cleanupPage");
            const trash = page().cardOf("trash");
            check("Trash measured", trash.category.state === "ready" && trash.category.items.length === 4, trash.category.items.length);
            check("caches: the one in use stays", page().cardOf("caches").category.items.some(i => i.key === "mesa_shader_cache" && i.kept));
            check("downloads: nothing chosen at first", page().cardOf("downloads").category.selectedCount === 0);
            check("duplicates: not looked for yet", page().cardOf("duplicates").category.state === "notScanned");
            check("Docker Desktop only shown", !find(page().cardOf("dockervm"), "cleanButton").visible);
            test.shot("cleanup");
            page().cardOf("caches").expanded = true;
            return true;
        },
        function () {
            test.shot("cleanup-caches");
            // asked first: Cancel removes nothing
            find(page().cardOf("caches"), "cleanButton").clicked();
            return true;
        },
        function () {
            const d = page().confirm;
            check("asks before deleting", d.visible && d.category.id === "caches", d.visible);
            check("says it cannot be undone", d.text.indexOf(tr("cannot be undone", "nicht rückgängig")) >= 0, d.text);
            test.shot("confirm-caches");
            d.reject();
            return true;
        },
        function () {
            check("Cancel removes nothing", TestTools.exists(home + "/.cache/JetBrains/IntelliJIdea2024.3/index") && Storage.cleaning === "");
            find(page().cardOf("caches"), "cleanButton").clicked();
            return true;
        },
        function () {
            page().confirm.accept();
            return true;
        },
        function () {
            if (busy() || test.cleanedIds.indexOf("caches:true") < 0) return false;
            check("caches cleaned", !TestTools.exists(home + "/.cache/JetBrains") && !TestTools.exists(home + "/.cache/pip"));
            check("the cache in use stays", TestTools.exists(home + "/.cache/mesa_shader_cache/x"));
            check("nothing outside the home", TestTools.exists(dir + "/outside/precious.txt"));
            check("a message says what was freed", win.toast.visible && win.toast.text.length > 0, win.toast.text);
            test.shot("cleaned-caches");
            // something that needs the administrator: the package cache
            page().cardOf("dnf").expanded = true;
            find(page().cardOf("dnf"), "cleanButton").clicked();
            return true;
        },
        function () {
            const d = page().confirm;
            check("asks for the password first", d.visible && d.text.indexOf(tr("administrator password", "Administratorpasswort")) >= 0, d.text);
            d.accept();
            return true;
        },
        function () {
            if (busy() || test.cleanedIds.indexOf("dnf:true") < 0) return false;
            const l = fakeLog();
            check("through the elevation helper", l.indexOf("pkexec dnf clean all\n[root] dnf clean all") >= 0, l);
            check("never without it", l.indexOf("REFUSED") < 0, l);
            test.shot("cleaned-dnf");
            // duplicates, found on request, sent to the Trash
            find(page().cardOf("duplicates"), "findButton").clicked();
            return true;
        },
        function () {
            if (busy()) return false;
            const dup = page().cardOf("duplicates").category;
            check("duplicates found", dup.state === "ready" && dup.items.length === 3 && dup.selectedCount === 2, [dup.state, dup.items.length]);
            page().cardOf("duplicates").expanded = true;
            page().contentItem.contentY = page().cardOf("duplicates").y;
            return true;
        },
        function () {
            test.shot("duplicates");
            win.openPage("snapshots");
            return true;
        },
        // ---- snapshots ----------------------------------------------------------------------
        function () {
            if (busy()) return false;
            const cat = Storage.category("snapshots");
            check("snapshots read", cat.state === "ready" && cat.items.length === 9, [cat.state, cat.items.length]);
            check("two configurations, as snapper names them", page().configs.map(c => c.config).join(",") === "conf,home");
            const manual = find(page(), "snap-conf:1");
            check("made by hand: not chosen", manual && !find(manual, "check").checked, manual !== null);
            check("made by hand: marked", manual && find(manual, "tag").children[0].text === tr("Made by hand", "Von Hand"),
                  manual ? find(manual, "tag").children[0].text : "");
            check("timeline: chosen", find(find(page(), "snap-conf:4"), "check").checked);
            test.shot("snapshots");
            find(page(), "deleteSnapshots").clicked();
            return true;
        },
        function () {
            const d = page().confirm;
            check("asks before deleting snapshots", d.visible && d.items.length === 5 && d.manual === 0, [d.visible, d.items.length]);
            test.shot("confirm-snapshots");
            d.accept();
            return true;
        },
        function () {
            if (busy() || test.cleanedIds.indexOf("snapshots:true") < 0) return false;
            const l = fakeLog();
            check("snapshots deleted through the helper", l.indexOf("[root] snapper -c conf delete --sync 4 5 6") >= 0 && l.indexOf("[root] snapper -c home delete --sync 2 3") >= 0, l);
            check("never a configuration called root", l.indexOf("-c root") < 0);
            check("the ones made by hand stay", Storage.category("snapshots").items.some(i => i.key === "conf:1"));
            const conf = find(page(), "config-conf");
            find(conf, "suggestLimits").clicked();
            return true;
        },
        function () {
            const conf = find(page(), "config-conf");
            check("suggested limits", find(conf, "limit-hourly").value === 5 && find(conf, "limit-daily").value === 7);
            find(conf, "applyLimits").clicked();
            return true;
        },
        function () {
            const l = fakeLog();
            if (l.indexOf("set-config") < 0 && ++test.waited < 20) return false;
            check("limits through the helper", l.indexOf("[root] snapper -c conf set-config TIMELINE_LIMIT_HOURLY=5 TIMELINE_LIMIT_DAILY=7") >= 0, l);
            test.shot("snapshots-after");
            win.openPage("automatic");
            return true;
        },
        // ---- automatic --------------------------------------------------------------------
        function () {
            check("automatic page", page().objectName === "automaticPage");
            check("off at first", !Config.get("Auto/Enabled"));
            check("downloads rule off", !Config.get("Auto/DownloadsRule"));
            check("timer not installed here", find(page(), "timerNotice").visible);
            find(page(), "autoEnabled").switched(true);
            check("turned on", Config.get("Auto/Enabled") === true);
            test.shot("automatic");
            find(page(), "runNow").clicked();
            return true;
        },
        function () {
            const d = page().runConfirm;
            check("asks before running the rules", d.visible && d.text.indexOf("30") >= 0, d.text);
            test.shot("confirm-rules");
            d.accept();
            return true;
        },
        function () {
            if (find(page(), "lastRun").last <= 0 || busy()) return false;
            check("ran", find(page(), "lastRun").text !== tr("Not run yet", "Noch nicht gelaufen"));
            check("the Trash older than 30 days emptied", !TestTools.exists(home + "/.local/share/Trash/files/old.txt")
                  && TestTools.exists(home + "/.local/share/Trash/files/recent.txt"));
            check("still nothing outside the home", TestTools.exists(dir + "/outside/precious.txt"));
            Config.set("Auto/Enabled", false);
            win.width = 700;
            return true;
        },
        function () {
            check("narrow: symbols only", win.sidebar.collapsed);
            win.width = 1100;
            win.openPage("overview");
            return true;
        }
    ]

    Timer {
        interval: 500
        running: test.win !== null
        repeat: true
        onTriggered: {
            if (test.step >= test.steps.length) {
                stop();
                console.warn("RESULT", test.passed, "passed", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                return;
            }
            let done = false;
            try {
                done = test.steps[test.step]();
            } catch (e) {
                test.check("step " + test.step + " ran", false, e.toString());
                done = true;
            }
            if (done !== false) {
                test.step++;
                test.waited = 0;
            } else if (++test.waited > 120) {
                test.check("step " + test.step + " finished in time", false);
                test.step++;
                test.waited = 0;
            }
        }
    }
}
