/*
    Opens the task manager window, goes through its pages and checks the
    process list (apps found, sorting, search, opening a group, the disk
    and GPU columns) and the performance page (every tab with its facts,
    the battery, temperature, fan and NPU tabs, reordering the categories,
    graph colours, saving and restoring them), and the signals (pausing
    and resuming a test process, the paused mark, asking before Kill, the
    warning for the desktop's processes, other users through the fake
    polkit helper), and the review fixes at the end (a selection that goes
    with its row, plain-text names, ending a part of the desktop, the
    "still running?" questions for two processes that ignore SIGTERM, the
    smallest window, Pause and a hidden window). The hardware comes from
    the fake tree of tests/fakeroot.sh (run.sh sets it up). With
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
    // how often the readings were taken (System.updated)
    property int updates: 0
    Connections {
        target: System
        function onUpdated() { test.updates++; }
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
        for (const k of ["cpu", "memory", "disk", "net", "gpu", "npu", "battery", "temp", "fan"]) {
            const b = find(win.pageItem, "category-" + k);
            if (b && b.visible) out.push({ k: k, y: b.mapToItem(null, 0, 0).y });
        }
        return out.sort((a, b) => a.y - b.y).map(x => x.k);
    }
    // the values of a DetailList (by objectName) as texts
    function details(name) {
        const list = find(win.pageItem, name);
        if (!list) return [];
        const out = [];
        for (let i = 0; i < list.children.length; ++i) {
            const c = list.children[i];
            if (c.objectName === "detailValue") out.push(c.text);
        }
        return out;
    }
    // the detail view to its end (true) or top
    function scrollDetails(bottom) {
        const v = find(win.pageItem, "detailScroll");
        if (!v) return;
        const f = v.contentItem;
        f.contentY = bottom ? Math.max(0, f.contentHeight - f.height) : 0;
    }
    function tabShown(name) {
        const t = find(win.pageItem, name);
        return t !== null && t.visible && t.height > 0;
    }
    readonly property string na: i18n("Not available")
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
                const hw = System.hardware, se = System.sensors;
                check("disks read", hw.disks.length === 2, hw.disks.map(d => d.id));
                check("disk history", hw.disks.length > 0 && hw.disks[0].activeHistory.length === System.historyLength);
                check("networks read", hw.networks.length === 1 && hw.networks.every(n => n.receive >= 0 && n.send >= 0), hw.networks.map(n => n.name));
                check("gpus read", hw.gpus.length === 2 && hw.gpus.every(g => g.name !== ""), hw.gpus.map(g => g.name));
                // ---- processor facts ----
                const cpu = test.details("cpuDetails");
                check("cpu details", cpu.length === 9 && cpu[0].indexOf("2") >= 0 && cpu[2] === (1).toLocaleString(Qt.locale(), "f", 0)
                      && cpu.indexOf(test.na) < 0, cpu);
                check("threads and handles counted", System.threadCount > 0 && System.handleCount > 0, [System.threadCount, System.handleCount]);
                check("cpu name from the fake tree", System.cpuName.indexOf("ReBreeze Test CPU") === 0, System.cpuName);
                test.shot("performance");
                test.scrollDetails(true);
                break;
            }
            case 7:
                test.shot("performance-cpu-details");
                test.win.pageItem.current = "disk:nvme0n1";
                break;
            case 8: {
                const d = System.hardware.disks[0];
                check("partitions of the system drive", d.partitions.length === 2 && d.system === true
                      && d.partitions.some(p => p.mount === "/" && p.used >= 0 && p.free >= 0 && p.used + p.free <= p.size + 1), d.partitions);
                check("escaped mount point", System.hardware.disks[1].mounts[0] === "/mnt/Data Drive", System.hardware.disks[1].mounts);
                check("partition bars", test.findAll(test.win.pageItem, "partition", []).length === 2);
                const dl = test.details("diskDetails");
                check("disk details", dl[0] === "Test NVMe SSD 1TB" && dl.indexOf(test.na) < 0, dl);
                test.shot("performance-disk");
                test.scrollDetails(true);
                break;
            }
            case 9:
                test.shot("performance-disk-details");
                if (System.hardware.networks.length > 0) test.win.pageItem.current = "net:" + System.hardware.networks[0].id;
                break;
            case 10:
                test.shot("performance-net");
                test.win.pageItem.current = "gpu:card1";
                break;
            case 11: {
                const gl = test.details("gpuDetails");
                check("gpu details", gl[0] === "Radeon 780M" && gl[2] === "amdgpu" && gl[3].indexOf("6.12.0-test") >= 0 && gl.indexOf(test.na) < 0, gl);
                check("intel name from the pci list", System.hardware.gpus[0].name === "Intel Arc Graphics", System.hardware.gpus[0].name);
                test.shot("performance-gpu");
                test.scrollDetails(true);
                break;
            }
            case 12:
                test.shot("performance-gpu-details");
                test.win.pageItem.current = "npu:accel0";
                break;
            case 13: {
                const n = System.sensors.npus;
                check("npu tab", test.tabShown("tab-npu-0") && n.length === 1, n.length);
                check("npu usage from the busy time", n.length === 1 && n[0].usage > 5 && n[0].usage <= 100, n.length ? n[0].usage : null);
                const nl = test.details("npuDetails");
                check("npu details", nl[0] === "Meteor Lake NPU" && nl[2] === "intel_vpu", nl);
                test.shot("performance-npu");
                test.win.pageItem.current = "battery:BAT0";
                break;
            }
            case 14: {
                const b = System.sensors.batteries;
                check("battery tab, without the mouse's battery", test.tabShown("tab-battery-0") && b.length === 1 && !test.tabShown("tab-battery-1"), b.map(x => x.id));
                check("battery readings", b.length === 1 && b[0].percent > 50 && b[0].percent <= 76 && b[0].state === "discharging"
                      && b[0].power > 8 && b[0].health === 90 && b[0].cycles === 214, b[0]);
                const time = test.find(test.win.pageItem, "batteryTime"), power = test.find(test.win.pageItem, "batteryPowerValue");
                check("time left and power shown", time && /[0-9]/.test(time.value) && power && /[0-9]/.test(power.value), [time ? time.value : null, power ? power.value : null]);
                check("battery graphs", test.find(test.win.pageItem, "batteryCharge") !== null && test.find(test.win.pageItem, "batteryPower") !== null);
                const bl = test.details("batteryDetails");
                check("battery details", bl.length === 6 && bl.indexOf(test.na) < 0 && bl[2] === "Test Cells", bl);
                test.shot("performance-battery");
                test.scrollDetails(true);
                break;
            }
            case 15:
                test.shot("performance-battery-details");
                test.win.pageItem.current = "temp";
                break;
            case 16: {
                const t = System.sensors.temperatures;
                check("temperature tab", test.tabShown("tab-temp") && t.length === 4, t.map(x => x.id));
                check("temperature groups", ["cpu", "gpu", "disk", "other"].every(k => test.find(test.win.pageItem, "tempGroup-" + k) !== null));
                check("cpu package and cores", t.length > 0 && t[0].kind === "cpu" && t[0].value > 40 && t[0].value2 > 40 && t[0].history.length === System.historyLength, t[0]);
                test.shot("performance-temp");
                test.scrollDetails(true);
                break;
            }
            case 17:
                test.shot("performance-temp-more");
                test.win.pageItem.current = "fan";
                break;
            case 18: {
                const f = System.sensors.fans;
                check("fan tab", test.tabShown("tab-fan") && f.length === 2, f.map(x => x.name));
                check("fans in the detail", test.findAll(test.win.pageItem, "fan", []).length === 2);
                check("fan speeds", f.every(x => x.rpm > 500 && x.history.length === System.historyLength), f.map(x => x.rpm));
                test.shot("performance-fan");
                test.win.pageItem.current = "memory";
                break;
            }
            case 19: {
                const ml = test.details("memoryDetails");
                check("memory details", ml.length === 6 && ml[1].replace(/\D/g, "") === "5600" && ml[3] === "SODIMM" && ml[4] === "DDR5" && ml.indexOf(test.na) < 0, ml);
                test.shot("performance-memory");
                test.scrollDetails(true);
                break;
            }
            case 20: {
                test.shot("performance-memory-details");
                test.scrollDetails(false);
                // ---- order and colours of the categories ----
                const shown = test.shownOrder();
                check("categories in the default order", shown[0] === "cpu" && shown[1] === "memory" && !System.performanceCustomized, shown);
                System.setGraphColor("memory", "#ff0000");
                // keyboard / menu: the processor one down
                test.win.pageItem.move("cpu", 1);
                break;
            }
            case 21: {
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
            case 22: {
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
            case 23: {
                const shown = test.shownOrder();
                const rc = TestTools.configFile("rebreeze-taskmanagerrc");
                check("restore default order and colours", shown[0] === "cpu" && shown[1] === "memory" && Object.keys(System.graphColors).length === 0
                      && !System.performanceCustomized && rc.indexOf("Order=") < 0 && rc.indexOf("Color-") < 0, [shown, System.graphColors, rc]);
                test.win.page = "settings";
                break;
            }
            case 24: {
                test.shot("settings");
                // the colours of the graphs at the end of the settings
                check("graph colour cards", ["cpu", "memory", "disk", "net", "gpu", "npu", "battery", "temp", "fan"].every(k => find(test.win.pageItem, "graphColor-" + k) !== null));
                System.setGraphColor("net", "#e0a030");
                const f = test.win.pageItem.contentItem;
                f.contentY = Math.max(0, f.contentHeight - f.height);
                break;
            }
            case 25: {
                const card = find(test.win.pageItem, "graphColor-net"), reset = find(test.win.pageItem, "resetPerformance");
                check("own colour shown in the settings", card && Qt.colorEqual(card.color, "#e0a030") && reset !== null, card ? String(card.color) : null);
                test.shot("settings-graphs");
                System.resetPerformanceLayout();
                // the navigation folded to a strip of symbols
                System.sidebarCollapsed = true;
                test.win.page = "processes";
                break;
            }
            case 26: {
                const nav = find(test.win.contentItem, "nav-processes");
                check("navigation collapses", nav !== null && nav.width < Kirigami.Units.gridUnit * 3, nav ? nav.width : null);
                test.shot("collapsed");
                System.sidebarCollapsed = false;
                break;
            }
            // ---- signals: only the processes run.sh started for this --------
            case 27: {
                const pids = TestTools.env("REBREEZE_TASKMANAGER_TEST_PIDS").split(",").map(x => parseInt(x));
                test.sleeper = pids[0];
                test.fakeShell = pids[1];
                check("test processes running", test.sleeper > 1 && TestTools.procState(test.sleeper) !== ""
                      && test.fakeShell > 1 && TestTools.procState(test.fakeShell) !== "", pids);
                m.filter = String(test.sleeper);
                break;
            }
            case 28: {
                const page = test.win.pageItem, key = "pid:" + test.sleeper;
                // its group (whatever it belongs to) opened, so its own line shows
                for (const g of rows())
                    if (g.kind === "group" && g.key !== key && g.count > 1 && !m.data(m.index(m.indexOf(g.key), 0), ProcessModel.ExpandedRole))
                        m.toggleExpanded(g.key);
                test.target(key, "sleep");
                const menu = page.processMenu;
                menu.popupAtCursor(page, page.menuEntries(false, false));
                const ids = menu.lastIds;
                check("menu: pause, not resume, for a running process", ids.indexOf("pause") >= 0 && ids.indexOf("resume") < 0, ids);
                check("menu: send signal with the common ones and Other…", ["sig:19", "sig:18", "sig:15", "sig:9", "sig:1", "sig:2", "otherSignal"]
                      .every(id => ids.indexOf(id) >= 0), ids);
                menu.close();
                page.requestSignal(page.sigStop);
                break;
            }
            case 29: {
                const page = test.win.pageItem, key = "pid:" + test.sleeper;
                check("stop pauses the process (state T)", TestTools.procState(test.sleeper) === "T", TestTools.procState(test.sleeper));
                const r = rows(), line = r.find(x => x.key === key);
                check("the list shows it paused", line !== undefined && m.data(m.index(m.indexOf(key), 0), ProcessModel.StoppedRole) === 1,
                      r.map(x => x.key));
                // the group line above its line (or the line itself, a process on its own)
                const at = r.findIndex(x => x.key === key);
                let group = null;
                for (let i = at; i >= 0; --i) if (r[i].kind === "group") { group = r[i]; break; }
                check("its group shows it too", group !== null && m.data(m.index(m.indexOf(group.key), 0), ProcessModel.StoppedRole) >= 1,
                      group ? group.key : null);
                const badges = findAll(test.win.contentItem, "pausedBadge", []).filter(b => b.visible);
                check("paused badge shown", badges.length >= 1, badges.length);
                // as text, or as a symbol with the text in its tooltip and accessible name
                const texts = badges.map(b => b.Accessible.name);
                check("paused text", texts.indexOf(i18n("Paused")) >= 0, texts);
                test.target(key, "sleep");
                const menu = page.processMenu;
                menu.popupAtCursor(page, page.menuEntries(false, false));
                check("menu: resume, not pause, for a paused process", menu.lastIds.indexOf("resume") >= 0 && menu.lastIds.indexOf("pause") < 0, menu.lastIds);
                menu.close();
                test.shot("processes-paused");
                page.requestSignal(page.sigCont);
                break;
            }
            case 30: {
                const page = test.win.pageItem;
                check("continue resumes it", TestTools.procState(test.sleeper) !== "T" && TestTools.procState(test.sleeper) !== "",
                      TestTools.procState(test.sleeper));
                // Kill asks first; nothing is sent until it is confirmed
                test.target("pid:" + test.sleeper, "sleep");
                page.requestSignal(page.sigKill);
                check("kill asks first", page.confirmSignalDialog.visible && page.confirmSignalDialog.title === i18n("Kill “%1”?", "sleep"),
                      page.confirmSignalDialog.title);
                break;
            }
            case 31: {
                const page = test.win.pageItem;
                test.shot("signal-kill-confirm");
                page.confirmSignalDialog.reject();
                check("not killed without confirming", TestTools.procState(test.sleeper) !== "", TestTools.procState(test.sleeper));
                // the desktop's processes: pausing one warns
                test.target("pid:" + test.fakeShell, "plasmashell");
                page.requestSignal(page.sigStop);
                check("pausing the desktop warns", page.protectWarningDialog.visible, page.protectWarningDialog.title);
                break;
            }
            case 32: {
                const page = test.win.pageItem;
                test.shot("signal-protected");
                page.protectWarningDialog.reject();
                check("not paused without confirming", TestTools.procState(test.fakeShell) !== "T", TestTools.procState(test.fakeShell));
                // never the task manager itself
                test.target("pid:" + TestTools.pid(), "rebreeze-taskmanager");
                page.requestSignal(page.sigTerm);
                check("refuses to signal itself", page.signalFailedDialog.visible
                      && page.signalFailedDialog.text === i18n("The task manager does not send signals to itself."), page.signalFailedDialog.text);
                page.signalFailedDialog.close();
                // "Other…": all signals with number and description
                test.target("pid:" + test.sleeper, "sleep");
                page.otherSignalsDialog.open();
                break;
            }
            case 33: {
                const page = test.win.pageItem, list = page.signalListView;
                check("other signals dialog", page.otherSignalsDialog.visible && list !== null && list.count === 31, list ? list.count : null);
                test.shot("signal-other");
                page.otherSignalsDialog.reject();
                // another user's process: through the (fake) polkit helper, which sends nothing
                m.filter = "";
                if (!rows().some(x => x.kind === "section" && x.section === "system" && x.count > 0)) break;
                const sys = rows().find(x => x.kind === "section" && x.section === "system");
                if (sys && m.data(m.index(m.indexOf(sys.key), 0), ProcessModel.ExpandedRole) === false) m.toggleExpanded(sys.key);
                const other = rows().find(x => x.kind === "group" && x.section === "system");
                test.otherPid = other ? m.data(m.index(m.indexOf(other.key), 0), ProcessModel.PidRole) : 0;
                if (test.otherPid > 1) {
                    test.target("pid:" + test.otherPid, other.name);
                    test.win.pageItem.selectedOwn = false;
                    page.requestSignal(page.sigStop);
                }
                break;
            }
            case 34: {
                const page = test.win.pageItem;
                if (test.otherPid > 1) {
                    const log = TestTools.readFile(TestTools.env("REBREEZE_TASKMANAGER_ELEVATE_LOG"));
                    check("other users' processes go through polkit", log.trim().endsWith("-19 -- " + test.otherPid), log);
                    check("a cancelled password shows an error", page.signalFailedDialog.visible
                          && page.signalFailedDialog.text === i18n("The authorization was cancelled, so %1 was not sent.", "SIGSTOP"), page.signalFailedDialog.text);
                    test.shot("signal-failed");
                    page.signalFailedDialog.close();
                }
                break;
            }
            default: {
                const i = test.step - 1 - 35;
                if (i < test.extra.length) {
                    test.extra[i]();
                    break;
                }
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
            }
        }
    }
    property string opened: ""

    // ---- later steps, one per tick ----------------------------------------------
    property var scroll: ({})
    // where a line is in the view (its top minus the scroll position), null when not made
    function lineOffset(key) {
        const list = win.pageItem.listView, m = System.processes;
        const item = list.itemAtIndex(m.indexOf(key));
        return item ? item.y - list.contentY : null;
    }
    // sorting moves the selected line to its new place; the view follows it instead of jumping to the top
    // (unless its new place is too near the top to scroll there)
    function checkSorted() {
        const list = win.pageItem.listView;
        const off = lineOffset(scroll.key);
        check("sorting keeps the selected line in place", off !== null && (Math.abs(off - scroll.offset) < 2
              || (Math.abs(list.contentY - list.originY) < 1 && off < scroll.offset)), [scroll.offset, off, list.contentY, list.originY]);
    }
    readonly property var extra: [
        // ---- opening a group keeps the scroll position and the line ----
        function() {
            const m = System.processes;
            m.filter = "";
            m.sortKey = "name";
            for (const r of rows()) if (r.kind === "group" && m.data(m.index(m.indexOf(r.key), 0), ProcessModel.ExpandedRole)) m.toggleExpanded(r.key);
        },
        function() {
            const list = win.pageItem.listView;
            list.contentY = list.originY + Math.min(Kirigami.Units.gridUnit * 25, Math.max(0, list.contentHeight - list.height) * 0.6);
            list.forceLayout();
        },
        function() {
            const list = win.pageItem.listView, m = System.processes;
            check("list scrolled down", list.contentY - list.originY > Kirigami.Units.gridUnit * 5, list.contentY);
            // a group with several processes in the middle of the view
            let found = null;
            for (let y = list.contentY + list.height * 0.25; y < list.contentY + list.height * 0.75; y += Kirigami.Units.gridUnit) {
                const item = list.itemAtIndex(list.indexAt(list.width / 2, y));
                if (item && item.kind === "group" && item.count > 1 && !item.expanded) { found = item; break; }
            }
            check("a group in view to open", found !== null);
            if (!found) return;
            win.pageItem.select(found);
            scroll = { key: found.key, offset: found.y - list.contentY, y: list.contentY };
            m.toggleExpanded(found.key);
        },
        function() {
            const list = win.pageItem.listView, m = System.processes;
            if (!scroll.key) return;
            const off = lineOffset(scroll.key);
            check("opening a group keeps the scroll position", Math.abs(list.contentY - scroll.y) < 2, [scroll.y, list.contentY]);
            check("the opened line stays in place", off !== null && Math.abs(off - scroll.offset) < 2, [scroll.offset, off]);
            check("its processes shown", m.data(m.index(m.indexOf(scroll.key), 0), ProcessModel.ExpandedRole) === true);
            test.shot("processes-scrolled-open");
            m.toggleExpanded(scroll.key);
        },
        function() {
            const list = win.pageItem.listView, m = System.processes;
            if (!scroll.key) return;
            const off = lineOffset(scroll.key);
            check("closing it keeps the line in place", off !== null && Math.abs(off - scroll.offset) < 2 && list.contentY - list.originY > Kirigami.Units.gridUnit * 5,
                  [scroll.offset, off, list.contentY]);
            m.sortKey = "memory";
            // checked as soon as the page has placed the list again (its
            // restore() runs by Qt.callLater too, so first): a reading a
            // moment later may add lines above, and the line then rightly
            // stays where it is, no longer at the top of the list
            Qt.callLater(test.checkSorted);
        },
        function() {
            System.processes.filter = "s";
        },
        function() {
            const list = win.pageItem.listView, m = System.processes;
            check("filtering keeps a valid position", list.count > 0 && list.contentY >= list.originY - 1, [list.count, list.contentY, list.originY]);
            m.filter = "";
            m.sortKey = "name";
        },
        function() {
            const list = win.pageItem.listView;
            check("filter cleared, list complete", list.count > 20 && list.contentY >= list.originY - 1, [list.count, list.contentY]);
            // ---- details of a test process ----
            test.target("pid:" + test.sleeper, "sleep");
            win.pageItem.showDetails();
        },
        function() {
            const d = win.pageItem.detailsDialog;
            const f = id => { const c = test.findIn(d.contentItem, "detail-" + id); return c ? c.shownText : null; };
            check("details open", d.opened && d.pid === test.sleeper, d.pid);
            check("details: pid, parent, program, command", f("pid") === String(test.sleeper) && /\(\d+\)$/.test(f("ppid") || "")
                  && (f("exe") || "").endsWith("/sleep") && f("command") === "sleep 900", [f("pid"), f("ppid"), f("exe"), f("command")]);
            check("details: state, nice, memory, files", f("state") !== d.na && f("nice") === "0" && f("rss") !== d.na && f("files") !== d.na,
                  [f("state"), f("nice"), f("rss"), f("files")]);
            check("environment hidden until asked", !test.findIn(d.contentItem, "environmentText").visible);
            check("copy details text", d.detailsText().indexOf(String(test.sleeper)) >= 0 && d.detailsText().indexOf("sleep 900") >= 0);
            test.shot("details");
            // the lower sections (resources, where it belongs)
            const sv = test.findIn(d.contentItem, "detailsScroll");
            if (sv) sv.contentItem.contentY = Math.max(0, sv.contentItem.contentHeight - sv.height);
        },
        function() {
            const d = win.pageItem.detailsDialog;
            test.shot("details-more");
            // the environment only on request (run.sh gives the test process a bare one)
            test.findIn(d.contentItem, "showEnvironment").clicked();
            const env = test.findIn(d.contentItem, "environmentText");
            check("environment on request", env.visible && env.text.indexOf("REBREEZE_TEST_PROCESS=1") >= 0, env.text);
            // another user's process (pid 1, root's; only read): what may not be read says so
            d.showPid(1);
        },
        function() {
            const d = win.pageItem.detailsDialog;
            const f = id => { const c = test.findIn(d.contentItem, "detail-" + id); return c ? c.shownText : null; };
            {
                check("not available for another user's process", f("exe") === d.na && f("cwd") === d.na && f("files") === d.na
                      && f("state") !== d.na && f("user") !== d.na, [f("exe"), f("cwd"), f("files"), f("state"), f("user"), d.info.gone, d.pid]);
                test.shot("details-other-user");
            }
            d.close();
            // ---- priority ----
            test.target("pid:" + test.sleeper, "sleep");
            const page = win.pageItem;
            const ids = [];
            const walk = list => { for (const e of list) { if (e.id) ids.push(e); if (e.items) walk(e.items); } };
            walk(page.menuEntries(false, false));
            const byId = id => ids.find(e => e.id === id);
            check("priority menu: presets, policy, I/O", ["nice:-15", "nice:-5", "nice:-2", "nice:0", "nice:5", "nice:10", "nice:19", "niceCustom",
                  "policy:0", "policy:3", "policy:5", "io:3:0", "io:2:0", "io:2:7", "io:1:4", "details"].every(id => byId(id) !== undefined), ids.map(e => e.id));
            check("current priority checked", byId("nice:0").checked && byId("policy:0").checked && !byId("nice:10").checked && byId("io:2:4").checked,
                  [byId("nice:0").checked, byId("policy:0").checked, byId("io:2:4").checked]);
            page.setNice(10);
        },
        function() {
            const page = win.pageItem;
            check("nice set (in /proc)", TestTools.procField(test.sleeper, 19) === "10", TestTools.procField(test.sleeper, 19));
            const ids = [];
            const walk = list => { for (const e of list) { if (e.id) ids.push(e); if (e.items) walk(e.items); } };
            walk(page.priorityEntries());
            check("new value checked", ids.find(e => e.id === "nice:10").checked);
            page.setPolicy(page.schedIdle);
            page.setIo(3, 0);
        },
        function() {
            const m = System.processes;
            check("idle scheduling set", TestTools.schedPolicy(test.sleeper) === 5, TestTools.schedPolicy(test.sleeper));
            check("idle I/O set", TestTools.ioClass(test.sleeper) === 3, TestTools.ioClass(test.sleeper));
            // the columns
            System.processColumns = ["nice", "priority"];
            m.filter = String(test.sleeper);
            for (const g of rows())
                if (g.kind === "group" && g.count > 1 && !m.data(m.index(m.indexOf(g.key), 0), ProcessModel.ExpandedRole)) m.toggleExpanded(g.key);
        },
        function() {
            const page = win.pageItem, m = System.processes;
            test.target("pid:" + test.sleeper, "sleep");
            const row = page.listView.itemAtIndex(m.indexOf("pid:" + test.sleeper));
            const nice = row ? test.findIn(row, "niceText") : null, prio = row ? test.findIn(row, "priorityText") : null;
            check("nice and priority columns", nice && nice.visible && nice.text === "10" && prio && prio.visible && prio.text === i18nc("process priority", "Idle"),
                  [nice ? nice.text : null, prio ? prio.text : null]);
            check("column heads", test.find(test.win.contentItem, "head-nice").visible && test.find(test.win.contentItem, "head-priority").visible);
            test.shot("processes-priority-columns");
            page.columnMenuItem.popupAtCursor(page, page.columnEntries());
            check("column chooser", page.columnMenuItem.lastIds.join() === "col:nice,col:priority", page.columnMenuItem.lastIds);
            page.columnMenuItem.close();
            page.niceDialogItem.ask();
        },
        function() {
            const page = win.pageItem;
            const slider = test.findIn(page.niceDialogItem.contentItem, "niceSlider");
            check("custom nice dialog", page.niceDialogItem.opened && slider && slider.value === 10, slider ? slider.value : null);
            test.shot("nice-dialog");
            page.niceDialogItem.reject();
            // raising it needs rights: the fake helper (a closed password dialog)
            page.setNice(-5);
        },
        function() {
            const page = win.pageItem;
            const log = TestTools.readFile(TestTools.env("REBREEZE_TASKMANAGER_ELEVATE_LOG"));
            check("raising goes through polkit", log.indexOf("renice -n -5 -p " + test.sleeper) >= 0, log);
            check("and says why it failed", page.signalFailedDialog.visible && page.signalFailedDialog.title === i18n("Could not change the priority")
                  && page.signalFailedDialog.text === i18n("The authorization was cancelled, so %1 was not changed.", i18nc("what is changed", "the priority")),
                  [page.signalFailedDialog.title, page.signalFailedDialog.text]);
            check("nothing changed without rights", TestTools.procField(test.sleeper, 19) === "10");
            test.shot("priority-failed");
            page.signalFailedDialog.close();
            System.processColumns = [];
            System.processes.filter = "";
        },

        // ---- T-04: a selection does not outlive its row ----
        function() {
            System.processes.filter = String(test.sleeper);
        },
        function() {
            const page = win.pageItem, key = "pid:" + test.sleeper;
            const ok = page.selectKey(key);
            check("T-04 a row picked in the list is selected", ok && page.selectedKey === key && page.canEnd, [ok, page.selectedKey]);
            // the row goes away (filtered out)
            System.processes.filter = "zzz-no-such-process";
        },
        function() {
            const page = win.pageItem;
            check("T-04 the selection goes with its row", page.selectedKey === "" && !page.canEnd, [page.selectedKey, page.canEnd]);
            // Del with nothing selected sends nothing
            page.listView.forceActiveFocus();
            TestTools.key(win, Qt.Key_Delete);
        },
        function() {
            const page = win.pageItem;
            check("T-04 Del ended nothing", TestTools.procState(test.sleeper) !== "" && !page.endProtectedDialog.visible
                  && !page.confirmForceDialog.visible && !page.signalFailedDialog.visible);
            // T-06: the empty message shows what was searched as text, not as markup
            const empty = test.find(win.contentItem, "emptyText");
            System.processes.filter = "<b>x</b>";
            test.emptyLabel = empty;
        },
        function() {
            const empty = test.emptyLabel;
            check("T-06 the empty message is plain text", empty !== null && empty.visible && empty.textFormat === Text.PlainText
                  && empty.text.indexOf("<b>x</b>") >= 0, empty ? [empty.visible, empty.textFormat, empty.text] : null);
            System.processes.filter = String(test.sleeper);
        },
        function() {
            // bring its row into view, so the list makes it
            win.pageItem.selectKey("pid:" + test.sleeper);
            win.pageItem.listView.forceLayout();
        },
        function() {
            const page = win.pageItem, m = System.processes;
            const item = page.listView.itemAtIndex(m.indexOf("pid:" + test.sleeper));
            const label = item ? test.find(item, "nameLabel") : null;
            check("T-06 the name of a row is plain text", label !== null && label.textFormat === Text.PlainText,
                  label ? label.textFormat : [m.indexOf("pid:" + test.sleeper), page.listView.count, m.filter, !!item]);
            // the tooltip with the command line too (the style's default would read markup)
            const tip = item ? item.detailToolTip : null;
            check("T-06 the command line tooltip is plain text", tip !== null && tip.contentItem && tip.contentItem.textFormat === Text.PlainText
                  && tip.text === "sleep 900", tip ? [tip.text, tip.contentItem ? tip.contentItem.textFormat : null] : null);
            if (tip) tip.open();
        },
        function() {
            const page = win.pageItem, m = System.processes;
            const item = page.listView.itemAtIndex(m.indexOf("pid:" + test.sleeper));
            const tip = item ? item.detailToolTip : null;
            check("T-06 the tooltip opens and shows the command line", tip !== null && tip.visible && tip.contentItem.text === "sleep 900"
                  && tip.contentItem.width > 0 && tip.contentItem.width <= Kirigami.Units.gridUnit * 40, tip ? [tip.visible, tip.contentItem.width] : null);
            if (tip) tip.close();
            m.filter = "";
        },
        // ---- T-14 ----
        function() {
            check("T-14 System has no clipboardText any more", System.clipboardText === undefined, typeof System.clipboardText);
            // T-10 and T-08: another user's process can be ended; why it fails is said
            const page = win.pageItem;
            if (test.otherPid > 1) {
                test.target("pid:" + test.otherPid, "other");
                page.selectedOwn = false;
                const ids = page.menuEntries(false, false);
                const end = ids.find(e => e.id === "end");
                const btn = test.find(win.contentItem, "endTask");
                check("T-10 End task is on for another user's process", page.canEnd && end && end.enabled && btn && btn.enabled,
                      [page.canEnd, end ? end.enabled : null, btn ? btn.enabled : null]);
                page.endSelected();
            }
        },
        function() {
            const page = win.pageItem;
            if (test.otherPid > 1) {
                const log = TestTools.readFile(TestTools.env("REBREEZE_TASKMANAGER_ELEVATE_LOG"));
                check("T-08 End task goes through polkit", log.indexOf("-15 -- " + test.otherPid) >= 0, log);
                check("T-08 the failure says why (not 'another user')", page.signalFailedDialog.visible
                      && page.signalFailedDialog.title === i18n("Could not send the signal")
                      && page.signalFailedDialog.text === i18n("The authorization was cancelled, so %1 was not sent.", "SIGTERM"),
                      [page.signalFailedDialog.title, page.signalFailedDialog.text]);
                // sent nothing, so nothing is asked about later
                check("T-08 no 'still running' watch after a failed end", page.stillThereTimer.waiting.length === 0
                      && Object.keys(page.endPending).length === 0, [page.stillThereTimer.waiting.length, Object.keys(page.endPending)]);
                page.signalFailedDialog.close();
            }
            // T-01: End task on a part of the desktop asks first (a copy of sleep called plasmashell)
            const pids = TestTools.env("REBREEZE_TASKMANAGER_TEST_PIDS").split(",").map(x => parseInt(x));
            test.stub1 = pids[2];
            test.stub2 = pids[3];
            test.target("pid:" + test.fakeShell, "plasmashell");
        },
        function() {
            // with Del, the way the key does it
            win.pageItem.listView.forceActiveFocus();
            TestTools.key(win, Qt.Key_Delete);
        },
        function() {
            const page = win.pageItem, d = page.endProtectedDialog;
            check("T-01 Del on the desktop's process asks first", d.visible && d.title === i18n("End a part of the desktop?")
                  && d.desktopName === "plasmashell", [d.visible, d.title, d.desktopName]);
            test.shot("end-protected");
            d.reject();
            check("T-01 not ended without confirming", TestTools.procState(test.fakeShell) !== "" && TestTools.procState(test.fakeShell) !== "Z");
        },
        function() {
            // "End immediately" (Shift+Del) says so too
            win.pageItem.listView.forceActiveFocus();
            TestTools.key(win, Qt.Key_Delete, Qt.ShiftModifier);
        },
        function() {
            const page = win.pageItem, d = page.confirmForceDialog;
            check("T-01 Shift+Del on the desktop's process asks, with the warning", d.visible && d.desktopName === "plasmashell" && !d.notResponding,
                  [d.visible, d.desktopName, d.notResponding]);
            d.reject();
            check("T-01 still running after refusing", TestTools.procState(test.fakeShell) !== "" && TestTools.procState(test.fakeShell) !== "Z");
        },
        function() {
            // the menu entry: the same way
            win.pageItem.endSelected();
        },
        // ---- T-01 accepted, T-11: two that ignore the polite end, asked one after the other ----
        function() {
            const page = win.pageItem, d = page.endProtectedDialog;
            check("T-01 End task from the menu asks too", d.visible, d.visible);
            d.accept();
            // two processes that ignore SIGTERM
            check("T-11 the two test processes are there", test.stub1 > 1 && test.stub2 > 1 && TestTools.procState(test.stub1) !== ""
                  && TestTools.procState(test.stub2) !== "", [test.stub1, test.stub2]);
            test.target("pid:" + test.stub1, "sleep");
            page.endSelected();
            test.target("pid:" + test.stub2, "sleep");
            page.endSelected();
        },
        function() {
            const page = win.pageItem;
            const gone = TestTools.procState(test.fakeShell);
            check("T-01 confirmed: the desktop's process was ended", gone === "" || gone === "Z", gone);
            check("T-11 they ignored it", TestTools.procState(test.stub1) !== "" && TestTools.procState(test.stub1) !== "Z"
                  && TestTools.procState(test.stub2) !== "" && TestTools.procState(test.stub2) !== "Z");
        },
        function() {
            const page = win.pageItem, d = page.confirmForceDialog;
            // by now (5 s) the first one is due; the ended process was dropped without a question
            check("T-11 the first is asked about", d.visible && d.notResponding && d.key === "pid:" + test.stub1, [d.visible, d.notResponding, d.key]);
            check("T-11 the second waits its turn", page.stillThereTimer.waiting.length === 1
                  && page.stillThereTimer.waiting[0].key === "pid:" + test.stub2, page.stillThereTimer.waiting.map(w => w.key));
            test.shot("still-running");
            d.accept();
        },
        function() {
            const page = win.pageItem, d = page.confirmForceDialog;
            const s1 = TestTools.procState(test.stub1);
            check("T-11 accepting the first ended it", s1 === "" || s1 === "Z", s1);
            check("T-11 then the second is asked about", d.visible && d.notResponding && d.key === "pid:" + test.stub2, [d.visible, d.notResponding, d.key]);
            check("T-11 the second is still running until then", TestTools.procState(test.stub2) !== "" && TestTools.procState(test.stub2) !== "Z");
            d.accept();
        },
        function() {
            const page = win.pageItem;
            const s2 = TestTools.procState(test.stub2);
            check("T-11 accepting the second ended it", s2 === "" || s2 === "Z", s2);
            check("T-11 nothing left to ask", page.stillThereTimer.waiting.length === 0 && !page.confirmForceDialog.visible);
        },
        // ---- T-13: the smallest size; T-05: a paused list says so ----
        function() {
            win.width = win.minimumWidth;
            win.height = win.minimumHeight;
            System.paused = true;
        },
        function() {
            const page = win.pageItem;
            const names = ["sidebarToggle", "endTask", "resumeList", "head-name", "head-cpu", "head-memory", "processList"];
            const bad = [];
            for (const n of names) {
                const it = test.find(win.contentItem, n);
                if (!it || !it.visible) { bad.push(n + ": not shown"); continue; }
                const r = it.mapToItem(win.contentItem, 0, 0);
                if (r.x < -1 || r.y < -1 || r.x + it.width > win.contentItem.width + 1 || r.y + it.height > win.contentItem.height + 1)
                    bad.push(n + ": outside " + [r.x, r.y, it.width, it.height, win.contentItem.width, win.contentItem.height].join(","));
            }
            check("T-13 the window shrinks to its minimum", Math.abs(win.width - win.minimumWidth) < 2 && Math.abs(win.height - win.minimumHeight) < 2,
                  [win.width, win.height, win.minimumWidth, win.minimumHeight]);
            check("T-13 everything stays inside the window at the minimum size", bad.length === 0, bad);
            check("T-13 the list keeps room", test.find(win.contentItem, "processList").height > Kirigami.Units.gridUnit * 6,
                  test.find(win.contentItem, "processList").height);
            // a narrow window folds the navigation by itself, so the names keep room
            const list = test.find(win.contentItem, "processList"), nameHead = test.find(win.contentItem, "head-name");
            const memHead = test.find(win.contentItem, "head-memory");
            check("T-13 narrow: the navigation folds by itself", win.narrow && !System.sidebarCollapsed && test.find(win.contentItem, "sidebarToggle").enabled === false,
                  [win.narrow, System.sidebarCollapsed]);
            check("T-13 narrow: the name column keeps room and no column is cut off", nameHead.width >= Kirigami.Units.gridUnit * 10
                  && memHead.mapToItem(list, 0, 0).x + memHead.width <= list.width + 1, [nameHead.width, memHead.mapToItem(list, 0, 0).x + memHead.width, list.width]);
            check("T-05 a paused list says so on its page", System.paused && test.find(win.contentItem, "resumeList").visible);
            test.shot("minimum-size-paused");
            test.u0 = test.updates;
        },
        function() {
            // T-05: paused: no new readings (graphs and list stand still)
            const page = win.pageItem;
            check("T-05 paused: nothing is read", test.updates === test.u0, [test.updates, test.u0]);
            test.find(win.contentItem, "resumeList").clicked();
            check("T-05 the button on the list's page continues", !System.paused);
        },
        function() {
            check("T-05 continued: the readings go on", test.updates > test.u0, [test.updates, test.u0]);
            win.width = Kirigami.Units.gridUnit * 54;
            win.height = Kirigami.Units.gridUnit * 38;
            // T-09: the window goes away: nothing is read
            test.u1 = test.updates;
            win.visible = false;
        },
        function() {
            check("T-09 hidden: the readings stopped", System.hidden && test.updates === test.u1, [System.hidden, test.updates, test.u1]);
            test.u2 = test.updates;
            win.visible = true; // (not win.show(): Main.qml has a show(name) of its own)
        },
        function() {
            // the first reading comes at once, the next ones by the timer (gap in the graphs, accepted)
            check("T-09 shown again: reading again, at once and on", !System.hidden && test.updates >= test.u2 + 2, [System.hidden, test.updates, test.u2]);
            // paused and hidden: shown again does not start it
            test.u3 = test.updates;
            System.paused = true;
            win.visible = false;
            win.visible = true;
        },
        function() {
            check("T-09 paused stays paused when the window comes back", System.paused && !System.hidden && test.updates === test.u3, [System.paused, test.updates, test.u3]);
            System.paused = false;
        },
        function() {
            check("T-09 and continues when the pause ends", test.updates > test.u3, [test.updates, test.u3]);
            System.processes.filter = "";
        },
    ]
    property var emptyLabel: null
    property int u0: 0
    property int u1: 0
    property int u2: 0
    property int u3: 0
    property int stub1: 0
    property int stub2: 0
    // like find, but also through a popup's content
    function findIn(item, name) { return find(item, name); }
    property int sleeper: 0
    property int fakeShell: 0
    property int otherPid: 0
    // what the signal tests act on: the line of that key, or only that key
    // (a process whose group is not opened); never anything else
    function target(key, name) {
        const page = win.pageItem;
        if (!page.selectKey(key)) {
            page.selectedListed = false; // a process that is not a row of the list
            page.selectedKey = key;
            page.selectedName = name;
            page.selectedOwn = true;
            page.refreshSelection();
        }
    }
}
