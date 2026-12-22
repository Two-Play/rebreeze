/*
    A 3D model (glTF, OBJ, STL, PLY, FBX, …), read the same way as by the
    3D viewer (Qt Quick 3D's RuntimeLoader), centred and lit, turning
    slowly until it is dragged: drag to turn it, the wheel to come closer.

    Qt Quick 3D is only needed when this is shown; without it, or when
    the model cannot be read, the window shows the facts and KIO's
    thumbnail instead.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick3D
import QtQuick3D.AssetUtils
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property bool ready: loader.status === RuntimeLoader.Success
    readonly property bool failed: loader.status === RuntimeLoader.Error
    readonly property size preferred: Qt.size(Kirigami.Units.gridUnit * 36, Kirigami.Units.gridUnit * 28)
    readonly property string detail: ""
    // the model's middle and size, once loaded (the bounds come with the
    // model, read them once it is there)
    property vector3d centre: Qt.vector3d(0, 0, 0)
    property real radius: 1
    // framed: shown only then, never in the first frame's guess
    property bool measured: false
    property real yaw: 30
    property real pitch: 20
    // the camera's distance, in model radii (the wheel changes it)
    property real distance: 3.4
    property bool turning: !testMode

    function measure() {
        const b = loader.bounds;
        centre = b.minimum.plus(b.maximum).times(0.5);
        radius = Math.max(0.001, b.maximum.minus(b.minimum).length() / 2);
        measured = true;
    }

    // the view keeps showing the frame from before the model was framed
    // until the camera moves: a nudge too small to see draws it again
    Timer {
        id: redraw
        interval: 50
        onTriggered: root.yaw += 0.001
    }
    onMeasuredChanged: if (measured) redraw.start()

    NumberAnimation on yaw {
        running: root.turning && root.ready
        from: root.yaw
        to: root.yaw + 360
        duration: 24000
        loops: Animation.Infinite
    }

    View3D {
        id: view
        anchors.fill: parent
        camera: camera
        opacity: root.measured ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.fast } }
        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.High
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-35, -30, 0)
            brightness: 1.1
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-10, 150, 0)
            brightness: 0.45
        }
        // the model made one unit large around the middle: the camera
        // stays where it is (3.4 radii: the whole model in a 40° view)
        Node {
            scale: Qt.vector3d(1 / root.radius, 1 / root.radius, 1 / root.radius)
            Node {
            position: root.centre.times(-1)
            RuntimeLoader {
                id: loader
                objectName: "runtimeLoader"
                source: root.info.url
                onStatusChanged: if (status === RuntimeLoader.Success) Qt.callLater(root.measure)
            }
            }
        }
        Node {
            eulerRotation.y: root.yaw
            Node {
                eulerRotation.x: -root.pitch
                PerspectiveCamera {
                    id: camera
                    z: root.distance
                    fieldOfView: 40
                    clipNear: 0.01
                    clipFar: root.distance + 20
                }
            }
        }
    }
    DragHandler {
        target: null
        property point last
        onActiveChanged: {
            root.turning = false;
            last = centroid.position;
        }
        onCentroidChanged: {
            if (!active) return;
            root.yaw -= (centroid.position.x - last.x) * 0.4;
            root.pitch = Math.max(-89, Math.min(89, root.pitch + (centroid.position.y - last.y) * 0.4));
            last = centroid.position;
        }
    }
    WheelHandler {
        onWheel: e => root.distance = Math.max(1.05, Math.min(20, root.distance * (e.angleDelta.y > 0 ? 0.9 : 1.1)))
    }
}
