/*
    Opens the task manager window, goes through its pages and checks the
    process list (apps found, sorting, search, opening a group, the disk
    and GPU columns) and the performance page (reordering the categories,
    graph colours, saving and restoring them). With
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
                       cpu: m.data(idx, 261), memory: m.data(idx, 262), count: m.data(idx, 263),
                       section: m.data(idx, 269), disk: m.data(idx, 270), gpu: m.data(idx, 271) });
        }
        return out;
    }

    // within the first section the value goes down
    function sortedDown(field) {
        const first = [];
        for (const x of rows()) { if (x.kind === "section" && first.length) break; if (x.kind === "group") first.push(x[field]); }
        for (let i = 1; i < first.length; ++i) if (first[i] > first[i - 1]) return [false, first.slice(0, 8)];
        return [true, first.slice(0, 8)];
    }
    // all items with this objectName
    function findAll(item, name, out) {
        if (!item) return out;
        if (item.objectName === name) out.push(item);
        for (let i = 0; i < item.children.length; ++i) findAll(item.children[i], name, out);
        return out;
    }
    // the categories of the performance page from top to bottom
    function shownOrder() {
        const out = [];
        for (const k of ["cpu", "memory", "disk", "net", "gpu"]) {
            const b = find(win.pageItem, "category-" + k);
            if (b && b.visible) out.push({ k: k, y: b.mapToItem(null, 0, 0).y });
        }
        return out.sort((a, b) => a.y - b.y).map(x => x.k);
    }
    // "–" or a number (with unit)
    function numberOrDash(t) { return t === "–" || /[0-9]/.test(t); }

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
                // ---- disk and GPU columns ----
                const head = find(test.win.contentItem, "head-disk"), gpuHead = find(test.win.contentItem, "head-gpu");
                check("disk column shown", head !== null && head.visible && head.width > 0);
                check("gpu column shown", gpuHead !== null && gpuHead.visible && gpuHead.width > 0);
                const r = rows();
                check("disk values are a rate or not known", r.every(x => typeof x.disk === "number" && (x.disk === -1 || x.disk >= 0)), r.map(x => x.disk).slice(0, 10));
                check("gpu values are a share or not known", r.every(x => typeof x.gpu === "number" && (x.gpu === -1 || (x.gpu >= 0 && x.gpu <= 100))), r.map(x => x.gpu).slice(0, 10));
                const own = r.filter(x => x.kind === "group" && x.section !== "system");
                check("own processes have a disk rate", own.some(x => x.disk >= 0), own.map(x => x.disk).slice(0, 10));
                if (System.processGpuAvailable)
                    check("own processes have a gpu share", own.some(x => x.gpu >= 0), own.map(x => x.gpu).slice(0, 10));
                // other users' processes cannot be read: "–", not 0
                const others = r.find(x => x.kind === "section" && x.section === "system");
                check("other users' disk not known", others === undefined || others.disk === -1, others ? others.disk : null);
                const texts = findAll(test.win.contentItem, "diskText", []).concat(findAll(test.win.contentItem, "gpuText", []))
                    .filter(t => t.visible).map(t => t.text);
                check("cells show a number or –", texts.length > 0 && texts.every(test.numberOrDash), texts.slice(0, 12));
                m.sortKey = "disk";
                break;
            }
            case 3: {
                const [ok, first] = sortedDown("disk");
                check("sorted by disk", m.sortKey === "disk" && m.descending && ok, first);
                test.shot("processes-disk");
                m.sortKey = "gpu";
                break;
            }
            case 4: {
                const [ok, first] = sortedDown("gpu");
                check("sorted by gpu", m.sortKey === "gpu" && m.descending && ok, first);
                m.filter = "rebreeze-taskmanager";
                break;
            }
            case 5: {
                const r = rows().filter(x => x.kind !== "section");
                check("search finds itself", r.length >= 1 && r.every(x => x.name.indexOf("rebreeze") >= 0 || x.count >= 1), r.map(x => x.name));
                m.filter = "";
                m.sortKey = "name";
                test.win.page = "performance";
                break;
            }
            case 6: {
                const hw = System.hardware;
                check("disks read", hw.disks.length > 0, hw.disks.length);
                check("disk history", hw.disks.length > 0 && hw.disks[0].activeHistory.length === System.historyLength);
                check("networks read", hw.networks.every(n => n.receive >= 0 && n.send >= 0), hw.networks.map(n => n.name));
                check("gpus read", hw.gpus.every(g => g.name !== ""), hw.gpus.map(g => g.name));
                test.shot("performance");
                if (hw.disks.length > 0) test.win.pageItem.current = "disk:" + hw.disks[0].id;
                break;
            }
            case 7: {
                const hw = System.hardware;
                test.shot("performance-disk");
                if (hw.networks.length > 0) test.win.pageItem.current = "net:" + hw.networks[0].id;
                break;
            }
            case 8: {
                const hw = System.hardware;
                test.shot("performance-net");
                if (hw.gpus.length > 0) test.win.pageItem.current = "gpu:" + hw.gpus[0].id;
                break;
            }
            case 9:
                test.shot("performance-gpu");
                test.win.pageItem.current = "memory";
                break;
            case 10: {
                test.shot("performance-memory");
                // ---- order and colours of the categories ----
                const shown = test.shownOrder();
                check("categories in the default order", shown[0] === "cpu" && shown[1] === "memory" && !System.performanceCustomized, shown);
                System.setGraphColor("memory", "#ff0000");
                // keyboard / menu: the processor one down
                test.win.pageItem.move("cpu", 1);
                break;
            }
            case 11: {
                const shown = test.shownOrder();
                check("move down", shown[0] === "memory" && shown[1] === "cpu", shown);
                const tab = find(test.win.pageItem, "tab-memory");
                check("own graph colour", System.graphColors.memory === "#ff0000" && tab && Qt.colorEqual(tab.lineColor, "#ff0000"),
                      [System.graphColors.memory, tab ? String(tab.lineColor) : null]);
                const rc = TestTools.configFile("rebreeze-taskmanagerrc");
                check("order and colour saved", rc.indexOf("[Performance]") >= 0 && rc.indexOf("Order=memory,cpu") >= 0
                      && rc.indexOf("Color-memory=#ff0000") >= 0, rc);
                check("restore offered", System.performanceCustomized);
                // drag the disks to the top
                const disk = find(test.win.pageItem, "category-disk"), top = find(test.win.pageItem, "category-memory");
                if (disk && top && disk.visible) {
                    const from = disk.mapToItem(null, disk.width / 2, Math.min(disk.height / 2, Kirigami.Units.gridUnit));
                    const to = top.mapToItem(null, top.width / 2, 2);
                    TestTools.drag(test.win, from, to);
                }
                break;
            }
            case 12: {
                const shown = test.shownOrder();
                check("drag and drop reorders", shown[0] === "disk" && System.performanceOrder[0] === "disk", [shown, System.performanceOrder]);
                test.shot("performance-reordered");
                // the mark where a dragged category would land
                test.win.pageItem.dragKind = "net";
                test.win.pageItem.dropIndex = 1;
                const line = find(test.win.pageItem, "dropLine");
                check("drop mark shown", line !== null && line.visible);
                test.shot("performance-dropmark");
                test.win.pageItem.dragKind = "";
                test.win.pageItem.dropIndex = -1;
                System.resetPerformanceLayout();
                break;
            }
            case 13: {
                const shown = test.shownOrder();
                const rc = TestTools.configFile("rebreeze-taskmanagerrc");
                check("restore default order and colours", shown[0] === "cpu" && shown[1] === "memory" && Object.keys(System.graphColors).length === 0
                      && !System.performanceCustomized && rc.indexOf("Order=") < 0 && rc.indexOf("Color-") < 0, [shown, System.graphColors, rc]);
                test.win.page = "settings";
                break;
            }
            case 14: {
                test.shot("settings");
                // the colours of the graphs at the end of the settings
                check("graph colour cards", ["cpu", "memory", "disk", "net", "gpu"].every(k => find(test.win.pageItem, "graphColor-" + k) !== null));
                System.setGraphColor("net", "#e0a030");
                const f = test.win.pageItem.contentItem;
                f.contentY = Math.max(0, f.contentHeight - f.height);
                break;
            }
            case 15: {
                const card = find(test.win.pageItem, "graphColor-net"), reset = find(test.win.pageItem, "resetPerformance");
                check("own colour shown in the settings", card && Qt.colorEqual(card.color, "#e0a030") && reset !== null, card ? String(card.color) : null);
                test.shot("settings-graphs");
                System.resetPerformanceLayout();
                // the navigation folded to a strip of symbols
                System.sidebarCollapsed = true;
                test.win.page = "processes";
                break;
            }
            case 16: {
                const nav = find(test.win.contentItem, "nav-processes");
                check("navigation collapses", nav !== null && nav.width < Kirigami.Units.gridUnit * 3, nav ? nav.width : null);
                test.shot("collapsed");
                System.sidebarCollapsed = false;
                break;
            }
            case 17:
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
    property string opened: ""
}
