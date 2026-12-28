/*
    The "Update" page: every setting goes into the private configuration
    and is read back the way the store reads it (the next check), the
    state (last check, last install, a restart that is due, an update
    waiting for the restart), pausing and the history from dnf and from
    PackageKit. Needs the cut-off session with the made-up PackageKit:

      REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_PACKAGEKIT=1 \
      REBREEZE_TEST_QML=tests/updates.qml apps/settings/tests/run.sh BUILD/rebreeze-settings

    With REBREEZE_SETTINGS_SHOTS=folder it saves pictures of the page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import ReBreeze.Settings
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win
    width: 1200
    height: 900
    visible: true

    property int failed: 0
    property int passed: 0
    property var steps: []
    property var page: null
    readonly property string rc: "PlasmaDiscoverUpdates"
    readonly property date today: { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
    property var entry: null
    property var checkedAt: null

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function find(root, name) {
        if (!root) return null;
        if (root.objectName === name) return root;
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        for (const k of kids) {
            const r = find(k, name);
            if (r) return r;
        }
        return null;
    }
    function shot(name) {
        const dir = Sys.run("printenv", ["REBREEZE_SETTINGS_SHOTS"]).trim();
        if (dir !== "" && page) stage.grabToImage(r => r.saveToFile(dir + "/" + name + ".png"));
    }
    function scrollTo(name) {
        const item = find(page, name);
        const flick = page.contentItem;
        const p = item.mapToItem(flick.contentItem, 0, 0);
        flick.contentY = Math.max(0, Math.min(p.y - 40, flick.contentHeight - flick.height));
    }
    function read(group, key, fallback) { return Sys.read(rc, group, key, fallback); }
    function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    property int tries: 0
    function waitFor(ok, tries) {
        if (ok() || win.tries >= tries) { win.tries = 0; return true; }
        win.tries++;
        runner.index--;
        return false;
    }

    // the page on what the window draws behind it in the app (for the pictures)
    Rectangle {
        id: stage
        anchors.fill: parent
        color: Style.content
    }

    Timer {
        id: runner
        interval: 700
        repeat: true
        running: true
        property int index: 0
        onTriggered: {
            if (index >= win.steps.length) {
                stop();
                console.warn("RESULT", win.passed, "passed,", win.failed, "failed");
                Qt.exit(win.failed > 0 ? 1 : 0);
                return;
            }
            try {
                win.steps[index]();
            } catch (e) {
                win.check("step " + index, false, String(e));
            }
            index++;
        }
    }

    Component.onCompleted: steps = [
        () => {
            const c = Qt.createComponent("qrc:/qml/UpdatesPage.qml");
            page = c.createObject(stage, { width: win.width, height: win.height });
            check("page loads", page !== null, c.errorString());
        },
        () => waitFor(() => !Updates.historyLoading && Updates.history.length > 0, 10),
        () => {
            // ---- the state ------------------------------------------------
            const ago = (Date.now() - Updates.lastCheck.getTime()) / 60000;
            check("last check from PackageKit", ago > 55 && ago < 65, ago);
            check("no restart due", !Updates.rebootPending && Updates.restartNeeded === "" && !find(page, "rebootNotice").visible);
            check("not metered", Updates.metered === false);
            // ---- the history from dnf -------------------------------------
            check("history from dnf", Updates.historySource === "dnf" && Updates.history.length === 3, [Updates.historySource, Updates.history.length]);
            const h = Updates.history;
            check("history newest first", h[0].id === 3 && h[0].kind === "update" && h[0].ok && h[0].count === 3, h[0]);
            check("history kinds and results", h[1].kind === "install" && h[2].kind === "update" && h[2].ok === false, h.map(e => [e.kind, e.ok]));
            check("last install from the history", Updates.lastInstall.getTime() === h[0].when.getTime(), [Updates.lastInstall, h[0].when]);
            find(page, "history").expanded = true;
        },
        () => {
            win.entry = find(page, "historyEntry:3");
            check("history entries shown", win.entry !== null && find(page, "historyEntry:1") !== null);
            find(win.entry, "historyHead").clicked();
        },
        () => waitFor(() => win.entry.packages.length > 0, 10),
        () => {
            const names = win.entry.packages.map(p => p.name + " " + p.version);
            check("packages of a transaction", names.length === 3 && names[0] === "kernel-core 6.99.1-100.fc45" && names[2] === "rebreeze-fake-docs 1.2-1.fc45",
                  names);
            scrollTo("history");
            shot("update-history");
        },
        () => {
            // ---- the history from PackageKit ------------------------------
            Updates.refreshHistory("packagekit");
        },
        () => waitFor(() => Updates.historySource === "PackageKit" && !Updates.historyLoading, 10),
        () => {
            const h = Updates.history;
            check("history from PackageKit", h.length === 3 && h.every(e => e.source === "PackageKit"), h.map(e => [e.kind, e.ok]));
            check("PackageKit transactions", h[0].kind === "update" && h[0].ok && h[0].packages.length === 2 && h[0].packages[0].name === "kernel-core"
                  && h[1].kind === "install" && h[2].ok === false, h.map(e => [e.kind, e.ok, e.packages.length]));
            page.contentItem.contentY = 0;
            shot("update-top");
        },
        () => {
            // ---- "Check now" with no update watcher running (SU-25) ----------
            check("check now: no error before", !find(page, "actionError").visible);
            find(page, "checkNow").clicked();
        },
        () => waitFor(() => find(page, "actionError").visible, 10),
        () => {
            check("check now: the missing watcher is reported, no endless wheel", find(page, "actionError").visible && !page.checking
                  && find(page, "checkNow").enabled, [page.checking, page.actionError]);
        },
        () => {
            // ---- "Check now" with a watcher: it is another process and only
            // writes the time of its check; the page has to notice that itself
            page.actionError = "";
            page.checkedBefore = Updates.lastCheck;
            page.checking = true;
            win.checkedAt = new Date(Date.now() + 60000);
            Sys.write("PlasmaDiscoverUpdates", "ReBreezeState", "LastCheck", Qt.formatDateTime(win.checkedAt, "yyyy-MM-ddTHH:mm:ss"));
        },
        () => waitFor(() => !page.checking, 10),
        () => {
            check("check now: the wheel ends when the watcher has written its time", !page.checking && find(page, "checkNow").enabled
                  && Math.abs(Updates.lastCheck - win.checkedAt) < 2000, [page.checking, String(Updates.lastCheck)]);
        },
        () => {
            // ---- the settings ---------------------------------------------
            find(page, "automatic").switched(true);
        },
        () => {
            check("automatic updates on", read("Global", "UseUnattendedUpdates", false) === true && find(page, "automaticPackages").visible);
            find(page, "automaticPackages").switched(false);
            find(page, "automaticMode").activated("download");
            find(page, "interval").activated(604800);
            find(page, "checkTime").activated("21:30");
        },
        () => {
            check("system packages off", read("ReBreeze", "SystemPackages", true) === false && read("ReBreeze", "Flatpaks", true) === true);
            check("download only", String(read("ReBreeze", "Automatic", "")) === "download");
            check("weekly", read("Global", "RequiredNotificationInterval", 0) === 604800);
            check("time of day", String(read("ReBreeze", "CheckTime", "")) === "21:30");
            // read back the way the store's watcher reads it: a week after the last check, at 21:30
            const next = Updates.nextCheck, last = Updates.lastCheck;
            const days = Math.round((new Date(next.getFullYear(), next.getMonth(), next.getDate()) - new Date(last.getFullYear(), last.getMonth(), last.getDate())) / 86400000);
            check("next check as the store sees it", days === 7 && next.getHours() === 21 && next.getMinutes() === 30, [String(next), days]);
            find(page, "apply").activated("now");
        },
        () => {
            check("right away", String(read("ReBreeze", "Apply", "")) === "now" && Sys.read("discoverrc", "Software", "UseOfflineUpdates", true) === false);
            find(page, "apply").activated("ask");
        },
        () => {
            check("ask each time", String(read("ReBreeze", "Apply", "")) === "ask" && Sys.read("discoverrc", "Software", "UseOfflineUpdates", false) === true);
            find(page, "apply").activated("restart");
            find(page, "metered").switched(true);
            find(page, "securityOnly").switched(true);
        },
        () => {
            check("at the restart", String(read("ReBreeze", "Apply", "")) === "restart" && Sys.read("discoverrc", "Software", "UseOfflineUpdates", false) === true);
            check("metered downloads", read("ReBreeze", "MeteredDownloads", false) === true);
            check("security only", read("ReBreeze", "SecurityOnly", false) === true && find(page, "securityOnly").visible);
            find(page, "notifications").switched(false);
        },
        () => {
            check("notifications off", read("ReBreeze", "Notifications", true) === false && !find(page, "securityOnly").visible);
            find(page, "notifications").switched(true);
            // ---- pause ------------------------------------------------------
            find(page, "pause14").clicked();
        },
        () => {
            const until = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 14);
            check("paused for two weeks", String(read("ReBreeze", "PausedUntil", "")) === iso(until) && page.paused, read("ReBreeze", "PausedUntil", ""));
            check("pause shown", find(page, "pausedNotice").visible && find(page, "resume").visible && find(page, "nextCheck").value.indexOf(page.dateText(until)) >= 0,
                  find(page, "nextCheck").value);
            page.contentItem.contentY = 0;
            shot("update-paused");
        },
        () => {},
        () => {
            find(page, "resume").clicked();
        },
        () => {
            check("resumed", read("ReBreeze", "PausedUntil", "none") === "none" && !page.paused && find(page, "pause28").visible);
            find(page, "pause28").clicked();
        },
        () => {
            const until = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 28);
            check("paused for four weeks", String(read("ReBreeze", "PausedUntil", "")) === iso(until));
            find(page, "resume").clicked();
            find(page, "pause7").visible && find(page, "pause7").clicked();
        },
        () => {
            const until = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 7);
            check("paused for one week", String(read("ReBreeze", "PausedUntil", "")) === iso(until));
            find(page, "resume").clicked();
            find(page, "automatic").switched(false);
            find(page, "interval").activated(-1);
        },
        () => {
            check("never", read("Global", "RequiredNotificationInterval", 0) === -1 && !find(page, "checkTime").visible && find(page, "nextCheck").value !== "");
            find(page, "automatic").switched(true);
        },
        () => {
            check("automatic needs an interval", read("Global", "RequiredNotificationInterval", 0) === 86400);
            // ---- a restart that is due --------------------------------------
            // as the store writes it after installing a kernel right away
            Sys.write(rc, "ReBreezeState", "RestartNeeded", "system");
            Sys.write(rc, "ReBreezeState", "RestartBoot", Sys.readFile("/proc/sys/kernel/random/boot_id").trim());
            Sys.write(rc, "ReBreezeState", "LastInstall", "2026-12-11T20:15:00");
            Updates.refresh();
        },
        () => {
            check("restart due", Updates.rebootPending && find(page, "restartState").value === page.restartText && find(page, "rebootNotice").visible
                  && page.restartText === i18n("Restart required"), find(page, "restartState").value);
            check("last install from the store", Updates.lastInstall.getFullYear() === 2026 && Updates.lastInstall.getDate() === 11, String(Updates.lastInstall));
            page.contentItem.contentY = 0;
            shot("update-restart");
        },
        () => {
            // from an earlier boot: not due any more
            Sys.write(rc, "ReBreezeState", "RestartBoot", "an-earlier-boot");
            Updates.refresh();
        },
        () => {
            check("restart of an earlier boot is not due", !Updates.rebootPending && !find(page, "rebootNotice").visible);
            // only logging out
            Sys.write(rc, "ReBreezeState", "RestartNeeded", "session");
            Sys.write(rc, "ReBreezeState", "RestartBoot", Sys.readFile("/proc/sys/kernel/random/boot_id").trim());
            Sys.write(rc, "ReBreezeState", "RestartSession", Sys.run("printenv", ["XDG_SESSION_ID"]).trim());
            Updates.refresh();
        },
        () => {
            check("logging out due", !Updates.rebootPending && Updates.restartNeeded === "session" && find(page, "rebootNotice").visible
                  && find(page, "restartState").value === i18n("Log out required"), Updates.restartNeeded);
            Sys.reset(rc, "ReBreezeState", "RestartNeeded");
            // ---- an update waiting for the restart (PackageKit offline) ----
            Sys.call("system", "org.freedesktop.PackageKit", "/org/freedesktop/PackageKit", "org.freedesktop.PackageKit.Offline", "Trigger", ["reboot"]);
            Updates.refresh();
        },
        () => {
            check("offline update waits", Updates.offlinePrepared && Updates.rebootPending && find(page, "cancelOffline").visible
                  && find(page, "updateStatus").title === i18n("Restart to finish the updates"));
            page.contentItem.contentY = 0;
            shot("update-offline");
        },
        () => {
            Updates.cancelOffline();
        },
        () => waitFor(() => !Updates.offlinePrepared, 8),
        () => {
            check("offline update taken back", !Updates.offlinePrepared && !Updates.rebootPending && !find(page, "cancelOffline").visible);
        },
    ]
}
