/*
    Opens the backup window in a throw-away session and uses it like a
    person: sets up a backup to the fake drive (encrypted, when restic is
    there), backs up a test home, changes and deletes files, backs up
    again, browses the timeline, previews and restores a file and a
    deleted folder, picks an older version, searches all backups, sees a
    failure (the drive pulled out) and an old backup, and looks at the
    system snapshots of the fake snapper, whose changes are only recorded.
    With REBREEZE_BACKUP_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh window.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property var waiting: null
    property int waited: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    readonly property bool restic: Backups.resticInstalled
    readonly property string home: TestTools.home()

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
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) {
            const f = find(item.contentItem, name);
            if (f) return f;
        }
        return null;
    }
    function page() { return win.pageLoader.item; }
    function tr(en, de) { return german ? de : en; }
    function shown(name) { const i = find(page(), name); return i !== null && i.visible; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    // a step may return a condition: the next step waits until it is true
    readonly property var steps: [
        // ---- nothing set up ----------------------------------------------------------
        function () {
            check("starts on the overview", win.page === "overview" && page().objectName === "overviewPage", win.page);
            check("not set up", !Settings.configured && shown("notConfigured"));
            check("all pages in the navigation", ["overview", "restore", "snapshots", "setup"].every(p => test.find(win.sidebar, "nav-" + p)));
            if (german) check("German navigation", test.find(win.sidebar, "nav-restore").text === "Wiederherstellen", test.find(win.sidebar, "nav-restore").text);
            check("glass on", Native.Glass.active, Native.Glass.active);
            check("restic notice matches", shown("resticNotice") === !test.restic);
            test.shot("overview-empty");
            test.find(page(), "setUp").clicked();
        },
        // ---- setup -------------------------------------------------------------------
        function () {
            check("setup page", page().objectName === "setupPage");
            check("the fake drive is listed", Drives.list.length === 1 && Drives.list[0].name === "Backup drive", Drives.list);
            check("presets on by default", Settings.presets.indexOf("caches") >= 0 && Settings.presets.indexOf("trash") >= 0);
            test.shot("setup-empty");
            page().chooseDrive(Drives.list[0]);
            Settings.addExclude("*.tmp");
            Settings.setPreset("build", true);
            Settings.schedule = "hourly";
            check("drive chosen", Settings.configured && Settings.targetKind === "drive" && Settings.targetDrive === "TEST-DRIVE-1");
            if (test.restic) page().passwordDialog.open();
        },
        function () {
            if (!test.restic) {
                check("encryption needs restic", !test.find(page(), "encrypted").enabled);
                return;
            }
            const d = page().passwordDialog;
            check("password dialog", d.visible);
            d.first.text = "short";
            d.second.text = "short";
            check("too short is refused", !d.acceptEnabled);
            d.first.text = "correct horse battery";
            d.second.text = "correct horse batter";
            check("different is refused", !d.acceptEnabled);
            d.second.text = "correct horse battery";
            check("same and long enough", d.acceptEnabled);
            test.shot("password");
            d.accept();
        },
        function () {
            if (test.restic) {
                check("password stored, encrypted", Backups.passwordStored && Settings.encrypted);
                check("recovery warning", shown("recoveryWarning"));
            }
            test.shot("setup");
            // the test home
            const h = test.home;
            TestTools.writeFile(h + "/Documents/report.txt", "Quarterly report\nversion 1\n");
            TestTools.writeFile(h + "/Documents/notes/ideas.md", "# Ideas\n- a garden\n");
            TestTools.writeFile(h + "/Documents/notes/todo.md", "# To do\n- water the plants\n");
            TestTools.writeFile(h + "/Pictures/sky.svg", "<svg xmlns='http://www.w3.org/2000/svg' width='64' height='40'><rect width='64' height='40' fill='#3a6ea5'/><circle cx='48' cy='12' r='7' fill='#f6d365'/></svg>");
            TestTools.writeFile(h + "/Music/playlist.m3u", "song.ogg\n");
            TestTools.writeFile(h + "/.cache/thumbs.bin", "cache");
            TestTools.writeFile(h + "/Downloads/setup.iso", "iso");
            TestTools.writeFile(h + "/temp.tmp", "tmp");
            win.openPage("overview");
            Backups.backupNow();
            return () => !Backups.running && Backups.snapshots.length === 1;
        },
        // ---- the first backup ----------------------------------------------------------
        function () {
            check("first backup done", Backups.lastError === "" && Format.valid(Backups.lastSuccess), Backups.lastError);
            check("status: backed up", test.find(page(), "headline").text === tr("Your files are backed up", "Ihre Dateien sind gesichert"), test.find(page(), "headline").text);
            check("next backup in an hour", test.find(page(), "nextLine").text === tr("Next backup: in 1 hour", "Nächste Sicherung: in 1 Stunde"), test.find(page(), "nextLine").text);
            check("target space shown", shown("targetSpace") && Backups.repoSize > 0);
            check("sidebar: just now", test.find(win.sidebar, "lastBackupText").text === tr("just now", "gerade eben"), test.find(win.sidebar, "lastBackupText").text);
            // changes, a deleted folder, an hour later
            TestTools.writeFile(test.home + "/Documents/report.txt", "Quarterly report\nversion 2, with the numbers\n");
            TestTools.remove(test.home + "/Documents/notes");
            TestTools.writeFile(test.home + "/Documents/letter.txt", "Dear neighbour,\n");
            TestTools.advance(3600);
            Format.touch();
            Backups.backupNow();
            return () => !Backups.running && Backups.snapshots.length === 2;
        },
        function () {
            check("second backup", Backups.history.length === 2 && Backups.history[0].ok);
            check("backups listed", shown("snapshotList"));
            test.shot("overview");
            win.openPage("restore");
            return () => Timeline.path === test.home && Timeline.entries.length > 0;
        },
        // ---- restore -------------------------------------------------------------------
        function () {
            check("restore page on the newest backup", page().objectName === "restorePage" && Timeline.snapshot === Backups.snapshots[1].id);
            const names = Timeline.entries.map(e => e.name);
            check("home folder of the backup", names.indexOf("Documents") >= 0 && names.indexOf("Pictures") >= 0, names);
            check("exclusions not in the backup", names.indexOf(".cache") < 0 && names.indexOf("temp.tmp") < 0, names);
            check("downloads are backed up unless chosen", names.indexOf("Downloads") >= 0, names);
            check("timeline has both", page().timelineList.count === 2);
            Timeline.browse(Timeline.snapshot, test.home + "/Pictures");
            return () => Timeline.path === test.home + "/Pictures";
        },
        function () {
            page().select(Timeline.entries[0]);
            return () => Timeline.previewKind === "image";
        },
        function () {
            check("image preview", shown("previewImage"));
            test.shot("restore-image");
            Timeline.browse(Timeline.snapshot, test.home + "/Documents");
            return () => Timeline.path === test.home + "/Documents";
        },
        function () {
            const report = Timeline.entries.filter(e => e.name === "report.txt")[0];
            page().select(report);
            return () => Timeline.previewKind === "text" && Timeline.previewText.indexOf("version 2") > 0;
        },
        function () {
            check("text preview", test.find(page(), "previewText").text.indexOf("version 2") > 0);
            test.shot("restore");
            // the older backup: the same folder, the deleted notes are there
            test.find(page().timelineList, "backup-1").clicked();
            return () => Timeline.snapshot === Backups.snapshots[0].id && Timeline.entries.some(e => e.name === "notes");
        },
        function () {
            check("same folder in the older backup", Timeline.path === test.home + "/Documents");
            const report = Timeline.entries.filter(e => e.name === "report.txt")[0];
            page().select(report);
            page().restoreHere();
        },
        function () {
            const d = page().restoreDialog;
            check("asks: the file is there", d.visible && d.mode === "keep");
            test.shot("restore-ask");
            d.accept();
            return () => test.shown("restoreNotice");
        },
        function () {
            const files = TestTools.listDir(test.home + "/Documents");
            const copy = files.filter(f => f.indexOf("report (") === 0);
            check("kept both", copy.length === 1 && TestTools.readFile(test.home + "/Documents/" + copy[0]).indexOf("version 1") > 0, files);
            check("current file untouched", TestTools.readFile(test.home + "/Documents/report.txt").indexOf("version 2") > 0);
            const notes = Timeline.entries.filter(e => e.name === "notes")[0];
            page().select(notes);
            page().restoreHere();
            return () => TestTools.exists(test.home + "/Documents/notes/ideas.md");
        },
        function () {
            check("deleted folder restored", TestTools.readFile(test.home + "/Documents/notes/todo.md").indexOf("water") > 0);
            check("notice says where", test.find(page(), "restoreNotice").text.indexOf("notes") >= 0, test.find(page(), "restoreNotice").text);
            test.shot("restored");
            // restore elsewhere
            page().select(Timeline.entries.filter(e => e.name === "notes")[0]);
            page().restoreTo(test.home + "/Restored");
            return () => TestTools.exists(test.home + "/Restored/notes/todo.md");
        },
        function () {
            check("restored to another folder", true);
            page().versionsDialog.openFor(test.home + "/Documents/report.txt");
            return () => Timeline.versions.length === 2;
        },
        function () {
            const d = page().versionsDialog;
            check("versions dialog: two versions, newest first", d.visible && Timeline.versions[0].snapshot === Backups.snapshots[1].id);
            test.shot("versions");
            d.current = 1;
            d.other();
            return () => TestTools.readFile(test.home + "/Documents/report.txt").indexOf("version 1") > 0;
        },
        function () {
            check("older version replaced the file", true);
            check("replaced file is in the trash", TestTools.listDir(TestTools.env("XDG_DATA_HOME") + "/Trash/files").indexOf("report.txt") >= 0);
            test.find(page(), "allBackups").checked = true;
            page().searchField.text = "o";
            Timeline.search("o", true);
            return () => Timeline.searchText === "o" && Timeline.results.length > 0;
        },
        function () {
            const names = Timeline.results.map(e => e.name);
            check("search all backups", names.indexOf("todo.md") >= 0 && names.indexOf("report.txt") >= 0, names);
            test.shot("search");
            page().searchField.text = "";
            Timeline.clearSearch();
            // ---- a failure: the drive pulled out ----
            Drives.simulate("TEST-DRIVE-1", false);
            win.openPage("overview");
            TestTools.advance(2 * 3600);
            Format.touch();
            Backups.backupNow();
            return () => Backups.lastError !== "";
        },
        function () {
            const n = System.sent[System.sent.length - 1];
            check("failure notification", n && n.summary === tr("Backup failed", "Sicherung fehlgeschlagen") && n.urgency === 2, n);
            check("failure shown once", !shown("resultNotice") && shown("driveNotice") && test.find(page(), "headline").text === tr("The last backup failed", "Die letzte Sicherung ist fehlgeschlagen"), test.find(page(), "headline").text);
            test.shot("overview-failed");
            // eight days later, still not plugged in
            TestTools.advance(8 * 86400);
            Format.touch();
            Backups.refresh();
        },
        function () {
            check("too old", Backups.stale && shown("staleNotice"));
            test.shot("overview-stale");
            Drives.simulate("TEST-DRIVE-1", true);
            win.openPage("snapshots");
            return () => Snapper.configs.length === 2 && !Snapper.loading;
        },
        // ---- system snapshots ------------------------------------------------------------
        function () {
            check("snapshots page", page().objectName === "snapshotsPage");
            check("disk nearly full", Snapper.diskLow && shown("diskLow"));
            check("four snapshots of the system", Snapper.snapshots.length === 4);
            check("snapper: nothing changed", Snapper.rootCommands.length === 0);
            test.shot("snapshots");
            Snapper.config = "home";
            return () => Snapper.config === "home" && !Snapper.loading && Snapper.snapshots.length === 3;
        },
        function () {
            Snapper.browse(2, test.home + "/Documents");
            check("browse a snapshot", Snapper.entries.length === 1 && Snapper.entries[0].name === "from-snapshot.txt", Snapper.entries);
            page().selected = Snapper.entries[0];
            test.shot("snapshot-browse");
            test.find(page(), "snapRestore").clicked();
            return () => TestTools.exists(test.home + "/Documents/from-snapshot.txt");
        },
        function () {
            check("file copied out of the snapshot", TestTools.readFile(test.home + "/Documents/from-snapshot.txt") === "from snapshot 2\n");
            Snapper.closeBrowse();
            page().limitsDialog.openWith(Snapper.settings);
        },
        function () {
            const d = page().limitsDialog;
            check("limits dialog", d.visible && d.values.TIMELINE_LIMIT_HOURLY === 10);
            d.other();     // fewer
            check("fewer suggested", d.values.TIMELINE_LIMIT_HOURLY === 5 && d.values.TIMELINE_LIMIT_MONTHLY === 0);
            test.shot("limits");
            d.accept();
        },
        function () {
            check("limits only recorded, as administrator", Snapper.rootCommands.length === 1
                  && Snapper.rootCommands[0] === "pkexec snapper -c home set-config TIMELINE_LIMIT_HOURLY=5 TIMELINE_LIMIT_DAILY=7 TIMELINE_LIMIT_WEEKLY=0 TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_YEARLY=0",
                  Snapper.rootCommands);
            page().removeDialog.ask(1);
        },
        function () {
            test.shot("remove-snapshot");
            page().removeDialog.accept();
            check("remove only recorded", Snapper.rootCommands[1] === "pkexec snapper -c home delete 1", Snapper.rootCommands);
            // ---- setup again, and a narrow window ----
            win.openPage("setup");
        },
        function () {
            check("retention preview", test.find(page(), "retention").subtitle.indexOf("24") === 0, test.find(page(), "retention").subtitle);
            test.shot("setup-done");
            // further down: target, encryption, schedule
            page().contentItem.contentY = page().contentItem.contentHeight / 2 - page().height / 3;
        },
        function () {
            test.shot("setup-encryption");
            page().contentItem.contentY = page().contentItem.contentHeight - page().height;
        },
        function () {
            test.shot("setup-schedule");
            win.width = Kirigami.Units.gridUnit * 34;
            win.openPage("overview");
        },
        function () {
            check("narrow: navigation folded", win.sidebar.collapsed);
            test.shot("narrow");
        },
    ]

    Timer {
        interval: 600
        repeat: true
        running: true
        onTriggered: {
            if (test.waiting) {
                let ok = false;
                try { ok = test.waiting(); } catch (e) { ok = false; }
                if (!ok && test.waited++ < 100) return;
                if (!ok) test.check("step " + (test.step - 1) + " finished in time", false);
                test.waiting = null;
                return;
            }
            if (test.step < test.steps.length) {
                try {
                    const w = test.steps[test.step]();
                    if (typeof w === "function") { test.waiting = w; test.waited = 0; }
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
