/*
    Switches the settings that talk to real system services and puts each
    one back right away: power mode and Bluetooth. Unlike pages.qml this
    CHANGES THE REAL SYSTEM for a moment, so run it only on purpose:

    REBREEZE_TEST_QML=tests/system.qml tests/run.sh

    Automatic time is left out on purpose: switching it asks for the
    administrator password.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import ReBreeze.Settings

QQC2.ApplicationWindow {
    id: win
    width: 1200
    height: 800
    visible: true

    property int failed: 0
    property int passed: 0
    property var page: null
    property string profileBefore: ""
    property string profileTarget: ""
    property bool btBefore: false

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function find(root, title) {
        if (!root) return null;
        if (root.title === title && (root.switched || root.activated || root.clicked)) return root;
        const kids = [];
        if (root.contentItem && root.contentItem !== root) kids.push(root.contentItem);
        for (let i = 0; i < (root.children ? root.children.length : 0); ++i) kids.push(root.children[i]);
        for (const k of kids) { const r = find(k, title); if (r) return r; }
        return null;
    }
    function open(file) {
        if (page) page.destroy();
        page = Qt.createComponent("qrc:/qml/" + file).createObject(win.contentItem, { width: 1100, height: 760 });
        return page;
    }
    function profile() {
        const m = Sys.run("busctl", ["get-property", "org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles",
                                     "org.freedesktop.UPower.PowerProfiles", "ActiveProfile"]).match(/"(.*)"/);
        return m ? m[1] : "";
    }
    function btPowered() {
        return /Powered: yes/.test(Sys.run("bluetoothctl", ["show"]));
    }

    property var steps: [
        // ---- Power mode ---------------------------------------------------
        () => {
            open("PowerPage.qml");
            profileBefore = profile();
            const other = page.profiles.find(p => p !== profileBefore);
            profileTarget = other || "";
            if (profileTarget !== "") Sys.setProp("system", page.ppd, page.ppdPath, page.ppd, "ActiveProfile", profileTarget);
        },
        () => {
            if (profileTarget === "") return;
            Sys.touch();
            check("power mode switched", profile() === profileTarget, [profile(), profileTarget]);
            check("page shows new mode", page.activeProfile === profileTarget);
            Sys.setProp("system", page.ppd, page.ppdPath, page.ppd, "ActiveProfile", profileBefore);
        },
        () => {
            Sys.touch();
            if (profileTarget !== "") check("power mode back", profile() === profileBefore && page.activeProfile === profileBefore);
        },

        // ---- Bluetooth ----------------------------------------------------
        () => { open("BluetoothPage.qml"); },
        () => {
            btBefore = btPowered();
            check("bluetooth page matches", page.on === btBefore);
            find(page, "Bluetooth").switched(!btBefore);
        },
        () => {},
        () => {
            check("bluetooth switched", btPowered() === !btBefore && page.on === !btBefore, [btPowered(), page.on]);
            find(page, "Bluetooth").switched(btBefore);
        },
        () => {},
        () => check("bluetooth back", btPowered() === btBefore && page.on === btBefore, [btPowered(), page.on])
    ]

    Timer {
        interval: 1500
        repeat: true
        running: true
        property int index: 0
        onTriggered: {
            if (index >= win.steps.length) {
                stop();
                // never leave the system changed, even after a failure
                if (win.profileTarget !== "" && win.profile() !== win.profileBefore)
                    Sys.setProp("system", "org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles",
                                "org.freedesktop.UPower.PowerProfiles", "ActiveProfile", win.profileBefore);
                console.warn("RESULT", win.passed, "passed,", win.failed, "failed");
                Qt.exit(win.failed > 0 ? 1 : 0);
                return;
            }
            try { win.steps[index](); } catch (e) { win.check("step " + index, false, String(e)); }
            index++;
        }
    }
}
