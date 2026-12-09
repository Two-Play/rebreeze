/*
    The 3D view: the model (Qt Quick 3D's RuntimeLoader), the camera that
    circles it, the light, the background, the grid and the soft shadow
    under the model, the ways to show it (shaded, wireframe, normals, UV
    check, without textures) and its animations.

    The model is moved so that it stands on the floor (y = 0) in the
    middle; the camera looks at a point (target) from a distance, turned
    by yaw (around the up axis) and pitch (up and down).

      left button     turn around the model
      right, middle   move the view
      wheel, pinch    nearer and further
      double click    frame the model again

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects
import QtQuick3D
import QtQuick3D.AssetUtils
import QtQuick3D.Helpers
import ReBreeze.ModelViewer
import ReBreeze.Ui

Item {
    id: root

    property url source
    // "studio", "outdoor", "neutral"
    property string lighting: "studio"
    // "dark", "light", "gradient", "transparent"
    property string background: "dark"
    property bool showGrid: true
    property bool showShadow: true
    // "shaded", "wireframe", "shadedWireframe", "normals", "uv"
    property string displayMode: "shaded"
    property bool textures: true

    // ---- state of the model ----
    readonly property bool loading: source.toString() !== "" && loader.status === RuntimeLoader.Empty
    readonly property bool ready: loader.status === RuntimeLoader.Success && source.toString() !== ""
    readonly property bool failed: loader.status === RuntimeLoader.Error && source.toString() !== ""
    readonly property string errorString: loader.errorString
    // size of the model's bounding box (model units)
    property vector3d modelSize: Qt.vector3d(0, 0, 0)
    readonly property real radius: Math.max(0.0001, modelSize.length() / 2)

    // ---- camera ----
    property real yaw: defaultYaw
    property real pitch: defaultPitch
    property real distance: 5
    property vector3d target: Qt.vector3d(0, 0, 0)
    readonly property real defaultYaw: 30
    readonly property real defaultPitch: 20
    // a turn by hand: no smooth movement
    property bool dragging: false
    readonly property alias camera: camera
    readonly property alias view: view
    readonly property alias overlay: wireView
    readonly property alias loader: loader
    readonly property alias floorShadow: shadow
    readonly property alias grid: grid

    // ---- animations ----
    // Timeline objects the loader made, one per animation of the file
    property var timelines: []
    readonly property int animationCount: timelines.length
    property int animationIndex: 0
    property bool playing: false
    property real speed: 1
    // seconds into the current animation
    property real time: 0
    readonly property real duration: {
        if (animationIndex < 0 || animationIndex >= timelines.length) return 0;
        const a = Viewer.animations[animationIndex];
        if (a && a.seconds > 0) return a.seconds;
        const t = timelines[animationIndex];
        return Math.max(0.001, (t.endFrame - t.startFrame) / 1000);
    }
    function animationName(i) {
        const a = Viewer.animations[i];
        return a ? a.name : i18n("Animation %1", i + 1);
    }

    signal contextMenu(point at)
    signal loaded()

    // ---- what the view can do -----------------------------------------------
    // the camera turns to look at the model from this side
    function setView(newYaw, newPitch) {
        // the short way round
        const from = ((yaw % 360) + 540) % 360 - 180;
        let to = ((newYaw % 360) + 540) % 360 - 180;
        if (to - from > 180) to -= 360;
        if (from - to > 180) to += 360;
        yaw = from;
        moveTo(to, newPitch, distance, target);
    }
    function showSide(side) {
        switch (side) {
        case "front": return setView(0, 0);
        case "back": return setView(180, 0);
        case "left": return setView(-90, 0);
        case "right": return setView(90, 0);
        case "top": return setView(0, 90);
        case "bottom": return setView(0, -90);
        }
    }
    // the whole model in view, from the usual side
    function resetView() {
        const from = ((yaw % 360) + 540) % 360 - 180;
        yaw = from;
        moveTo(defaultYaw, defaultPitch, frameDistance(), Qt.vector3d(0, modelSize.y / 2, 0));
        framed = true;
    }
    // far enough for the whole model (its bounding sphere) in the view
    function frameDistance() {
        const halfFov = Math.min(camera.fieldOfView / 2,
                                 Math.atan(Math.tan(camera.fieldOfView / 2 * Math.PI / 180) * Math.max(0.2, width / Math.max(1, height))) * 180 / Math.PI);
        return radius / Math.sin(halfFov * Math.PI / 180) * 1.25;
    }
    // the camera still frames the whole model (nobody zoomed or moved the
    // view): it does so again when the view changes its size
    property bool framed: true
    onWidthChanged: refitTimer.restart()
    onHeightChanged: refitTimer.restart()
    Timer {
        id: refitTimer
        interval: 0
        onTriggered: if (root.framed && root.ready && !cameraMove.running) root.distance = root.frameDistance()
    }
    function moveTo(y, p, d, t) {
        cameraMove.stop();
        yawAnim.to = y;
        pitchAnim.to = Math.max(-90, Math.min(90, p));
        distanceAnim.to = d;
        targetAnim.to = t;
        cameraMove.start();
    }
    function zoomBy(factor) {
        cameraMove.stop();
        framed = false;
        distance = Math.max(radius * 0.05, Math.min(radius * 60, distance * factor));
    }
    // moves the view by a number of pixels (as if the model was dragged)
    function pan(dx, dy) {
        cameraMove.stop();
        const k = 2 * distance * Math.tan(camera.fieldOfView / 2 * Math.PI / 180) / Math.max(1, height);
        framed = false;
        target = target.minus(camera.right.times(dx * k)).plus(camera.up.times(dy * k));
    }
    // a picture of the view (background, model, shadow, grid) as PNG
    function screenshot(path, done) {
        return shotArea.grabToImage(result => {
            const ok = Viewer.saveImage(result.image, path);
            if (done) done(ok);
        });
    }
    function thumbnail() {
        shotArea.grabToImage(result => Viewer.saveThumbnail(result.image));
    }

    ParallelAnimation {
        id: cameraMove
        NumberAnimation { id: yawAnim; target: root; property: "yaw"; duration: Style.animDuration * 1.6; easing.type: Easing.OutCubic }
        NumberAnimation { id: pitchAnim; target: root; property: "pitch"; duration: Style.animDuration * 1.6; easing.type: Easing.OutCubic }
        NumberAnimation { id: distanceAnim; target: root; property: "distance"; duration: Style.animDuration * 1.6; easing.type: Easing.OutCubic }
        Vector3dAnimation { id: targetAnim; target: root; property: "target"; duration: Style.animDuration * 1.6; easing.type: Easing.OutCubic }
    }

    // ---- loading ------------------------------------------------------------
    onSourceChanged: {
        playing = false;
        time = 0;
        timelines = [];
        animationIndex = 0;
        restoreMaterials();
    }
    function afterLoad() {
        const b = loader.bounds;
        const min = b.minimum, max = b.maximum;
        modelSize = max.minus(min);
        // standing on the floor in the middle
        holder.position = Qt.vector3d(-(min.x + max.x) / 2, -min.y, -(min.z + max.z) / 2);
        cameraMove.stop();
        yaw = defaultYaw;
        pitch = defaultPitch;
        target = Qt.vector3d(0, modelSize.y / 2, 0);
        distance = radius * 3;
        resetView();
        cameraMove.complete();
        originals = [];
        strippedMaps = [];
        applyMaterials();
        timelines = Viewer.timelines(loader);
        animationIndex = 0;
        time = 0;
        applyFrame();
        playing = timelines.length > 0 && Viewer.autoPlay;
        loaded();
    }
    Connections {
        target: loader
        function onStatusChanged() {
            if (loader.status === RuntimeLoader.Success && root.source.toString() !== "") Qt.callLater(root.afterLoad);
        }
    }
    // the counts arrive later than the model: the names and lengths of the
    // animations with them
    Connections {
        target: Viewer
        function onStatsChanged() { root.applyFrame(); }
    }

    // ---- display modes that change materials ---------------------------------
    // [{ model, materials }]: what the models had before the UV check
    property var originals: []
    // [{ material, name, map }]: textures taken away
    property var strippedMaps: []
    readonly property var mapNames: ["baseColorMap", "diffuseMap", "metalnessMap", "roughnessMap", "normalMap", "occlusionMap",
                                     "emissiveMap", "specularMap", "specularReflectionMap", "opacityMap", "bumpMap", "heightMap",
                                     "clearcoatMap", "clearcoatRoughnessMap", "clearcoatNormalMap", "transmissionMap",
                                     "thicknessMap", "glossinessMap", "translucencyMap"]
    onDisplayModeChanged: applyMaterials()
    onTexturesChanged: applyMaterials()

    function models(node, out) {
        if (!node) return out;
        const kids = node.children;
        for (let i = 0; i < kids.length; ++i) {
            const k = kids[i];
            if (k.materials !== undefined && k.geometry !== undefined) out.push(k);
            models(k, out);
        }
        return out;
    }
    function restoreMaterials() {
        for (const o of originals) o.model.materials = o.materials;
        originals = [];
        for (const s of strippedMaps) s.material[s.name] = s.map;
        strippedMaps = [];
    }
    function applyMaterials() {
        restoreMaterials();
        if (!ready) return;
        const all = models(loader, []);
        if (displayMode === "uv") {
            const saved = [];
            for (const m of all) {
                const list = [];
                for (let i = 0; i < m.materials.length; ++i) list.push(m.materials[i]);
                saved.push({ model: m, materials: list });
                m.materials = [checkerMaterial];
            }
            originals = saved;
        } else if (!textures) {
            const taken = [];
            for (const m of all) {
                for (let i = 0; i < m.materials.length; ++i) {
                    const mat = m.materials[i];
                    for (const name of mapNames) {
                        if (mat[name] !== undefined && mat[name] !== null) {
                            taken.push({ material: mat, name: name, map: mat[name] });
                            mat[name] = null;
                        }
                    }
                }
            }
            strippedMaps = taken;
        }
    }
    // how many models use the checker (tests)
    function checkerCount() {
        return models(loader, []).filter(m => m.materials.length === 1 && m.materials[0] === checkerMaterial).length;
    }
    function textureCount() {
        let n = 0;
        for (const m of models(loader, []))
            for (let i = 0; i < m.materials.length; ++i)
                for (const name of mapNames)
                    if (m.materials[i][name]) ++n;
        return n;
    }

    // ---- animations -----------------------------------------------------------
    onAnimationIndexChanged: { time = 0; applyFrame(); }
    onTimeChanged: applyFrame()
    function applyFrame() {
        for (let i = 0; i < timelines.length; ++i) {
            const t = timelines[i];
            const on = i === animationIndex;
            if (t.enabled !== on) t.enabled = on;
            if (on && duration > 0)
                t.currentFrame = t.startFrame + Math.min(1, time / duration) * (t.endFrame - t.startFrame);
        }
    }
    function seek(seconds) { time = Math.max(0, Math.min(duration, seconds)); }
    FrameAnimation {
        running: root.playing && root.timelines.length > 0 && root.visible
        onTriggered: {
            if (root.duration <= 0) return;
            let t = root.time + frameTime * root.speed;
            if (t > root.duration) t = t % root.duration;
            root.time = t;
        }
    }

    // ---- what is drawn -----------------------------------------------------------
    // the scene both views show (the wireframe overlay draws it again)
    Node {
        id: scene

        // ---- lights of the preset ----
        DirectionalLight {
            // the key light from the upper left, in front
            visible: root.lighting !== "neutral"
            eulerRotation: root.lighting === "outdoor" ? Qt.vector3d(-55, -20, 0) : Qt.vector3d(-40, -35, 0)
            color: root.lighting === "outdoor" ? "#fff1d8" : "#ffffff"
            brightness: root.lighting === "outdoor" ? 1.3 : 0.9
        }
        DirectionalLight {
            // a soft light from behind on the other side
            visible: root.lighting === "studio"
            eulerRotation: Qt.vector3d(-20, 140, 0)
            color: "#dfe9ff"
            brightness: 0.35
        }

        Node {
            id: holder
            RuntimeLoader {
                id: loader
                objectName: "runtimeLoader"
                source: root.source
            }
        }

        // ---- the camera ----
        Node {
            position: root.target
            eulerRotation.y: root.yaw
            Node {
                eulerRotation.x: -root.pitch
                PerspectiveCamera {
                    id: camera
                    objectName: "camera"
                    z: root.distance
                    fieldOfView: 40
                    clipNear: Math.max(root.radius * 0.002, root.distance * 0.01)
                    clipFar: root.distance + root.radius * 40
                }
            }
        }
    }
    // the light around the model (image based) of the three presets
    Texture {
        id: studioProbe
        textureData: ProceduralSkyTextureData {
            skyTopColor: "#d9dde3"; skyHorizonColor: "#ffffff"; skyEnergy: 1.4; skyCurve: 0.5
            groundBottomColor: "#30333a"; groundHorizonColor: "#8a8f99"; groundEnergy: 0.8; groundCurve: 0.3
            sunColor: "#ffffff"; sunLatitude: 50; sunLongitude: 140; sunEnergy: 1.2; sunAngleMax: 40; sunCurve: 0.3
        }
    }
    Texture {
        id: outdoorProbe
        textureData: ProceduralSkyTextureData {
            skyTopColor: "#3f7fd8"; skyHorizonColor: "#c6dcf0"; skyEnergy: 1.2; skyCurve: 0.12
            groundBottomColor: "#3b3326"; groundHorizonColor: "#8f8a70"; groundEnergy: 0.9
            sunColor: "#fff2d6"; sunLatitude: 40; sunLongitude: 200; sunEnergy: 6; sunAngleMax: 30
        }
    }
    Texture {
        id: neutralProbe
        textureData: ProceduralSkyTextureData {
            skyTopColor: "#b8b8b8"; skyHorizonColor: "#b8b8b8"; skyEnergy: 1.0
            groundBottomColor: "#a0a0a0"; groundHorizonColor: "#b0b0b0"; groundEnergy: 1.0
            sunEnergy: 0
        }
    }
    // the UV check: every model gets this material
    PrincipledMaterial {
        id: checkerMaterial
        baseColorMap: Texture { source: Viewer.checkerTexture; generateMipmaps: true; mipFilter: Texture.Linear }
        roughness: 0.8
        metalness: 0
        cullMode: Material.NoCulling
    }

    // everything a screenshot shows
    Item {
        id: shotArea
        anchors.fill: parent

        Rectangle {
            id: backdrop
            anchors.fill: parent
            visible: root.background !== "transparent"
            readonly property bool darkGradient: Style.dark
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: root.background === "dark" ? "#262626" : root.background === "light" ? "#f3f3f3"
                         : backdrop.darkGradient ? "#3c434d" : "#f6f8fa"
                }
                GradientStop {
                    position: 1
                    color: root.background === "dark" ? "#1b1b1b" : root.background === "light" ? "#e4e4e4"
                         : backdrop.darkGradient ? "#121417" : "#bcc5cf"
                }
            }
        }

        View3D {
            id: view
            objectName: "view3d"
            anchors.fill: parent
            importScene: scene
            camera: camera
            environment: SceneEnvironment {
                id: env
                backgroundMode: SceneEnvironment.Transparent
                antialiasingMode: SceneEnvironment.MSAA
                antialiasingQuality: SceneEnvironment.High
                lightProbe: root.lighting === "outdoor" ? outdoorProbe : root.lighting === "neutral" ? neutralProbe : studioProbe
                probeExposure: root.lighting === "neutral" ? 0.9 : 1.0
                tonemapMode: SceneEnvironment.TonemapModeFilmic
                debugSettings: DebugSettings {
                    wireframeEnabled: root.displayMode === "wireframe"
                    materialOverride: root.displayMode === "normals" ? DebugSettings.Normals : DebugSettings.None
                }
            }

            // ---- the floor: a grid around the model and a soft shadow
            // (only in this view, not in the wireframe overlay) ----
            Model {
                id: grid
                objectName: "floorGrid"
                visible: root.showGrid && root.ready && root.displayMode !== "normals"
                // a round step (1, 2 or 5 × a power of ten), about a sixth of the model
                readonly property real step: {
                    const x = Math.max(1e-6, root.radius / 3);
                    const p = Math.pow(10, Math.floor(Math.log(x) / Math.LN10));
                    const m = x / p;
                    return (m < 1.5 ? 1 : m < 3.5 ? 2 : m < 7.5 ? 5 : 10) * p;
                }
                // lines out to about three times the model's size
                readonly property int half: Math.max(2, Math.ceil(root.radius * 3 / step))
                geometry: GridGeometry {
                    horizontalLines: grid.half * 2 + 1
                    verticalLines: grid.half * 2 + 1
                    horizontalStep: grid.step
                    verticalStep: grid.step
                }
                eulerRotation.x: -90
                castsShadows: false
                receivesShadows: false
                pickable: false
                materials: PrincipledMaterial {
                    readonly property bool lightGround: root.background === "light" || (root.background === "gradient" && !Style.dark)
                                                        || (root.background === "transparent" && !Style.dark)
                    lighting: PrincipledMaterial.NoLighting
                    baseColor: lightGround ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(1, 1, 1, 0.12)
                    alphaMode: PrincipledMaterial.Blend
                    depthDrawMode: Material.NeverDepthDraw
                }
            }
            // ---- the floor: a soft shadow (only in this view) ----
            Model {
                id: shadow
                objectName: "floorShadow"
                visible: root.showShadow && root.ready && root.displayMode !== "normals" && root.displayMode !== "wireframe"
                source: "#Rectangle"
                // footprint of the model, a bit larger (the rectangle is 100 units)
                readonly property real side: Math.max(root.modelSize.x, root.modelSize.z, root.radius * 0.6) * 2.2 / 100
                scale: Qt.vector3d(side, side, 1)
                y: root.radius * 0.002
                eulerRotation.x: -90
                castsShadows: false
                receivesShadows: false
                pickable: false
                materials: PrincipledMaterial {
                    lighting: PrincipledMaterial.NoLighting
                    baseColorMap: Texture { source: Viewer.shadowTexture }
                    alphaMode: PrincipledMaterial.Blend
                    depthDrawMode: Material.NeverDepthDraw
                }
            }
        }

        // the wireframe over the shaded model: the same scene again, only
        // its lines, in one colour
        View3D {
            id: wireView
            objectName: "wireView"
            anchors.fill: parent
            visible: root.displayMode === "shadedWireframe" && root.ready
            importScene: scene
            camera: camera
            environment: SceneEnvironment {
                backgroundMode: SceneEnvironment.Transparent
                antialiasingMode: SceneEnvironment.MSAA
                antialiasingQuality: SceneEnvironment.High
                debugSettings: DebugSettings {
                    wireframeEnabled: true
                    materialOverride: DebugSettings.BaseColor
                }
            }
            layer.enabled: visible
            layer.effect: MultiEffect {
                readonly property bool lightGround: root.background === "light" || (root.background === "gradient" && !Style.dark)
                colorization: 1
                colorizationColor: lightGround ? "#1a1a1a" : "#ffffff"
                brightness: lightGround ? -1 : 1
                opacity: 0.55
            }
        }
    }

    // ---- moving the camera ----------------------------------------------------------
    DragHandler {
        id: orbit
        objectName: "orbitHandler"
        target: null
        acceptedButtons: Qt.LeftButton
        dragThreshold: 2
        property real startYaw
        property real startPitch
        onActiveChanged: {
            root.dragging = active;
            if (active) {
                cameraMove.stop();
                startYaw = root.yaw;
                startPitch = root.pitch;
            }
        }
        onTranslationChanged: if (active) {
            root.yaw = startYaw - translation.x * 0.4;
            root.pitch = Math.max(-90, Math.min(90, startPitch + translation.y * 0.4));
        }
    }
    DragHandler {
        id: panner
        objectName: "panHandler"
        target: null
        acceptedButtons: Qt.RightButton | Qt.MiddleButton
        dragThreshold: 2
        property point last
        onActiveChanged: {
            root.dragging = active;
            if (active) last = Qt.point(0, 0);
        }
        onTranslationChanged: if (active) {
            root.pan(translation.x - last.x, translation.y - last.y);
            last = Qt.point(translation.x, translation.y);
        }
    }
    WheelHandler {
        objectName: "wheelHandler"
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.zoomBy(Math.pow(0.88, event.angleDelta.y / 120))
    }
    PinchHandler {
        id: pinch
        target: null
        property real startDistance
        onActiveChanged: if (active) startDistance = root.distance
        onActiveScaleChanged: if (active) {
            cameraMove.stop();
            root.framed = false;
            root.distance = Math.max(root.radius * 0.05, Math.min(root.radius * 60, startDistance / activeScale));
        }
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: root.resetView()
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point, button) => root.contextMenu(point.position)
    }
}
