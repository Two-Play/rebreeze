/*
    The picture: fitted into the view, or zoomed (wheel, Ctrl +/-, a pinch,
    a double click between fitted and 100 %), dragged around while it is
    larger than the view, and turned in steps of 90°. Turning only changes
    how it is shown, never the file.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.ImageViewer
import ReBreeze.Ui

Item {
    id: view

    property url source
    // the size of the picture as stored, upright (Viewer.imageSize); the
    // picture itself is decoded smaller while it is shown fitted (B-03)
    property size imageSize: Qt.size(0, 0)
    property bool animated: false
    // 1 = one pixel of the picture on one pixel of the screen
    property real zoom: 1
    // the zoom follows the size of the view
    property bool fitted: true
    // 0, 90, 180, 270
    property int rotation: 0
    readonly property real minZoom: 0.02
    readonly property real maxZoom: 32
    readonly property bool turned: rotation % 180 !== 0
    // the size of the picture as stored, upright (camera orientation applied)
    readonly property real pictureWidth: imageSize.width > 0 ? imageSize.width : (picture.item ? picture.item.implicitWidth : 0)
    readonly property real pictureHeight: imageSize.height > 0 ? imageSize.height : (picture.item ? picture.item.implicitHeight : 0)
    // pixels the picture is decoded at as a longest edge until it is shown
    // larger than the screen: then (and from then on, for this picture) in full
    readonly property real decodeLimit: Math.ceil(Math.max(Screen.width, Screen.height) * Screen.devicePixelRatio)
    property bool fullResolution: false
    // (a fitted picture is never larger than the view, whatever the zoom says while a new one loads)
    readonly property bool needsFullResolution: !fitted && Math.max(pictureWidth, pictureHeight) * zoom * Screen.devicePixelRatio > decodeLimit * 1.001
    // what the decoder was asked for (0 × 0: the whole picture)
    readonly property size decodedSize: picture.item ? picture.item.sourceSize : Qt.size(0, 0)
    readonly property bool ready: picture.item !== null && picture.item.status === Image.Ready
    readonly property bool failed: picture.item !== null && picture.item.status === Image.Error
    readonly property real fitZoom: {
        const w = turned ? pictureHeight : pictureWidth, h = turned ? pictureWidth : pictureHeight;
        if (w <= 0 || h <= 0 || flick.width <= 0 || flick.height <= 0) return 1;
        const z = Math.min(flick.width / w, flick.height / h);
        return Viewer.enlargeSmall ? z : Math.min(1, z);
    }
    // the picture is larger than the view: it can be dragged
    readonly property bool pannable: flick.contentWidth > flick.width + 1 || flick.contentHeight > flick.height + 1
    readonly property alias flickable: flick
    // a single click on the picture (the window shows or hides its bars)
    signal tapped()
    signal contextMenu()
    signal swiped(int direction)

    onFitZoomChanged: if (fitted) zoom = fitZoom
    onSourceChanged: { fullResolution = false; reset(); }
    onNeedsFullResolutionChanged: if (needsFullResolution) fullResolution = true

    function reset() {
        rotation = 0;
        fit();
    }
    function fit() {
        fitted = true;
        zoom = fitZoom;
    }
    // zoom about a point of the view (the pointer), the centre by default
    function zoomTo(z, px, py) {
        z = Math.max(minZoom, Math.min(maxZoom, z));
        if (px === undefined) { px = flick.width / 2; py = flick.height / 2; }
        const relX = (flick.contentX + px - frame.x) / Math.max(1, frame.width);
        const relY = (flick.contentY + py - frame.y) / Math.max(1, frame.height);
        fitted = Math.abs(z - fitZoom) < 0.0001;
        zoom = z;
        flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, frame.x + relX * frame.width - px));
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, frame.y + relY * frame.height - py));
    }
    // the next step up or down: the usual zoom levels, and the fitted size
    // on the way
    readonly property var steps: [0.05, 0.1, 0.25, 0.33, 0.5, 0.67, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24, 32]
    function zoomIn(px, py) {
        const next = steps.concat([fitZoom]).filter(s => s > zoom * 1.001).sort((a, b) => a - b)[0];
        zoomTo(next === undefined ? maxZoom : next, px, py);
    }
    function zoomOut(px, py) {
        const prev = steps.concat([fitZoom]).filter(s => s < zoom * 0.999).sort((a, b) => b - a)[0];
        zoomTo(prev === undefined ? minZoom : prev, px, py);
    }
    function actualSize() { zoomTo(1); }
    function rotate(degrees) {
        rotation = (rotation + degrees + 360) % 360;
        if (fitted) zoom = fitZoom;
        else zoomTo(zoom);
    }

    Flickable {
        id: flick
        objectName: "flick"
        anchors.fill: parent
        clip: true
        contentWidth: Math.max(width, frame.width)
        contentHeight: Math.max(height, frame.height)
        boundsBehavior: Flickable.StopAtBounds
        interactive: view.pannable
        // a drag moves the picture, it does not fling it far
        flickDeceleration: 4000
        maximumFlickVelocity: 2500
        QQC2.ScrollBar.horizontal: QQC2.ScrollBar { policy: view.pannable ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff }
        QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: view.pannable ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff }

        // the turned picture's box
        Item {
            id: frame
            objectName: "frame"
            width: (view.turned ? view.pictureHeight : view.pictureWidth) * view.zoom
            height: (view.turned ? view.pictureWidth : view.pictureHeight) * view.zoom
            x: Math.max(0, (flick.width - width) / 2)
            y: Math.max(0, (flick.height - height) / 2)

            Loader {
                id: picture
                anchors.centerIn: parent
                width: view.pictureWidth * view.zoom
                height: view.pictureHeight * view.zoom
                rotation: view.rotation
                sourceComponent: view.animated ? animatedPicture : stillPicture
            }
        }
        Component {
            id: stillPicture
            Image {
                objectName: "picture"
                source: view.source
                autoTransform: true
                asynchronous: true
                cache: false
                // a square bound keeps the aspect ratio, turned or not; never enlarges
                sourceSize: view.fullResolution || view.imageSize.width <= 0 ? Qt.size(0, 0) : Qt.size(view.decodeLimit, view.decodeLimit)
                // sharp when enlarged a lot (the single pixels), smooth otherwise
                smooth: view.zoom < 3
                mipmap: view.zoom < 0.75
                fillMode: Image.Stretch
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Style.fast } }
            }
        }
        Component {
            id: animatedPicture
            AnimatedImage {
                objectName: "picture"
                source: view.source
                autoTransform: true
                cache: false
                smooth: view.zoom < 3
                fillMode: Image.Stretch
                playing: true
            }
        }

        // (the handlers sit on the content: their points are in its coordinates)
        WheelHandler {
            // the wheel zooms or goes on, Ctrl+wheel always zooms; a touchpad
            // scrolls a large picture
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const zoomIt = (event.modifiers & Qt.ControlModifier) || (Viewer.wheelZooms && !event.pixelDelta.y);
                if (zoomIt) {
                    const dy = event.angleDelta.y || event.pixelDelta.y * 8;
                    if (dy === 0) return;
                    view.zoomTo(view.zoom * Math.pow(1.0018, dy), event.x - flick.contentX, event.y - flick.contentY);
                } else if (!Viewer.wheelZooms && !event.pixelDelta.y) {
                    wheelTurn.add(event.angleDelta.y || event.angleDelta.x);
                } else if (view.pannable) {
                    flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, flick.contentX - event.pixelDelta.x));
                    flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY - event.pixelDelta.y));
                }
                event.accepted = true;
            }
        }
        PinchHandler {
            target: null
            property real startZoom: 1
            onActiveChanged: if (active) startZoom = view.zoom
            onActiveScaleChanged: view.zoomTo(startZoom * activeScale, centroid.position.x - flick.contentX, centroid.position.y - flick.contentY)
        }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: view.tapped()
            onDoubleTapped: (point) => {
                if (view.fitted && Math.abs(view.fitZoom - 1) > 0.01) view.zoomTo(1, point.position.x - flick.contentX, point.position.y - flick.contentY);
                else view.fit();
            }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: view.contextMenu()
        }
        // a swipe on a fitted picture goes on, like on a phone
        DragHandler {
            target: null
            enabled: !view.pannable
            acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse
            xAxis.enabled: true
            yAxis.enabled: false
            onActiveChanged: {
                if (!active && Math.abs(activeTranslation.x) > Kirigami.Units.gridUnit * 4)
                    view.swiped(activeTranslation.x < 0 ? 1 : -1);
            }
        }
    }

    // one picture per notch of the wheel
    QtObject {
        id: wheelTurn
        property int sum: 0
        function add(d) {
            sum += d;
            while (sum >= 120) { sum -= 120; view.swiped(-1); }
            while (sum <= -120) { sum += 120; view.swiped(1); }
        }
    }

    QQC2.BusyIndicator {
        anchors.centerIn: parent
        running: picture.item !== null && picture.item.status === Image.Loading
        visible: running
    }
}
