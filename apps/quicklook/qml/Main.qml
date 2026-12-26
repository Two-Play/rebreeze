/*
    The preview window: a header with the file's name and what can be
    done with it (open it in its app, copy it, show it in its folder, full
    screen, close), below it the previewer for the kind of file. Its size
    follows what it shows, KWin keeps it in the middle (Placement), and it
    opens with a short zoom.

    Keys: Space or Esc close it, the arrow keys go to the next or previous
    file, Return opens it in its app, F full screen, Ctrl+C copies the
    file; + − 0 zoom pictures, Page Up/Down turn PDF pages.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.QuickLook
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    readonly property var info: Preview.current
    readonly property string kind: info.kind || "other"
    readonly property bool fullScreen: visibility === Window.FullScreen
    readonly property int corners: fullScreen ? 0 : Style.windowRadius
    readonly property alias viewer: viewer
    readonly property alias titleBar: header
    readonly property alias keys: keys
    readonly property alias windowGlass: glass
    // the previewer that shows the file; one that cannot (a module is
    // missing, the file is broken) gives way to the facts and a thumbnail
    property bool fellBack: false
    readonly property string previewer: fellBack ? "InfoPreview" : sourceFor(kind)

    flags: Qt.Window | Qt.FramelessWindowHint
    color: corners > 0 ? "transparent" : Style.windowBackground
    title: info.name ? i18nc("@title:window file name", "%1 – Preview", info.name) : i18n("Quick Preview")
    visible: Preview.shown
    minimumWidth: Kirigami.Units.gridUnit * 32
    minimumHeight: Kirigami.Units.gridUnit * 16
    width: Kirigami.Units.gridUnit * 36
    height: Kirigami.Units.gridUnit * 26

    WindowGlass { id: glass; window: win; radius: win.corners }

    function sourceFor(kind) {
        switch (kind) {
        case "image": return "ImagePreview";
        case "video":
        case "audio": return "MediaPreview";
        case "pdf": return "PdfPreview";
        case "text": return "TextPreview";
        case "markdown": return "MarkdownPreview";
        case "archive": return "ArchivePreview";
        case "font": return "FontPreview";
        case "model": return "ModelPreview";
        default: return "InfoPreview";
        }
    }

    // ---- size and place ------------------------------------------------------------------
    // what the previewer would like, at most most of the screen
    property size wanted: Qt.size(0, 0)
    function fitToContent() {
        if (!viewer.item) return;
        const p = viewer.item.preferred;
        if (!p || p.width <= 0) return;
        wanted = Placement.fit(win, Math.max(minimumWidth, Math.round(p.width)), Math.max(minimumHeight, Math.round(p.height + header.height)), 0.85);
        applySize();
    }
    // also when KWin answers with an older size (its script centres the
    // window while it grows): the window has no edges to resize it by hand
    function applySize() {
        if (fullScreen || wanted.width <= 0) return;
        if (width !== wanted.width) width = wanted.width;
        if (height !== wanted.height) height = wanted.height;
    }
    onWidthChanged: Qt.callLater(applySize)
    onHeightChanged: Qt.callLater(applySize)
    Connections {
        target: viewer.item
        ignoreUnknownSignals: true
        function onPreferredChanged() { Qt.callLater(win.fitToContent) }
    }

    Connections {
        target: Preview
        function onActivateRequested() {
            Qt.callLater(() => {
                win.fitToContent();
                win.show();
                Placement.centre(win);
                Preview.activate(win);
                keys.forceActiveFocus();
            });
        }
        function onShownChanged(shown) {
            if (shown) {
                opening.restart();
            } else if (win.fullScreen) {
                win.showNormal();
            }
        }
        function onOpened() { Preview.hide() }
    }
    onClosing: close => {
        close.accepted = false;
        Preview.hide();
    }
    function toggleFullScreen() {
        if (fullScreen) showNormal();
        else showFullScreen();
    }

    // ---- keys ----------------------------------------------------------------------------
    FocusScope {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            const item = viewer.item;
            switch (e.key) {
            case Qt.Key_Space:
            case Qt.Key_Escape:
                Preview.hide();
                break;
            case Qt.Key_Left:
            case Qt.Key_Up:
                Preview.previous();
                break;
            case Qt.Key_Right:
            case Qt.Key_Down:
                Preview.next();
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                Preview.openDefault();
                break;
            case Qt.Key_F:
            case Qt.Key_F11:
                win.toggleFullScreen();
                break;
            case Qt.Key_C:
                if (!ctrl) return;
                Preview.copy();
                header.flashCopied();
                break;
            case Qt.Key_Plus:
            case Qt.Key_Equal:
                if (!item || !item.zoomBy) return;
                item.zoomBy(1.25);
                break;
            case Qt.Key_Minus:
                if (!item || !item.zoomBy) return;
                item.zoomBy(0.8);
                break;
            case Qt.Key_0:
                if (!item || !item.zoomFit) return;
                item.zoomFit();
                break;
            case Qt.Key_PageUp:
            case Qt.Key_PageDown:
                if (!item || !item.page) return;
                item.page(e.key === Qt.Key_PageDown ? 1 : -1);
                break;
            default:
                return;
            }
            e.accepted = true;
        }

        // ---- the frame, zoomed in when it opens -----------------------------------------
        Item {
            id: frame
            anchors.fill: parent
            transformOrigin: Item.Center

            ParallelAnimation {
                id: opening
                NumberAnimation { target: frame; property: "scale"; from: 0.94; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                NumberAnimation { target: frame; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
            }

            // the edge of a window without the frame of KWin
            Rectangle {
                anchors.fill: parent
                radius: win.corners
                color: "transparent"
                border.color: Style.cardBorder
                border.width: win.fullScreen ? 0 : 1
                z: 10
            }

            Header {
                id: header
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                window: win
                info: win.info
                detail: viewer.item && viewer.item.detail !== undefined ? viewer.item.detail : ""
            }

            Rectangle {
                id: surface
                anchors.top: header.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                color: win.kind === "image" || win.kind === "video" || win.kind === "model" ? "transparent" : Style.surfaceBackground
                bottomLeftRadius: win.corners
                bottomRightRadius: win.corners
                clip: true

                Loader {
                    id: viewer
                    anchors.fill: parent
                    // nothing plays while it is hidden
                    active: Preview.shown && win.info.url !== undefined
                    Connections {
                        target: Preview
                        function onCurrentChanged() {
                            win.fellBack = false;
                            viewer.reload();
                        }
                    }
                    Connections {
                        target: viewer.item
                        ignoreUnknownSignals: true
                        function onFailedChanged() { viewer.checkFailed() }
                    }
                    // a fresh previewer for each file (and a short fade)
                    function reload() {
                        setSource("");
                        if (!active) return;
                        setSource("qrc:/qml/" + win.previewer + ".qml", { info: win.info });
                        fade.restart();
                    }
                    function checkFailed() {
                        if (win.fellBack) return;
                        if (status === Loader.Error || (item && item.failed === true)) {
                            win.fellBack = true;
                            Qt.callLater(reload);
                        }
                    }
                    onActiveChanged: if (active) reload()
                    onStatusChanged: checkFailed()
                    onLoaded: {
                        checkFailed();
                        Qt.callLater(win.fitToContent);
                    }
                    NumberAnimation { id: fade; target: viewer; property: "opacity"; from: 0; to: 1; duration: Style.fast }
                }
            }
        }
    }
}
