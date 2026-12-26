/*
    The see-through look (Mica): with the glass setting on and a Plasma
    picture wallpaper in the private configuration, the KWin script tells
    the viewer where its window is, and the window draws the blurred
    wallpaper under its surfaces. Run it with
    REBREEZE_TEST_GLASS=1 REBREEZE_TEST_QML=glass.qml tests/run.sh.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.ImageViewer
import ReBreeze.Ui
import ReBreeze.Ui.Native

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

    Component.onCompleted: {
        TestTools.makeImages(testPictures);
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
        Viewer.open("file://" + testPictures + "/2 forest.png");
        Viewer.showInfo = true;
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: {
            const glass = test.win.windowGlass;
            switch (test.step++) {
            case 0:
                test.win.requestActivate();
                break;
            case 1:
            case 2:
                console.warn("INFO glass active", Style.glass, "blur", Style.blur, "mica", glass && glass.mica,
                             "wallpaper", glass && glass.wallpaper, "offset", glass && glass.offset, "window active", test.win.active, "parent", glass && String(glass.parent), "root", String(test.win.contentItem.parent), "visible", glass && glass.visible, "size", glass && glass.width, glass && glass.height);
                break;
            case 3:
                check("glass setting on", Style.glass && Style.blur);
                check("Mica layer under the window", glass !== null && glass.visible && glass.parent === (test.win.contentItem.parent || test.win.contentItem),
                      glass ? [glass.visible, String(glass.parent)] : null);
                check("KWin told where the window is (Mica)", glass !== null && glass.mica && glass.wallpaper.toString().endsWith("wallpaper.png"),
                      glass ? [glass.mica, String(glass.wallpaper)] : null);
                check("window active (see-through)", test.win.active);
                test.shot("glass");
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
