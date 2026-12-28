    // appended by panel.sh to its private copy of QuickPanel.qml, so the ids of
    // the panel and `root` (the plasmoid) are in reach. Nothing here may reach a
    // real backend: tiles and rows are created on their own, with their own
    // signals, and the airplane logic gets stand-in objects.
    TestCase {
        id: keys
        name: "keys"
        when: false
        visible: false
    }
    Timer {
        property int step: 0
        property int passed: 0
        property int failed: 0
        property var made: []
        interval: 800
        repeat: true
        running: true
        function check(name, ok, detail) {
            if (ok) { passed++; console.warn("PASS", name); }
            else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
        }
        function make(file, props) {
            const comp = Qt.createComponent(file);
            if (comp.status !== Component.Ready) { console.warn("FAIL", file, comp.errorString()); failed++; return null; }
            const o = comp.createObject(panel, props);
            made.push(o);
            return o;
        }
        property var powerPage: null
        // the first item below `item` with this objectName
        function find(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = [].concat(Array.from(item.children || []), item.contentItem && item.contentItem !== item ? [item.contentItem] : []);
            for (const k of kids) {
                const f = find(k, name);
                if (f) return f;
            }
            return null;
        }
        function press(item, key) {
            item.forceActiveFocus();
            keys.keyClick(key);
        }
        onTriggered: {
            switch (step++) {
            case 0: {
                // ---- airplane mode: derived from the radios, restores what was on
                const fakeNet = (wifi, wwan, wifiOn, wwanOn) => ({ wifiAvailable: wifi, wwanAvailable: wwan, wifiEnabled: wifiOn, wwanEnabled: wwanOn });
                const fakeBt = (on) => ({ available: true, isOn: on });
                check("airplane: all radios off = on", root.airplaneActive(fakeNet(true, false, false, false), fakeBt(false)));
                check("airplane: Bluetooth still on = off", !root.airplaneActive(fakeNet(true, false, false, false), fakeBt(true)));
                check("airplane: Wi-Fi on = off", !root.airplaneActive(fakeNet(true, false, true, false), fakeBt(false)));
                check("airplane: mobile broadband on = off", !root.airplaneActive(fakeNet(true, true, false, true), fakeBt(false)));
                check("airplane: no radio at all = off", !root.airplaneActive(fakeNet(false, false, false, false), null));
                check("airplane: radios that are on", root.radiosOn(fakeNet(true, true, true, false), fakeBt(true)).join() === "wifi,bluetooth",
                      root.radiosOn(fakeNet(true, true, true, false), fakeBt(true)));
                const n = fakeNet(true, true, false, false), b = fakeBt(false);
                check("restore: only what was on", root.radiosToRestore("wifi", n, b).join() === "wifi", root.radiosToRestore("wifi", n, b));
                check("restore: Bluetooth stays off if it was off", root.radiosToRestore("wifi,wwan", n, b).join() === "wifi,wwan");
                check("restore: nothing remembered = all present", root.radiosToRestore("", n, b).join() === "wifi,wwan,bluetooth");
                check("restore: a radio that is gone is dropped", root.radiosToRestore("wifi,bluetooth", fakeNet(true, false, false, false), null).join() === "wifi");
                // ---- night light: reading KWin's answer
                const p = root.power;
                check("power backend loaded", p !== null);
                if (p) {
                    const on = p.parseNightLight("({'inhibited': <false>, 'enabled': <true>, 'running': <true>, 'available': <true>, 'mode': <uint32 1>},)");
                    check("night light: enabled and running", on.known && on.available && on.enabled && on.running, on);
                    const off = p.parseNightLight("({'inhibited': <false>, 'enabled': <false>, 'running': <false>, 'available': <true>},)");
                    check("night light: not set up", off.known && off.available && !off.enabled && !off.running, off);
                    const none = p.parseNightLight("");
                    check("night light: no answer is unknown", !none.known && !none.available, none);
                    p.applyNightLight("({'enabled': <true>, 'running': <false>, 'available': <true>},)");
                    check("night light tile off while not running", !p.nightLightOn && p.hasNightLight);
                    p.applyNightLight("({'enabled': <true>, 'running': <true>, 'available': <true>},)");
                    check("night light tile on when enabled and running (and not inhibited here)", p.nightLightOn === !p.nightLightInhibited, [p.nightLightOn, p.nightLightInhibited]);
                    p.applyNightLight("({'enabled': <true>, 'running': <true>, 'available': <false>},)");
                    check("night light tile hidden when unavailable", !p.hasNightLight && !p.nightLightOn);
                    p.applyNightLight("");
                }
                break;
            }
            case 1: {
                // ---- Tile: keyboard
                let toggled = 0, details = 0;
                const tile = make("Tile.qml", { iconName: "network-wireless", text: "Wi-Fi", checked: true, hasDetails: true, width: 150, x: 10, y: 10 });
                tile.toggled.connect(() => toggled++);
                tile.detailsRequested.connect(() => details++);
                check("tile takes focus with Tab", tile.mainItem.activeFocusOnTab && tile.chevronItem.activeFocusOnTab);
                check("tile switch has a role and name", tile.mainItem.Accessible.role === Accessible.CheckBox && tile.mainItem.Accessible.name === "Wi-Fi" && tile.mainItem.Accessible.checked);
                check("tile arrow has a role and name", tile.chevronItem.Accessible.role === Accessible.Button && tile.chevronItem.Accessible.name.indexOf("Wi-Fi") >= 0, tile.chevronItem.Accessible.name);
                press(tile.mainItem, Qt.Key_Space);
                press(tile.mainItem, Qt.Key_Return);
                press(tile.mainItem, Qt.Key_Enter);
                check("Space, Return and Enter switch the tile", toggled === 3 && details === 0, [toggled, details]);
                keys.keyClick(Qt.Key_Right);
                check("Right moves to the arrow", tile.chevronItem.activeFocus);
                keys.keyClick(Qt.Key_Space);
                check("Space on the arrow opens the details", details === 1 && toggled === 3, [toggled, details]);
                keys.keyClick(Qt.Key_Left);
                check("Left moves back to the switch", tile.mainItem.activeFocus);
                const plain = make("Tile.qml", { iconName: "redshift-status-on", text: "Night light", hasDetails: false, width: 150, x: 10, y: 120 });
                check("tile without details has no focus stop on the arrow", !plain.chevronItem.activeFocusOnTab);
                break;
            }
            case 2: {
                // ---- ListRow: keyboard
                let clicked = 0;
                const row = make("ListRow.qml", { title: "Home", subtitle: "Connected", iconName: "network-wireless", width: 200, x: 200, y: 10 });
                row.clicked.connect(() => clicked++);
                check("row takes focus with Tab", row.activeFocusOnTab);
                check("row has a role and name", row.Accessible.role === Accessible.ListItem && row.Accessible.name === "Home, Connected", row.Accessible.name);
                press(row, Qt.Key_Space);
                press(row, Qt.Key_Return);
                check("Space and Return activate the row", clicked === 2, clicked);
                break;
            }
            case 3: {
                // ---- configuration page "General" loads and shows the key
                const cfg = make("ConfigGeneral.qml", {});
                check("config page loads", cfg !== null);
                if (cfg) {
                    // (Plasma fills the cfg_ values from main.xml; here only the default is known)
                    check("config page knows the default", cfg.cfg_volumeStepDefault === 5);
                    cfg.cfg_volumeStep = 10;
                    check("config page: value reaches the control", cfg.cfg_volumeStep === 10);
                }
                const cm = Qt.createComponent(Qt.resolvedUrl("../config/config.qml"));
                check("config model loads", cm.status === Component.Ready, cm.errorString());
                break;
            }
            case 4: {
                // ---- slider: wheel steps sum up (touchpads), horizontal deltas are ignored
                const got = [];
                const sl = make("SliderRow.qml", { iconName: "audio-volume-high", value: 50, to: 100, width: 300, x: 10, y: 300 });
                sl.moved.connect(v => got.push(v));
                const mid = sl.mapToItem(panel, 150, 10);
                for (let i = 0; i < 3; ++i) keys.mouseWheel(panel, mid.x, mid.y, 0, 30);
                check("small touchpad deltas do not move it yet", got.length === 0, got);
                keys.mouseWheel(panel, mid.x, mid.y, 0, 30);
                check("together they make one 5 % step", got.length === 1 && got[0] === 55, got);
                keys.mouseWheel(panel, mid.x, mid.y, 120, 0);
                check("horizontal wheel does nothing", got.length === 1, got);
                keys.mouseWheel(panel, mid.x, mid.y, 0, -240);
                check("a big delta makes several steps at once", got.length === 2 && got[1] === 40, got);
                break;
            }
            case 5: {
                // ---- Bluetooth: the list shows paired devices only (so "No paired devices" can appear)
                const src = Qt.createQmlObject('import QtQml.Models; ListModel { ListElement { Name: "A"; Paired: false } ListElement { Name: "B"; Paired: true } }', panel);
                made.push(src);
                const pm = make("PairedModel.qml", { sourceModel: src });
                check("only paired devices are listed", pm !== null && pm.count === 1, pm ? pm.count : -1);
                src.setProperty(0, "Paired", true);
                check("pairing a device adds it", pm.count === 2, pm.count);
                src.setProperty(1, "Paired", false);
                src.setProperty(0, "Paired", false);
                check("without paired devices the list is empty", pm.count === 0, pm.count);
                break;
            }
            case 6: {
                // ---- blocking sleep: the real backend against the stand-in
                // PolicyAgent of panel.sh on the private bus (never PowerDevil)
                const p = root.power;
                check("power: blocking sleep is offered", p !== null && p.canBlockSleep === true);
                check("power: not blocked at the start", p !== null && p.sleepBlocked === false);
                check("power: the app that blocks sleep is listed", p !== null && p.blockers.some(b => b.appName === "org.example.player" && b.reason === "Playing a video"), p ? p.blockers : null);
                powerPage = make("PowerPage.qml", { width: 420, height: 480, x: 20, y: 10 });
                break;
            }
            case 7: {
                const row = find(powerPage, "blockSleep");
                check("power page: the switch row is there", row !== null);
                check("power page: the blocking app has a row", find(powerPage, "blocker-org.example.player") !== null);
                check("power page: the row says it is off", row !== null && row.current === false && row.Accessible.role === Accessible.CheckBox && row.Accessible.checked === false);
                check("no hint in the footer while not blocked", find(footer, "sleepBlockedHint").visible === false);
                if (row) press(row, Qt.Key_Space);
                break;
            }
            case 8: {
                const row = find(powerPage, "blockSleep");
                check("Space on the row blocks sleep", root.power.sleepBlocked === true);
                check("power page: row and switch show it", row.current === true && row.Accessible.checked === true && find(powerPage, "blockSleepSwitch").checked === true);
                check("our own block is not listed as an app", root.power.blockers.length === 1 && root.power.blockers[0].appName === "org.example.player" && root.power.blockers[0].allowed === true, root.power.blockers);
                check("the footer shows the hint while blocked", find(footer, "sleepBlockedHint").visible === true);
                check("the tooltip of the panel button says it", root.toolTipSubText.indexOf("blocked") >= 0, root.toolTipSubText);
                press(row, Qt.Key_Return);
                break;
            }
            case 9:
                check("Return on the row releases it", root.power.sleepBlocked === false && find(powerPage, "blockSleepSwitch").checked === false);
                check("the hint is gone", find(footer, "sleepBlockedHint").visible === false);
                // left on: panel.sh checks that it ends with the plasmoid
                root.power.setSleepBlocked(true);
                break;
            case 10:
                check("blocked again through the backend", root.power.sleepBlocked === true);
                break;
            case 11:
                for (const o of made) if (o) o.destroy();
                running = false;
                console.warn("RESULT", passed, "passed,", failed, "failed");
                break;
            }
        }
    }
