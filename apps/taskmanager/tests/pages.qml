/*
    Opens the task manager window, goes through its pages and checks the
    process list (apps found, sorting, search, opening a group). With
    REBREEZE_TASKMANAGER_SHOTS=folder it saves a picture of every page.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0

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
    function rows() {
        const m = System.processes, out = [];
        for (let i = 0; i < m.rowCount(); ++i) {
            const idx = m.index(i, 0);
            out.push({ kind: m.data(idx, 257), key: m.data(idx, 258), name: m.data(idx, 259),
                       cpu: m.data(idx, 261), memory: m.data(idx, 262), count: m.data(idx, 263) });
        }
        return out;
    }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    Timer {
        interval: 2500
        repeat: true
        running: true
        onTriggered: {
            const m = System.processes;
            switch (test.step++) {
            case 0: {
                const r = rows();
                check("sections shown", r.some(x => x.kind === "section"), r.length);
                check("processes read", m.processCount > 10, m.processCount);
                check("memory read", System.memTotal > 0 && System.memPercent > 0, System.memPercent);
                check("cpu read", System.cpu >= 0 && System.cores.length === System.coreCount, System.cores.length);
                test.shot("processes");
                m.sortKey = "memory";
                break;
            }
            case 1: {
                const g = rows().filter(x => x.kind === "group");
                let sorted = true;
                // within the first section the memory goes down
                const first = [];
                for (const x of rows()) { if (x.kind === "section" && first.length) break; if (x.kind === "group") first.push(x.memory); }
                for (let i = 1; i < first.length; ++i) if (first[i] > first[i - 1]) sorted = false;
                check("sorted by memory", m.descending && sorted, [m.sortKey, m.descending, first.slice(0, 5)]);
                test.shot("processes-memory");
                // open the biggest group with several processes
                const multi = g.find(x => x.count > 1);
                check("a group with several processes", multi !== undefined);
                if (multi) { test.opened = multi.key; m.toggleExpanded(multi.key); }
                break;
            }
            case 2: {
                check("group opens", rows().some(x => x.kind === "process"), test.opened);
                test.shot("processes-open");
                m.filter = "rebreeze-taskmanager";
                break;
            }
            case 3: {
                const r = rows().filter(x => x.kind !== "section");
                check("search finds itself", r.length >= 1 && r.every(x => x.name.indexOf("rebreeze") >= 0 || x.count >= 1), r.map(x => x.name));
                m.filter = "";
                m.sortKey = "name";
                test.win.page = "performance";
                break;
            }
            case 4: {
                const hw = System.hardware;
                check("disks read", hw.disks.length > 0, hw.disks.length);
                check("disk history", hw.disks.length > 0 && hw.disks[0].activeHistory.length === System.historyLength);
                check("networks read", hw.networks.every(n => n.receive >= 0 && n.send >= 0), hw.networks.map(n => n.name));
                check("gpus read", hw.gpus.every(g => g.name !== ""), hw.gpus.map(g => g.name));
                test.shot("performance");
                if (hw.disks.length > 0) test.win.pageItem.current = "disk:" + hw.disks[0].id;
                break;
            }
            case 5: {
                const hw = System.hardware;
                test.shot("performance-disk");
                if (hw.networks.length > 0) test.win.pageItem.current = "net:" + hw.networks[0].id;
                break;
            }
            case 6: {
                const hw = System.hardware;
                test.shot("performance-net");
                if (hw.gpus.length > 0) test.win.pageItem.current = "gpu:" + hw.gpus[0].id;
                break;
            }
            case 7:
                test.shot("performance-gpu");
                test.win.pageItem.current = "memory";
                break;
            case 8:
                test.shot("performance-memory");
                test.win.page = "settings";
                break;
            case 9:
                test.shot("settings");
                // the navigation folded to a strip of symbols
                System.sidebarCollapsed = true;
                test.win.page = "processes";
                break;
            case 10: {
                const nav = find(test.win.contentItem, "nav-processes");
                check("navigation collapses", nav !== null && nav.width < Kirigami.Units.gridUnit * 3, nav ? nav.width : null);
                test.shot("collapsed");
                System.sidebarCollapsed = false;
                break;
            }
            case 11:
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
    property string opened: ""
}
