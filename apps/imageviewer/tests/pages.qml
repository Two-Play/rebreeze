/*
    Draws a few test pictures into the test folder, opens the viewer on
    them and goes through what it can do: the folder's order, the facts
    and camera data, the keys, zoom (keys, wheel, dragging), turning, the
    context menu, the film strip, moving a picture to the (private) trash,
    full screen, the slide show, the settings and an empty folder. With
    REBREEZE_IMAGEVIEWER_SHOTS=folder it saves a picture of every state.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.ImageViewer

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property var names: []
    property int before: 0
    property real oldX: 0
    property string bigPath: ""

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
    function detail(label) {
        const d = Viewer.details.find(x => x.label === label);
        return d ? d.value : "";
    }
    function centre(item) {
        return item.mapToItem(null, item.width / 2, item.height / 2);
    }
    function fileNames() { return Viewer.images.map(u => decodeURIComponent(u.toString()).split("/").pop()); }
    readonly property var view: win ? win.imageView : null

    Component.onCompleted: {
        names = TestTools.makeImages(testPictures);
        check("test pictures made", names.length === 4, names);
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
        check("empty at first", win && !win.hasPicture && find(win.contentItem, "emptyState").visible);
        Viewer.open("file://" + testPictures + "/1 sunset.jpg");
    }

    Timer {
        interval: 1200
        repeat: true
        running: true
        onTriggered: {
            switch (test.step++) {
            case 0: {
                // ---- the folder ----
                check("only pictures, in natural order", JSON.stringify(test.fileNames()) === JSON.stringify(["1 sunset.jpg", "2 forest.png", "3 sea.jpg", "10 small.png"]),
                      test.fileNames());
                check("first picture current", Viewer.currentIndex === 0 && Viewer.fileName === "1 sunset.jpg", Viewer.fileName);
                check("picture shown", test.view.ready && test.view.pictureWidth === 1600 && test.view.pictureHeight === 1000,
                      [test.view.ready, test.view.pictureWidth, test.view.pictureHeight]);
                check("fitted into the window", test.view.fitted && test.view.zoom < 1 && test.view.zoom === test.view.fitZoom, test.view.zoom);
                check("position shown", test.find(test.win.contentItem, "position").text === "1 of 4");
                check("film strip shown", test.find(test.win.contentItem, "filmstrip").visible);
                // ---- facts ----
                check("resolution", test.detail("Resolution") === "1600 × 1000 pixels", test.detail("Resolution"));
                check("file size", /[0-9]/.test(test.detail("Size")) && test.detail("Name") === "1 sunset.jpg", Viewer.details);
                check("modified date", test.detail("Modified") !== "");
                check("camera from EXIF", test.detail("Camera") === "Testcam X100", Viewer.details);
                check("exposure from EXIF", test.detail("ISO") === "200" && test.detail("Exposure time") !== "" && test.detail("Aperture") !== "",
                      [test.detail("ISO"), test.detail("Exposure time"), test.detail("Aperture")]);
                check("date taken from EXIF", test.detail("Taken") !== "");
                test.shot("viewer");
                Viewer.showInfo = true;
                break;
            }
            case 1: {
                const pane = test.find(test.win.contentItem, "infoPane");
                check("info pane opens", pane !== null && pane.visible && pane.width > 0);
                check("camera card", test.find(pane, "infoCard-Camera") !== null && test.find(pane, "info-Camera") !== null);
                check("zoom follows the narrower view", test.view.fitted && Math.abs(test.view.zoom - test.view.fitZoom) < 0.0001);
                test.shot("info");
                TestTools.key(test.win, Qt.Key_Right);
                break;
            }
            case 2: {
                check("right arrow: next picture", Viewer.currentIndex === 1 && Viewer.fileName === "2 forest.png", Viewer.fileName);
                check("film strip follows", test.find(test.win.contentItem, "filmstrip").currentIndex === 1);
                Viewer.showInfo = false;
                TestTools.key(test.win, Qt.Key_End);
                break;
            }
            case 3: {
                check("End: last picture", Viewer.currentIndex === 3, Viewer.currentIndex);
                check("small picture not enlarged", test.view.ready && test.view.zoom === 1 && test.view.fitted, test.view.zoom);
                test.shot("small");
                TestTools.key(test.win, Qt.Key_Left);
                break;
            }
            case 4: {
                check("left arrow: previous picture", Viewer.currentIndex === 2, Viewer.currentIndex);
                check("camera orientation applied", Viewer.imageSize.width === 640 && Viewer.imageSize.height === 480
                      && test.view.pictureWidth === 640 && test.view.pictureHeight === 480,
                      [Viewer.imageSize.width, Viewer.imageSize.height, test.view.pictureWidth, test.view.pictureHeight]);
                test.shot("orientation");
                TestTools.key(test.win, Qt.Key_Home);
                break;
            }
            case 5: {
                check("Home: first picture", Viewer.currentIndex === 0);
                const z = test.view.zoom;
                TestTools.key(test.win, Qt.Key_Plus, Qt.ControlModifier);
                check("Ctrl+Plus zooms in", test.view.zoom > z && !test.view.fitted, [z, test.view.zoom]);
                const z2 = test.view.zoom;
                TestTools.wheel(test.win, test.centre(test.view), 120, Qt.ControlModifier);
                check("Ctrl+wheel zooms in", test.view.zoom > z2, [z2, test.view.zoom]);
                const z3 = test.view.zoom;
                TestTools.wheel(test.win, test.centre(test.view), 240);
                check("wheel zooms in", test.view.zoom > z3, [z3, test.view.zoom]);
                check("larger than the view: can be dragged", test.view.pannable);
                test.oldX = test.view.flickable.contentX;
                const c = test.centre(test.view);
                TestTools.drag(test.win, c, Qt.point(c.x + 150, c.y + 60));
                break;
            }
            case 6: {
                check("dragging moves the picture", Math.abs(test.view.flickable.contentX - test.oldX) > 50, [test.oldX, test.view.flickable.contentX]);
                test.shot("zoomed");
                TestTools.key(test.win, Qt.Key_0, Qt.ControlModifier);
                check("Ctrl+0 fits again", test.view.fitted && test.view.zoom === test.view.fitZoom);
                TestTools.key(test.win, Qt.Key_1, Qt.ControlModifier);
                check("Ctrl+1 actual size", Math.abs(test.view.zoom - 1) < 0.0001 && !test.view.fitted, test.view.zoom);
                TestTools.click(test.win, test.centre(test.view), Qt.LeftButton, true);
                check("double click fits", test.view.fitted);
                TestTools.key(test.win, Qt.Key_R, Qt.ControlModifier);
                check("Ctrl+R turns right", test.view.rotation === 90);
                const frame = test.find(test.view, "frame");
                check("turned picture fitted", test.view.fitted && Math.abs(frame.width - 1000 * test.view.zoom) < 1
                      && frame.height <= test.view.height + 1, [frame.width, frame.height, test.view.zoom]);
                test.shot("rotated");
                break;
            }
            case 7: {
                TestTools.key(test.win, Qt.Key_R, Qt.ControlModifier | Qt.ShiftModifier);
                check("Ctrl+Shift+R turns left", test.view.rotation === 0);
                // ---- context menu ----
                TestTools.click(test.win, test.centre(test.view), Qt.RightButton);
                const ids = test.win.menu.lastIds;
                check("context menu", ["showInFolder", "copy", "rotateLeft", "slideshow", "delete", "openWithOther"]
                      .every(i => ids.indexOf(i) >= 0), ids);
                test.win.menu.close();
                break;
            }
            case 8: {
                // ---- film strip ----
                const thumb = test.find(test.win.contentItem, "thumb-2");
                check("film strip has previews", thumb !== null && thumb.visible);
                if (thumb) TestTools.click(test.win, test.centre(thumb));
                break;
            }
            case 9: {
                check("click in the film strip", Viewer.currentIndex === 2, Viewer.currentIndex);
                Viewer.currentIndex = 0;
                // ---- delete ----
                test.find(test.win.contentItem, "delete").clicked();
                break;
            }
            case 10: {
                check("asks before deleting", test.win.deleteDialog.opened);
                // the picture changes while the dialog is open (B-01): it still deletes the one it asked about
                Viewer.currentIndex = 1;
                test.shot("delete");
                test.win.deleteDialog.accept();
                break;
            }
            case 11: {
                check("moved to the trash", !TestTools.exists(testPictures + "/1 sunset.jpg") && TestTools.trash().indexOf("1 sunset.jpg") >= 0,
                      TestTools.trash());
                check("next picture shown", Viewer.count === 3 && Viewer.fileName === "2 forest.png", [Viewer.count, Viewer.fileName]);
                check("trash message", test.win.toast.indexOf("1 sunset.jpg") >= 0, test.win.toast);
                test.shot("trashed");
                // ---- full screen ----
                TestTools.key(test.win, Qt.Key_F11);
                break;
            }
            case 12: {
                check("F11: full screen", test.win.fullScreen && !test.find(test.win.contentItem, "topBar").visible
                      && !test.find(test.win.contentItem, "filmstrip").visible);
                test.win.showPeek();
                test.shot("fullscreen");
                check("controls after moving the mouse", test.find(test.win.contentItem, "floatingBar").visible);
                TestTools.key(test.win, Qt.Key_Escape);
                break;
            }
            case 13: {
                check("Escape leaves full screen", !test.win.fullScreen && test.find(test.win.contentItem, "topBar").visible);
                // ---- slide show ----
                Viewer.slideshowInterval = 1;
                test.before = Viewer.currentIndex;
                TestTools.key(test.win, Qt.Key_F5);
                check("F5: slide show", test.win.slideshow && test.win.immersive);
                break;
            }
            case 14: {
                check("slide show goes on", Viewer.currentIndex !== test.before, [test.before, Viewer.currentIndex]);
                test.shot("slideshow");
                TestTools.key(test.win, Qt.Key_Escape);
                break;
            }
            case 15: {
                check("Escape ends the slide show", !test.win.slideshow && !test.win.fullScreen);
                // ---- settings ----
                test.win.page = "settings";
                break;
            }
            case 16: {
                const page = test.win.pageItem;
                check("settings page", page !== null && ["wheelCard", "intervalCard", "sortCard", "wrapCard", "filmstripCard", "confirmCard",
                                                       "backgroundCard", "enlargeCard"].every(n => test.find(page, n) !== null));
                test.shot("settings");
                Viewer.wheelZooms = false;
                Viewer.background = "black";
                check("settings saved", TestTools.configFile("rebreeze-imageviewerrc").indexOf("WheelZooms=false") >= 0,
                      TestTools.configFile("rebreeze-imageviewerrc"));
                test.find(page, "settingsBack").clicked();
                break;
            }
            case 17: {
                check("back to the picture", test.win.page === "viewer" && test.view.visible);
                test.before = Viewer.currentIndex;
                TestTools.wheel(test.win, test.centre(test.view), -120);
                check("wheel goes to the next picture (setting)", Viewer.currentIndex === (test.before + 1) % Viewer.count,
                      [test.before, Viewer.currentIndex]);
                test.shot("black");
                Viewer.resetSettings();
                check("default settings restored", Viewer.wheelZooms && Viewer.background === "window"
                      && TestTools.configFile("rebreeze-imageviewerrc").indexOf("WheelZooms") < 0);
                // ---- a large picture (B-03) ----
                test.bigPath = TestTools.makeLargeImage(testPictures + "/large", 8000, 6000);
                check("large test picture made", test.bigPath !== "", test.bigPath);
                Viewer.open("file://" + test.bigPath);
                break;
            }
            case 18: {
                const pic = test.find(test.view, "picture");
                check("large picture shown", test.view.ready && test.view.fitted, [test.view.ready, test.view.fitted]);
                check("zoom maths on the real size", test.view.pictureWidth === 8000 && test.view.pictureHeight === 6000
                      && Viewer.imageSize.width === 8000 && Math.abs(test.view.zoom - Math.min(test.view.flickable.width / 8000, test.view.flickable.height / 6000)) < 0.0001,
                      [test.view.pictureWidth, test.view.pictureHeight, test.view.zoom]);
                check("fitted: decoded no larger than the screen", pic !== null && pic.sourceSize.width > 0 && pic.sourceSize.width <= test.view.decodeLimit
                      && pic.sourceSize.height <= test.view.decodeLimit && !test.view.fullResolution,
                      [pic ? pic.sourceSize.width : -1, pic ? pic.sourceSize.height : -1, test.view.decodeLimit]);
                check("the whole picture is asked for no more than the bound", pic !== null && pic.status === Image.Ready && pic.sourceSize.width === test.view.decodeLimit, pic ? pic.sourceSize.width : -1);
                TestTools.key(test.win, Qt.Key_R, Qt.ControlModifier);
                check("turned: still fitted, size from the file", test.view.rotation === 90 && test.view.fitted && test.view.pictureWidth === 8000
                      && !test.view.fullResolution, [test.view.rotation, test.view.fitted]);
                TestTools.key(test.win, Qt.Key_R, Qt.ControlModifier | Qt.ShiftModifier);
                TestTools.key(test.win, Qt.Key_1, Qt.ControlModifier);
                check("100 %: full resolution wanted", Math.abs(test.view.zoom - 1) < 0.0001 && test.view.fullResolution, [test.view.zoom, test.view.fullResolution]);
                break;
            }
            case 19: {
                const pic = test.find(test.view, "picture");
                check("100 %: decoded in full", test.view.ready && pic !== null && pic.sourceSize.width === 0 || pic.sourceSize.width === 8000,
                      [test.view.ready, pic ? pic.sourceSize.width : -1]);
                check("100 %: can be dragged", test.view.pannable && test.view.pictureWidth === 8000);
                TestTools.key(test.win, Qt.Key_0, Qt.ControlModifier);
                check("fitted again, size unchanged", test.view.fitted && test.view.pictureWidth === 8000 && test.view.zoom === test.view.fitZoom);
                // ---- several pictures given (B-05) ----
                Viewer.openFirst(["file://" + testPictures + "/2 forest.png", "file://" + test.bigPath, "file://" + testPictures + "/notes.txt"]);
                break;
            }
            case 20: {
                check("several files: just these", Viewer.count === 2 && Viewer.fileName === "2 forest.png", [Viewer.count, Viewer.fileName]);
                // ---- trash and undo ----
                Viewer.trashFile("file://" + test.bigPath);
                break;
            }
            case 21: {
                check("trashed, with Undo offered", Viewer.count === 1 && TestTools.trash().indexOf("big.png") >= 0 && test.win.toastUndo,
                      [Viewer.count, TestTools.trash(), test.win.toastUndo]);
                check("Undo is the message's button", test.find(test.win.contentItem, "toast").actionText !== "", test.find(test.win.contentItem, "toast").actionText);
                Viewer.undoTrash();
                break;
            }
            case 22: {
                check("undo: file is back", TestTools.exists(test.bigPath) && TestTools.trash().indexOf("big.png") < 0 && Viewer.count === 2,
                      [TestTools.exists(test.bigPath), TestTools.trash(), Viewer.count]);
                // ---- a folder without pictures ----
                Viewer.open("file://" + testPictures + "/empty");
                break;
            }
            case 23: {
                check("empty folder: open button", !test.win.hasPicture && test.find(test.win.contentItem, "emptyState").visible
                      && test.find(test.win.contentItem, "openButton").visible);
                check("empty folder: message", test.win.toast !== "", test.win.toast);
                test.shot("empty");
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
            }
        }
    }
}
