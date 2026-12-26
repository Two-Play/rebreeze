    // appended by panel.sh to its private copy of QuickPanel.qml (mode "look"),
    // where the backends are the stand-ins of tests/fakes: nothing real is
    // switched. Checks that hovering and pressing never move or resize anything,
    // that every part uses the one highlight, and takes the pictures.
    TestCase {
        id: keys
        name: "look"
        when: false
        visible: false
    }
    // the popup's background for the pictures (the dialog draws it in a panel)
    Rectangle {
        anchors.fill: parent
        z: -1
        color: Kirigami.Theme.backgroundColor
    }
    // a piece of "panel" for the button
    Rectangle {
        id: strip
        visible: false
        z: 100
        width: 260
        height: 44
        color: Kirigami.Theme.backgroundColor
    }
    Timer {
        property int step: 0
        property int passed: 0
        property int failed: 0
        property var made: []
        property var tile: null
        property var button: null
        property var before: null
        interval: 600
        repeat: true
        running: true
        function check(name, ok, detail) {
            if (ok) { passed++; console.warn("PASS", name); }
            else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
        }
        function shot(item, name) {
            if (TEST_SHOTS === "") return;
            item.grabToImage(r => r.saveToFile(TEST_SHOTS + "/" + name + ".png"));
        }
        function geometry(item) {
            const p = item.mapToItem(panel, 0, 0);
            return [Math.round(p.x * 100), Math.round(p.y * 100), Math.round(item.width * 100), Math.round(item.height * 100), item.scale].join();
        }
        function make(file, parent, props) {
            const comp = Qt.createComponent(file);
            if (comp.status !== Component.Ready) { console.warn("FAIL", file, comp.errorString()); failed++; return null; }
            const o = comp.createObject(parent, props);
            made.push(o);
            return o;
        }
        onTriggered: {
            switch (step++) {
            case 0:
                break;   // let the popup settle
            case 1:
                check("the tiles are there", tileGrid.children.length >= 6, tileGrid.children.length);
                shot(panel, "panel");
                tile = tileGrid.children[0];
                before = geometry(tile.mainItem) + "/" + geometry(tile);
                keys.mouseMove(tile.mainItem, tile.mainItem.width / 2, tile.mainItem.height / 2);
                break;
            case 2:
                check("hovering a tile does not move or resize it", geometry(tile.mainItem) + "/" + geometry(tile) === before, before);
                shot(panel, "tile-hover");
                keys.mousePress(tile.mainItem, tile.mainItem.width / 2, tile.mainItem.height / 2);
                break;
            case 3:
                check("pressing a tile does not move or resize it", geometry(tile.mainItem) + "/" + geometry(tile) === before, before);
                shot(panel, "tile-pressed");
                // let go outside: no click
                keys.mouseMove(panel, 2, 2);
                keys.mouseRelease(panel, 2, 2);
                break;
            case 4: {
                // ---- the button in the panel
                strip.visible = true;
                button = make("CompactButton.qml", strip, { height: 44 });
                if (button) {
                    button.width = Qt.binding(() => button.Layout.minimumWidth);
                    button.x = 20;
                }
                break;
            }
            case 5:
                // (in this window the popup counts as open: the faint plate)
                check("the panel button has the shared highlight, at rest", button.children[0].level === (root.expanded ? 0.07 : 0) && button.children[0].inset === 3 && button.children[0].radius === 6);
                before = geometry(button) + "/" + geometry(button.children[1]);
                shot(strip, "button");
                keys.mouseMove(button, button.width / 2, button.height / 2);
                break;
            case 6:
                check("hovering the panel button does not move or resize it", geometry(button) + "/" + geometry(button.children[1]) === before, before);
                check("hover: the plate of the task bar (0.10)", button.children[0].level === 0.10, button.children[0].level);
                shot(strip, "button-hover");
                keys.mousePress(button, button.width / 2, button.height / 2);
                break;
            case 7:
                check("pressing the panel button does not move or resize it", geometry(button) + "/" + geometry(button.children[1]) === before, before);
                check("pressed: 0.14", button.children[0].level === 0.14, button.children[0].level);
                shot(strip, "button-pressed");
                keys.mouseMove(strip, 250, 40);
                keys.mouseRelease(strip, 250, 40);
                button.forceActiveFocus(Qt.TabFocusReason);
                break;
            case 8:
                check("keyboard focus shows the ring, not the hover plate", button.children[0].focused && button.children[0].level < 0.10 && button.children[0].children[1].visible);
                check("open popup: the plate stays faintly (0.07)", button.children[0].open === root.expanded && button.children[0].openLevel === 0.07);
                shot(strip, "button-focus");
                break;
            case 9:
                strip.visible = false;
                // ---- pages: the keyboard goes along
                tile.chevronItem.forceActiveFocus(Qt.TabFocusReason);
                panel.page = "network";
                break;
            case 10:
                check("an opened page takes the keyboard (back button)", detail.item !== null && detail.item.backItem.activeFocus === true);
                shot(panel, "page-network");
                // a wrong password: the network we tried goes connecting, then back
                detail.item.tryingFor = "Workshop";
                root.net.model.setProperty(2, "ConnectionState", 1);
                break;
            case 11:
                root.net.model.setProperty(2, "ConnectionState", 0);
                break;
            case 12:
                check("a failed Wi-Fi attempt is said and asks again", detail.item.failedFor === "Workshop" && detail.item.askingFor === "Workshop" && detail.item.tryingFor === "", [detail.item.failedFor, detail.item.askingFor]);
                check("the password field of that network shows", (() => {
                    const list = detail.item.listItem;
                    for (let i = 0; i < list.count; ++i) {
                        const row = list.itemAtIndex(i);
                        if (row && row.title === "Workshop") return row.showExtra === true && row.height > list.itemAtIndex(0).height;
                    }
                    return false;
                })());
                shot(panel, "page-network-failed");
                break;
            case 13:
                detail.item.backItem.forceActiveFocus();
                keys.keyClick(Qt.Key_Escape);
                break;
            case 14:
                check("Escape goes back to the main page", panel.page === "");
                check("and the keyboard returns to where it came from", tile.chevronItem.activeFocus === true);
                panel.page = "bluetooth";
                break;
            case 15: shot(panel, "page-bluetooth"); panel.page = "audio"; break;
            case 16: shot(panel, "page-audio"); panel.page = "power"; break;
            case 17:
                shot(panel, "page-power");
                root.power.setSleepBlocked(true);
                break;
            case 18:
                shot(panel, "page-power-blocked");
                break;
            case 19:
                root.power.setSleepBlocked(false);
                panel.page = "";
                for (const o of made) if (o) o.destroy();
                running = false;
                console.warn("RESULT", passed, "passed,", failed, "failed");
                break;
            }
        }
    }
