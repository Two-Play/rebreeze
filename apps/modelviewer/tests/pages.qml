/*
    Opens the 3D viewer on the test models of tests/makemodels.py and goes
    through what it can do: the start page, loading glTF, GLB, OBJ, STL and
    PLY, the numbers of the info pane, the camera (preset sides, turning,
    zooming, moving, reset), the display modes, textures, light and
    background, the animations, a picture of the view, a file that cannot
    be shown, the recent files, the settings and the own title bar. With
    REBREEZE_MODELVIEWER_SHOTS=folder it saves a picture of every state.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick3D
import ReBreeze.ModelViewer

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property real before: 0
    property var mark: null
    readonly property bool german: testLanguage.startsWith("de")
    readonly property var view: win ? win.modelView : null
    readonly property string shot1: testModels + "/../pictures/view.png"
    readonly property string shot2: testModels + "/../pictures/clear.png"
    readonly property string shot3: testModels + "/../pictures/dialog.png"
    property int recentCount: 0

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
    function centre(item) { return item.mapToItem(null, item.width / 2, item.height / 2); }
    function near(a, b, eps) { return Math.abs(a - b) < (eps || 0.01); }
    function angle(a) { return ((a % 360) + 540) % 360 - 180; }
    function open(name) { return Viewer.open("file://" + testModels + "/" + name); }
    function infoText(name) { const r = find(win.contentItem, name); return r ? r.value : "<none>"; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
        win.width = 1180;
        win.height = 760;
    }

    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: {
            const v = test.view;
            const w = test.win;
            switch (test.step++) {
            case 0: {
                // ---- start page without recent files ----
                check("start page", w.page === "start" && test.find(w.contentItem, "startPage").visible);
                check("empty state with an open button", test.find(w.contentItem, "emptyState").visible
                      && test.find(w.contentItem, "openButton").visible);
                check("no model tools on the start page", !test.find(w.contentItem, "tools").visible);
                if (test.german) check("German", i18n("Open file") === "Datei öffnen" && w.displayModeNames.shaded === "Schattiert", i18n("Open file"));
                test.shot("start-empty");
                test.open("cube.gltf");
                break;
            }
            case 1: {
                // ---- glTF: loading, numbers, animations ----
                check("glTF loaded", v.ready && !v.failed, [v.loader.status, v.errorString]);
                check("model page", w.page === "model" && test.find(w.contentItem, "tools").visible);
                check("bounding box 2 × 2 × 2", test.near(v.modelSize.x, 2) && test.near(v.modelSize.y, 2) && test.near(v.modelSize.z, 2), v.modelSize);
                check("file facts", Viewer.fileName === "cube.gltf" && Viewer.format === "glTF 2.0" && /[0-9]/.test(Viewer.fileSize), [Viewer.format, Viewer.fileSize]);
                check("counts of the cube", Viewer.hasStats && Viewer.vertices === 24 && Viewer.triangles === 12 && Viewer.meshes === 1 && Viewer.materials === 1,
                      [Viewer.vertices, Viewer.triangles, Viewer.meshes, Viewer.materials]);
                check("two animations with names and lengths", Viewer.animations.length === 2 && Viewer.animations[0].name === "Spin"
                      && test.near(Viewer.animations[0].seconds, 2) && Viewer.animations[1].name === "Hop" && test.near(Viewer.animations[1].seconds, 1),
                      Viewer.animations);
                check("a timeline per animation", v.timelines.length === 2, v.timelines.length);
                check("animations start at once", v.playing && test.find(w.contentItem, "animationBar").visible);
                check("in the recent files", Viewer.recentFiles.length === 1 && Viewer.recentFiles[0].name === "cube.gltf");
                check("floor shadow and grid shown", v.floorShadow.visible && v.grid.visible);
                check("model framed from the usual side", test.near(v.yaw, v.defaultYaw, 0.5) && test.near(v.pitch, v.defaultPitch, 0.5) && v.framed,
                      [v.yaw, v.pitch]);
                test.before = v.time;
                test.shot("cube");
                break;
            }
            case 2: {
                check("time runs while playing", v.time !== test.before, [test.before, v.time]);
                TestTools.key(w, Qt.Key_Space);
                check("Space pauses", !v.playing);
                v.seek(0.5);
                const t = v.timelines[0];
                check("time line follows the time", t.enabled && test.near(t.currentFrame, 500, 1) && !v.timelines[1].enabled, [t.currentFrame, t.enabled]);
                check("time label", test.find(w.contentItem, "timeLabel").text.indexOf("0:02") >= 0, test.find(w.contentItem, "timeLabel").text);
                w.run("animation:1");
                check("second animation", v.animationIndex === 1 && test.near(v.duration, 1) && v.timelines[1].enabled && !v.timelines[0].enabled,
                      [v.animationIndex, v.duration]);
                check("picker names it", test.find(w.contentItem, "animationPicker").text === "Hop");
                w.run("speed:2");
                check("speed", v.speed === 2 && test.find(w.contentItem, "speed").text.indexOf("2") === 0, test.find(w.contentItem, "speed").text);
                v.seek(0.5);
                test.shot("animation");
                v.playing = true;
                test.before = v.time;
                break;
            }
            case 3: {
                check("plays faster", v.time !== test.before);
                v.playing = false;
                w.run("animation:0");
                v.seek(0);
                // ---- camera ----
                TestTools.key(w, Qt.Key_1);
                break;
            }
            case 4: {
                check("1: front", test.near(test.angle(v.yaw), 0, 0.5) && test.near(v.pitch, 0, 0.5), [v.yaw, v.pitch]);
                test.shot("view-front");
                TestTools.key(w, Qt.Key_5);
                break;
            }
            case 5: {
                check("5: top", test.near(v.pitch, 90, 0.5), v.pitch);
                test.shot("view-top");
                w.run("side:right");
                break;
            }
            case 6: {
                check("right side from the menu", test.near(test.angle(v.yaw), 90, 0.5) && test.near(v.pitch, 0, 0.5), [v.yaw, v.pitch]);
                TestTools.key(w, Qt.Key_6);
                break;
            }
            case 7: {
                check("6: bottom", test.near(v.pitch, -90, 0.5), v.pitch);
                TestTools.key(w, Qt.Key_R);
                break;
            }
            case 8: {
                check("R: reset view", test.near(v.yaw, v.defaultYaw, 0.5) && test.near(v.pitch, v.defaultPitch, 0.5)
                      && test.near(v.distance, v.frameDistance(), 0.01 * v.distance), [v.yaw, v.pitch, v.distance, v.frameDistance()]);
                const c = test.centre(v);
                test.before = v.yaw;
                TestTools.drag(w, c, Qt.point(c.x + 100, c.y + 50), Qt.LeftButton);
                check("left button turns around the model", test.near(v.yaw, test.before - 40, 2) && test.near(v.pitch, v.defaultPitch + 20, 2),
                      [test.before, v.yaw, v.pitch]);
                test.before = v.distance;
                TestTools.wheel(w, c, 240);
                check("wheel comes nearer", v.distance < test.before * 0.9 && !v.framed, [test.before, v.distance]);
                test.mark = v.target;
                TestTools.drag(w, c, Qt.point(c.x + 120, c.y), Qt.RightButton);
                check("right button moves the view", v.target.minus(test.mark).length() > 0.1, [test.mark, v.target]);
                test.mark = v.target;
                TestTools.drag(w, c, Qt.point(c.x, c.y + 80), Qt.MiddleButton);
                check("middle button moves the view", v.target.minus(test.mark).length() > 0.1, [test.mark, v.target]);
                test.shot("view-moved");
                test.find(w.contentItem, "resetView").clicked();
                break;
            }
            case 9: {
                check("reset button frames the model", test.near(v.target.y, 1, 0.01) && test.near(v.target.x, 0, 0.01) && v.framed
                      && test.near(v.distance, v.frameDistance(), 0.01 * v.distance), [v.target, v.distance]);
                // the context menu of the view
                TestTools.click(w, test.centre(v), Qt.RightButton);
                check("right click opens the menu", w.menu.lastIds.indexOf("reset") >= 0 && w.menu.lastIds.indexOf("screenshot") >= 0, w.menu.lastIds);
                w.menu.close();
                // ---- display modes ----
                TestTools.key(w, Qt.Key_W);
                break;
            }
            case 10: {
                check("W: wireframe", Viewer.displayMode === "wireframe" && v.view.environment.debugSettings.wireframeEnabled);
                test.shot("mode-wireframe");
                Viewer.displayMode = "shadedWireframe";
                break;
            }
            case 11: {
                check("shaded with wireframe", !v.view.environment.debugSettings.wireframeEnabled && v.overlay.visible
                      && v.overlay.environment.debugSettings.wireframeEnabled);
                test.shot("mode-shaded-wireframe");
                Viewer.displayMode = "normals";
                break;
            }
            case 12: {
                check("normals", v.view.environment.debugSettings.materialOverride === DebugSettings.Normals && !v.overlay.visible && !v.grid.visible && !v.floorShadow.visible);
                test.shot("mode-normals");
                Viewer.displayMode = "uv";
                break;
            }
            case 13: {
                check("UV check on every model", v.checkerCount() === 1 && v.view.environment.debugSettings.materialOverride === DebugSettings.None, v.checkerCount());
                test.shot("mode-uv");
                Viewer.displayMode = "shaded";
                check("own materials back", v.checkerCount() === 0 && v.textureCount() > 0, v.textureCount());
                TestTools.key(w, Qt.Key_T);
                check("T: textures off", !Viewer.textures && v.textureCount() === 0, v.textureCount());
                break;
            }
            case 14: {
                test.shot("textures-off");
                Viewer.textures = true;
                check("textures on again", v.textureCount() > 0);
                // ---- light and background in the scene pane ----
                Viewer.pane = "scene";
                Viewer.lighting = "outdoor";
                Viewer.background = "light";
                break;
            }
            case 15: {
                const pane = test.find(w.contentItem, "sidePane");
                check("scene pane", pane && pane.visible && test.find(pane, "scenePage") !== null);
                const tabs = test.find(pane, "paneTabs"), close = test.find(pane, "closePane");
                check("pane tabs hug their tabs, close button at the edge",
                      Math.abs(tabs.width - tabs.implicitWidth) < 1
                      && close.mapToItem(pane, close.width, 0).x > pane.width - 20,
                      tabs.width + " / " + tabs.implicitWidth);
                check("outdoor light chosen", test.find(pane, "light-outdoor").current && v.view.environment.lightProbe !== null);
                check("light background", test.find(pane, "background-light").current);
                test.shot("scene-outdoor-light");
                test.find(pane, "light-neutral").clicked();
                test.find(pane, "background-gradient").clicked();
                break;
            }
            case 16: {
                check("tiles choose light and background", Viewer.lighting === "neutral" && Viewer.background === "gradient");
                test.shot("scene-neutral-gradient");
                Viewer.lighting = "studio";
                Viewer.showGrid = false;
                Viewer.showShadow = false;
                check("grid and shadow off", !v.grid.visible && !v.floorShadow.visible);
                test.shot("floor-off");
                Viewer.showGrid = true;
                Viewer.showShadow = true;
                // ---- a picture of the view ----
                w.screenshot(test.shot1);
                break;
            }
            case 17: {
                const i = TestTools.inspect(test.shot1);
                check("picture of the view saved", TestTools.exists(test.shot1) && i.width > 200 && i.covered > 0.05, i);
                check("saved message", test.find(w.contentItem, "toast").visible && w.toastPath === test.shot1);
                Viewer.background = "transparent";
                w.screenshot(test.shot2);
                break;
            }
            case 18: {
                const i = TestTools.inspect(test.shot2);
                check("transparent background in the picture", i.transparent > 0.4, i);
                Viewer.background = "dark";
                Viewer.pane = "";
                // ---- OBJ with MTL and texture ----
                test.open("pyramid.obj");
                break;
            }
            case 19: {
                check("OBJ loaded", v.ready && Viewer.format === "Wavefront OBJ", [v.loader.status, v.errorString]);
                check("OBJ counts", Viewer.triangles === 6 && Viewer.meshes === 1 && Viewer.materials === 1 && Viewer.animations.length === 0,
                      [Viewer.vertices, Viewer.triangles, Viewer.meshes, Viewer.materials]);
                check("OBJ texture from the MTL", v.textureCount() > 0, v.textureCount());
                check("no animation bar without animations", !test.find(w.contentItem, "animationBar").visible && v.timelines.length === 0);
                check("pyramid 2 × 1.6 × 2", test.near(v.modelSize.x, 2) && test.near(v.modelSize.y, 1.6) && test.near(v.modelSize.z, 2), v.modelSize);
                test.shot("obj");
                test.open("tetra.stl");
                break;
            }
            case 20: {
                check("STL loaded", v.ready && Viewer.format === i18n("STL (binary)"), [v.loader.status, Viewer.format]);
                check("STL counts", Viewer.triangles === 4 && Viewer.meshes === 1, [Viewer.vertices, Viewer.triangles]);
                test.shot("stl");
                test.open("octa.ply");
                break;
            }
            case 21: {
                check("PLY loaded", v.ready && Viewer.format === i18n("PLY (text)"), [v.loader.status, Viewer.format]);
                check("PLY counts", Viewer.vertices === 6 && Viewer.triangles === 8, [Viewer.vertices, Viewer.triangles]);
                test.shot("ply");
                test.open("two parts.glb");
                Viewer.pane = "info";
                break;
            }
            case 22: {
                check("GLB loaded", v.ready && Viewer.format === i18n("glTF 2.0 (binary)"), [v.loader.status, Viewer.format]);
                check("GLB counts", Viewer.meshes === 2 && Viewer.materials === 2 && Viewer.vertices === 48 && Viewer.triangles === 24,
                      [Viewer.vertices, Viewer.triangles, Viewer.meshes, Viewer.materials]);
                check("info pane shows them", test.infoText("info-meshes") === "2" && test.infoText("info-materials") === "2"
                      && test.infoText("info-triangles") === "24" && test.infoText("info-name") === "two parts.glb",
                      [test.infoText("info-meshes"), test.infoText("info-triangles")]);
                check("bounding box in the info pane", test.infoText("info-bounds").indexOf("×") > 0, test.infoText("info-bounds"));
                test.shot("glb-info");
                test.open("broken.gltf");
                break;
            }
            case 23: {
                check("broken file: message", v.failed && test.find(w.contentItem, "loadError").visible, [v.loader.status, v.errorString]);
                test.shot("broken");
                check("a text file is refused", !Viewer.open("file://" + testModels + "/pyramid.mtl"));
                check("error message shown", w.toastType === "error" && w.toast !== "");
                check("drop: first model of several", Viewer.openFirst(["file://" + testModels + "/pyramid.png", "file://" + testModels + "/cube.gltf"])
                      && Viewer.fileName === "cube.gltf");
                break;
            }
            case 24: {
                check("thumbnail of a recent file", Viewer.recentFiles.some(r => r.name === "pyramid.obj" && r.thumbnail.toString() !== ""),
                      Viewer.recentFiles.map(r => r.name + ":" + r.thumbnail));
                // ---- back to the start page ----
                TestTools.key(w, Qt.Key_W, Qt.ControlModifier);
                break;
            }
            case 25: {
                check("Ctrl+W: start page with recent files", w.page === "start" && !test.find(w.contentItem, "emptyState").visible
                      && test.find(w.contentItem, "recent-0") !== null, w.page);
                check("newest first, without the broken file", Viewer.recentFiles[0].name === "cube.gltf" && Viewer.recentFiles.length === 5
                      && !Viewer.recentFiles.some(r => r.name === "broken.gltf"), Viewer.recentFiles.map(r => r.name));
                test.shot("start-recent");
                Viewer.removeRecent(Viewer.recentFiles.find(r => r.name === "tetra.stl").path);
                check("removed from the list", Viewer.recentFiles.length === 4 && !Viewer.recentFiles.some(r => r.name === "tetra.stl"),
                      Viewer.recentFiles.map(r => r.name));
                test.find(w.contentItem, "recent-1").clicked();
                break;
            }
            case 26: {
                check("a recent tile opens its model", w.page === "model" && Viewer.fileName === "two parts.glb", Viewer.fileName);
                // ---- settings ----
                TestTools.key(w, Qt.Key_Comma, Qt.ControlModifier);
                break;
            }
            case 27: {
                check("settings page", w.page === "settings" && w.pageItem && w.pageItem.visible);
                test.shot("settings");
                Viewer.ownTitleBar = true;
                break;
            }
            case 28: {
                check("own title bar", w.reframed === 1 && w.ownFrame && test.find(w.contentItem, "windowButtons").visible, [w.reframed, w.ownFrame]);
                test.shot("settings-own-titlebar");
                test.find(w.pageItem, "settingsBack").clicked();
                break;
            }
            case 29: {
                check("back to the model", w.page === "model" && v.ready);
                test.shot("own-titlebar");
                Viewer.ownTitleBar = false;
                break;
            }
            case 30: {
                check("system title bar again", w.reframed === 2 && !w.ownFrame && !test.find(w.contentItem, "windowButtons").visible);
                const cfg = TestTools.configFile("rebreeze-modelviewerrc");
                check("settings written", cfg.indexOf("Lighting=studio") >= 0 && cfg.indexOf("Background=dark") >= 0, cfg);
                // the list can be brought back (D-05)
                test.recentCount = Viewer.recentFiles.length;
                Viewer.clearRecent();
                check("clear: list empty, can be brought back", Viewer.recentFiles.length === 0 && Viewer.canRestoreRecent && test.recentCount > 0);
                Viewer.restoreRecent();
                check("restored", Viewer.recentFiles.length === test.recentCount && !Viewer.canRestoreRecent, [Viewer.recentFiles.length, test.recentCount]);
                break;
            }
            case 31: {
                // the file dialog for the picture does not block (D-03)
                w.screenshot("");
                break;
            }
            case 32: {
                check("save dialog answered without blocking", TestTools.answerFileDialog(test.shot3));
                break;
            }
            case 33: {
                check("picture saved from the dialog", w.toastPath !== "" && w.toastPath !== test.shot1 && w.toastPath !== test.shot2 && TestTools.exists(w.toastPath)
                      && TestTools.inspect(w.toastPath).width > 200, [w.toastPath, TestTools.exists(w.toastPath)]);
                Viewer.clearRecent();
                Viewer.close();
                check("cleared: empty start page again", Viewer.recentFiles.length === 0 && w.page === "start"
                      && test.find(w.contentItem, "emptyState").visible);
                check("the list can be brought back from the start page", test.find(w.contentItem, "restoreRecent").visible);
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
            }
        }
    }
}
