    // appended by panel.sh (mode "startbutton") to its private copy of
    // StartMenu.qml: makes the panel button on its own and checks that it
    // answers the pointer like every ReBreeze panel button (PanelHighlight.qml).
    // The menu itself is tested by startmenu.sh.
    TestCase {
        id: keys
        name: "startbutton"
        when: false
        visible: false
    }
    Rectangle {
        id: strip
        z: 100
        width: 120
        height: 44
        color: Kirigami.Theme.backgroundColor
    }
    Timer {
        property int step: 0
        property int passed: 0
        property int failed: 0
        property var button: null
        property var plate: null
        property string before
        interval: 600
        repeat: true
        running: true
        function check(name, ok, detail) {
            if (ok) { passed++; console.warn("PASS", name); }
            else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
        }
        function shot(name) {
            if (TEST_SHOTS !== "") strip.grabToImage(r => r.saveToFile(TEST_SHOTS + "/" + name + ".png"));
        }
        function geometry() {
            const icon = button.children[1];
            return [button.x, button.y, button.width, button.height, icon.x, icon.y, icon.width, icon.height, icon.scale].join();
        }
        onTriggered: {
            switch (step++) {
            case 0: {
                const comp = Qt.createComponent("StartButton.qml");
                check("the button loads", comp.status === Component.Ready, comp.errorString());
                button = comp.createObject(strip, { x: 38, width: 44, height: 44 });
                plate = button ? button.children[0] : null;
                break;
            }
            case 1:
                check("it has the shared highlight, at rest", plate !== null && plate.level === (root.expanded ? 0.07 : 0) && plate.inset === 3 && plate.radius === 6, plate ? [plate.level, plate.inset, plate.radius] : null);
                before = geometry();
                shot("start");
                keys.mouseMove(button, 22, 22);
                break;
            case 2:
                check("hover: the plate of the task bar (0.10)", plate.level === 0.10 && plate.hovered, plate.level);
                check("hover moves and resizes nothing", geometry() === before, [before, geometry()]);
                shot("start-hover");
                keys.mousePress(button, 22, 22);
                break;
            case 3:
                check("pressed: 0.14", plate.level === 0.14, plate.level);
                check("pressing moves and resizes nothing", geometry() === before, [before, geometry()]);
                shot("start-pressed");
                keys.mouseMove(strip, 2, 2);
                keys.mouseRelease(strip, 2, 2);
                button.forceActiveFocus(Qt.TabFocusReason);
                break;
            case 4:
                check("keyboard focus shows the ring", plate.focused === true && plate.children[1].visible === true);
                check("the button has a role and a name", button.Accessible.role === Accessible.Button && button.Accessible.name !== "");
                shot("start-focus");
                break;
            case 5:
                button.destroy();
                running = false;
                console.warn("RESULT", passed, "passed,", failed, "failed");
                break;
            }
        }
    }
