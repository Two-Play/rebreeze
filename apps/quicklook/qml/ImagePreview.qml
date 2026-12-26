/*
    A picture: still, animated (GIF, WebP, …) or drawn (SVG), fitted into
    the window. Zoom with Ctrl and the wheel, by pinching, with + − 0 or
    the buttons that show on hover; a double click switches between
    fitted and its real size. Zoomed in, it can be dragged around.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property bool animated: info.animated === true
    readonly property bool vector: info.mime === "image/svg+xml" || info.mime === "image/svg+xml-compressed"
    readonly property var picture: pictureLoader.item
    readonly property bool ready: picture !== null && picture.status === Image.Ready
    readonly property bool failed: picture !== null && picture.status === Image.Error
    // the picture's own size (an SVG: as it is drawn at 100 %)
    readonly property size natural: vector ? Qt.size(probe.implicitWidth, probe.implicitHeight)
                                           : ready ? Qt.size(picture.implicitWidth, picture.implicitHeight) : Qt.size(0, 0)
    readonly property size preferred: natural.width > 0 ? natural : Qt.size(Kirigami.Units.gridUnit * 30, Kirigami.Units.gridUnit * 22)
    readonly property string detail: natural.width > 0 ? i18nc("picture size", "%1 × %2", String(Math.round(natural.width)), String(Math.round(natural.height))) : ""

    // fitted (never larger than its real size), or a chosen zoom
    readonly property real fitScale: natural.width > 0 ? Math.min(1, flick.width / natural.width, flick.height / natural.height) : 1
    property bool fitted: true
    property real chosenScale: 1
    readonly property real zoom: fitted ? fitScale : chosenScale
    readonly property int percent: Math.round(zoom * 100)

    function zoomBy(factor) {
        chosenScale = Math.max(0.05, Math.min(16, zoom * factor));
        fitted = false;
    }
    function zoomFit() { fitted = true }
    function zoomReal() {
        chosenScale = 1;
        fitted = false;
    }

    // only to learn an SVG's own size
    Image {
        id: probe
        visible: false
        source: root.vector ? root.info.url : ""
        asynchronous: true
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: Math.max(width, area.width)
        contentHeight: Math.max(height, area.height)
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width || contentHeight > height
        clip: true
        QQC2.ScrollBar.horizontal: QQC2.ScrollBar { policy: flick.contentWidth > flick.width ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff }
        QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: flick.contentHeight > flick.height ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff }

        Item {
            id: area
            width: Math.round(root.natural.width * root.zoom)
            height: Math.round(root.natural.height * root.zoom)
            x: Math.max(0, (flick.width - width) / 2)
            y: Math.max(0, (flick.height - height) / 2)

            Loader {
                id: pictureLoader
                anchors.fill: parent
                sourceComponent: root.animated ? animatedPicture : stillPicture
            }
        }
        TapHandler {
            onDoubleTapped: root.fitted && root.fitScale < 1 ? root.zoomReal() : root.zoomFit()
        }
        WheelHandler {
            acceptedModifiers: Qt.ControlModifier
            onWheel: e => root.zoomBy(e.angleDelta.y > 0 ? 1.15 : 1 / 1.15)
        }
        PinchHandler {
            target: null
            property real start: 1
            onActiveChanged: if (active) start = root.zoom
            onActiveScaleChanged: {
                root.chosenScale = Math.max(0.05, Math.min(16, start * activeScale));
                root.fitted = false;
            }
        }
    }

    Component {
        id: stillPicture
        Image {
            source: root.info.url
            asynchronous: true
            autoTransform: true
            cache: false
            smooth: true
            mipmap: true
            fillMode: Image.PreserveAspectFit
            // drawn sharp at every zoom
            sourceSize: root.vector ? Qt.size(Math.max(1, width * Screen.devicePixelRatio), Math.max(1, height * Screen.devicePixelRatio)) : undefined
        }
    }
    Component {
        id: animatedPicture
        AnimatedImage {
            source: root.info.url
            asynchronous: true
            cache: false
            smooth: true
            fillMode: Image.PreserveAspectFit
            playing: true
        }
    }

    QQC2.BusyIndicator {
        anchors.centerIn: parent
        running: root.picture && root.picture.status === Image.Loading
        visible: running
    }

    // zoom, shown while the mouse is over the picture
    HoverHandler { id: hover }
    Rectangle {
        objectName: "zoomBar"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.largeSpacing
        width: zoomRow.implicitWidth + Kirigami.Units.smallSpacing * 2
        height: zoomRow.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: height / 2
        color: Style.raised
        border.color: Style.cardBorder
        opacity: hover.hovered && root.ready ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.fast } }
        RowLayout {
            id: zoomRow
            anchors.centerIn: parent
            spacing: 0
            HeaderButton { icon.name: "zoom-out"; text: i18n("Zoom out"); shortcut: "−"; onClicked: root.zoomBy(0.8) }
            QQC2.Label {
                objectName: "zoomLevel"
                text: i18nc("zoom", "%1 %", root.percent)
                horizontalAlignment: Text.AlignHCenter
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
            }
            HeaderButton { icon.name: "zoom-in"; text: i18n("Zoom in"); shortcut: "+"; onClicked: root.zoomBy(1.25) }
            HeaderButton {
                icon.name: root.fitted ? "zoom-original" : "zoom-fit-best"
                text: root.fitted ? i18n("Real size") : i18n("Fit to window")
                shortcut: root.fitted ? "" : "0"
                onClicked: root.fitted ? root.zoomReal() : root.zoomFit()
            }
        }
    }
}
