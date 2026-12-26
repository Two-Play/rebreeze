/*
    Main window of the 3D viewer: a tool bar on top (name, view and display,
    picture of the view, panes; open, full screen and more on the right), the
    model in the middle with its animations at the bottom, and a pane on the
    right with the scene settings and the facts of the model. Without a
    model the start page shows the recent files.

    With the own title bar (setting) the tool bar is the title bar: it moves
    the window and carries the window buttons.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ModelViewer
import ReBreeze.Ui
// qualified: its WindowGlass (the C++ half) would hide ReBreeze.Ui's, which
// draws the Mica layer
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 58
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 28
    minimumHeight: Kirigami.Units.gridUnit * 20
    visible: true
    title: Viewer.fileName !== "" ? i18nc("window title: file name – app", "%1 – 3D Viewer", Viewer.fileName) : i18n("3D Viewer")

    // ---- own or system frame (as in Files and Terminal) ----------------------
    // set once at the start, then only by the setting (no binding: it has to
    // differ from the setting for a moment)
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    // who draws the frame is settled when a window is shown, so a change
    // means hiding it for a moment
    Connections {
        target: Viewer
        function onSettingsChanged() {
            if (Viewer.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            win.visible = false;
            Qt.callLater(() => {
                Viewer.releaseWindow(win);
                win.ownFrame = Viewer.ownTitleBar;
                win.reframed++;
                if (wasMaximized) win.showMaximized();
                else win.showNormal();
                win.requestActivate();
            });
        }
    }
    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    function toggleMaximized() {
        if (maximized) showNormal();
        else showMaximized();
    }
    readonly property int corners: ownFrame && !maximized ? Style.windowRadius : 0
    color: corners > 0 ? "transparent" : Style.windowBackground

    WindowGlass { id: glass; objectName: "windowGlass"; window: win; radius: win.corners }

    // "start", "model" or "settings"
    property string page: "start"
    readonly property bool hasModel: Viewer.source.toString() !== ""
    readonly property bool fullScreen: visibility === QQC2.ApplicationWindow.FullScreen
    property int restoreVisibility: QQC2.ApplicationWindow.Windowed
    // a message at the top of the view for a moment
    property string toast: ""
    property string toastType: "info"
    property string toastPath: ""
    // for tests
    readonly property alias modelView: modelView
    readonly property alias menu: menu
    readonly property alias windowGlass: glass
    readonly property alias pageItem: settingsLoader.item

    Connections {
        target: Viewer
        function onCurrentChanged() { win.page = win.hasModel ? "model" : "start"; }
        function onFailed(message) { win.showToast(message, "error"); }
        function onScreenshotSaved(path) {
            win.showToast(i18n("Picture saved as “%1”.", path.split("/").pop()), "positive", path);
        }
    }

    // ---- actions ------------------------------------------------------------
    function open() { Viewer.openDialog(win); }
    function setFullScreen(on) {
        if (on === fullScreen) return;
        if (on) {
            restoreVisibility = visibility === QQC2.ApplicationWindow.Maximized ? visibility : QQC2.ApplicationWindow.Windowed;
            showFullScreen();
        } else {
            visibility = restoreVisibility;
        }
    }
    function showToast(text, type, path) {
        toast = text;
        toastType = type || "info";
        toastPath = path || "";
        toastTimer.restart();
    }
    // a picture of the view; asks where (path given: no question, tests)
    function screenshot(path) {
        if (!modelView.ready) return;
        if (path) modelView.screenshot(path);
        else Viewer.askScreenshot(win);
    }
    Connections {
        target: Viewer
        function onScreenshotPathChosen(path) { if (modelView.ready) modelView.screenshot(path); }
    }

    function togglePane(which) {
        Viewer.pane = Viewer.pane === which ? "" : which;
    }
    function leave() {
        if (fullScreen) setFullScreen(false);
        else if (page === "settings") page = hasModel ? "model" : "start";
    }
    readonly property var displayModeNames: ({
        shaded: i18n("Shaded"), wireframe: i18n("Wireframe"), shadedWireframe: i18n("Shaded with wireframe"),
        normals: i18n("Normals"), uv: i18n("UV check")
    })
    readonly property var sideNames: ({
        front: i18n("Front"), back: i18n("Back"), left: i18n("Left"), right: i18n("Right"), top: i18n("Top"), bottom: i18n("Bottom")
    })
    readonly property var sides: ["front", "back", "left", "right", "top", "bottom"]
    function cycleDisplayMode() {
        const modes = Object.keys(displayModeNames);
        Viewer.displayMode = modes[(modes.indexOf(Viewer.displayMode) + 1) % modes.length];
    }

    Timer { id: toastTimer; interval: 5000; onTriggered: win.toast = "" }

    // ---- keys -----------------------------------------------------------------
    readonly property bool viewing: page === "model" && hasModel
    Shortcut { sequences: [StandardKey.Open]; onActivated: win.open() }
    Shortcut { sequences: ["R", "Home"]; enabled: win.viewing; onActivated: modelView.resetView() }
    Shortcut { sequence: "1"; enabled: win.viewing; onActivated: modelView.showSide("front") }
    Shortcut { sequence: "2"; enabled: win.viewing; onActivated: modelView.showSide("back") }
    Shortcut { sequence: "3"; enabled: win.viewing; onActivated: modelView.showSide("left") }
    Shortcut { sequence: "4"; enabled: win.viewing; onActivated: modelView.showSide("right") }
    Shortcut { sequence: "5"; enabled: win.viewing; onActivated: modelView.showSide("top") }
    Shortcut { sequence: "6"; enabled: win.viewing; onActivated: modelView.showSide("bottom") }
    Shortcut { sequences: [StandardKey.ZoomIn, "+", "="]; enabled: win.viewing; onActivated: modelView.zoomBy(0.8) }
    Shortcut { sequences: [StandardKey.ZoomOut, "-"]; enabled: win.viewing; onActivated: modelView.zoomBy(1.25) }
    Shortcut { sequence: "W"; enabled: win.viewing; onActivated: win.cycleDisplayMode() }
    Shortcut { sequence: "T"; enabled: win.viewing; onActivated: Viewer.textures = !Viewer.textures }
    Shortcut { sequence: "G"; enabled: win.viewing; onActivated: Viewer.showGrid = !Viewer.showGrid }
    Shortcut { sequence: "Space"; enabled: win.viewing && modelView.animationCount > 0; onActivated: modelView.playing = !modelView.playing }
    Shortcut { sequences: [StandardKey.Save]; enabled: win.viewing; onActivated: win.screenshot() }
    Shortcut { sequence: "Ctrl+I"; enabled: win.viewing; onActivated: win.togglePane("info") }
    Shortcut { sequence: "Ctrl+L"; enabled: win.viewing; onActivated: win.togglePane("scene") }
    Shortcut { sequence: "F11"; onActivated: win.setFullScreen(!win.fullScreen) }
    Shortcut { sequence: "Escape"; onActivated: win.leave() }
    Shortcut { sequence: "Ctrl+W"; enabled: win.hasModel; onActivated: Viewer.close() }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.page = win.page === "settings" ? (win.hasModel ? "model" : "start") : "settings" }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: win.close() }

    // ---- menus ------------------------------------------------------------------
    Native.NativeMenu {
        id: menu
        translucent: Style.blur
        onTriggered: id => win.run(id)
    }
    function sep() { return { separator: true }; }
    function viewEntries() {
        return [{ id: "reset", text: i18n("Reset view"), icon: "zoom-fit-best", shortcut: "R" }, sep()].concat(
            sides.map((s, i) => ({ id: "side:" + s, text: sideNames[s], shortcut: String(i + 1) })));
    }
    function displayEntries() {
        return Object.keys(displayModeNames).map(m => ({ id: "mode:" + m, text: displayModeNames[m], radio: "mode", checked: Viewer.displayMode === m }))
            .concat([sep(), { id: "textures", text: i18n("Textures"), checkable: true, checked: Viewer.textures,
                              enabled: Viewer.displayMode !== "uv", shortcut: "T" }]);
    }
    function contextEntries() {
        return [
            { id: "reset", text: i18n("Reset view"), icon: "zoom-fit-best", shortcut: "R" },
            { text: i18n("View from"), icon: "view-preview", items: sides.map((s, i) => ({ id: "side:" + s, text: sideNames[s], shortcut: String(i + 1) })) },
            { text: i18n("Display"), icon: "view-visible", items: displayEntries() },
            sep(),
            { id: "grid", text: i18n("Grid"), checkable: true, checked: Viewer.showGrid, shortcut: "G" },
            { id: "shadow", text: i18n("Shadow"), checkable: true, checked: Viewer.showShadow },
            sep(),
            { id: "screenshot", text: i18n("Save picture…"), icon: "camera-photo", shortcut: "Ctrl+S" },
            { id: "showInFolder", text: i18n("Show in folder"), icon: "folder-open" },
            { id: "info", text: i18n("Info"), icon: "documentinfo", checkable: true, checked: Viewer.pane === "info", shortcut: "Ctrl+I" }];
    }
    function moreEntries() {
        const recent = Viewer.recentFiles.filter(r => r.exists).slice(0, 8)
            .map((r, i) => ({ id: "recent:" + i, text: r.name }));
        return [
            { id: "open", text: i18n("Open…"), icon: "document-open", shortcut: "Ctrl+O" },
            { text: i18n("Recent files"), icon: "document-open-recent", enabled: recent.length > 0, items: recent },
            { id: "showInFolder", text: i18n("Show in folder"), icon: "folder-open", enabled: hasModel },
            { id: "close", text: i18n("Close model"), icon: "document-close", enabled: hasModel, shortcut: "Ctrl+W" },
            sep(),
            { id: "fullscreen", text: fullScreen ? i18n("Leave full screen") : i18n("Full screen"),
              icon: fullScreen ? "view-restore" : "view-fullscreen", shortcut: "F11" },
            { id: "settings", text: i18n("Settings"), icon: "configure", shortcut: "Ctrl+," }];
    }
    property var recentEntry: null
    function run(id) {
        if (id.startsWith("side:")) return modelView.showSide(id.substring(5));
        if (id.startsWith("mode:")) return Viewer.displayMode = id.substring(5);
        if (id.startsWith("animation:")) return modelView.animationIndex = +id.substring(10);
        if (id.startsWith("speed:")) return modelView.speed = +id.substring(6);
        if (id.startsWith("recent:")) {
            const r = Viewer.recentFiles.filter(r => r.exists)[+id.substring(7)];
            return r ? Viewer.open(r.url) : undefined;
        }
        switch (id) {
        case "open": return open();
        case "reset": return modelView.resetView();
        case "textures": return Viewer.textures = !Viewer.textures;
        case "grid": return Viewer.showGrid = !Viewer.showGrid;
        case "shadow": return Viewer.showShadow = !Viewer.showShadow;
        case "screenshot": return screenshot();
        case "showInFolder": return Viewer.showInFolder("");
        case "info": return togglePane("info");
        case "close": return Viewer.close();
        case "fullscreen": return setFullScreen(!fullScreen);
        case "settings": return page = "settings";
        case "recentOpen": return recentEntry && recentEntry.exists ? Viewer.open(recentEntry.url) : undefined;
        case "recentFolder": return recentEntry ? Viewer.showInFolder(recentEntry.path) : undefined;
        case "recentRemove": return recentEntry ? Viewer.removeRecent(recentEntry.path) : undefined;
        }
    }

    // ---- the window -----------------------------------------------------------
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- tool bar (and title bar with the own frame) ----------------------------
        Item {
            id: topBar
            objectName: "topBar"
            visible: !win.fullScreen
            Layout.fillWidth: true
            implicitHeight: Kirigami.Units.gridUnit * 2.7

            // with the own frame: moves the window, a double click maximizes
            DragHandler {
                enabled: win.ownFrame
                target: null
                onActiveChanged: if (active) win.startSystemMove()
            }
            TapHandler {
                enabled: win.ownFrame
                onDoubleTapped: win.toggleMaximized()
            }

            RowLayout {
                id: nameRow
                anchors.left: parent.left
                anchors.leftMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, (tools.visible ? tools.x : rightRow.x) - Kirigami.Units.gridUnit - anchors.leftMargin)
                spacing: Kirigami.Units.smallSpacing * 2

                Kirigami.Icon {
                    source: "shape-cuboid"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    objectName: "fileName"
                    text: win.page === "settings" ? i18n("Settings") : Viewer.fileName !== "" ? Viewer.fileName : i18n("3D Viewer")
                    elide: Text.ElideMiddle
                    Layout.fillWidth: implicitWidth > width
                    Layout.maximumWidth: implicitWidth
                    Layout.minimumWidth: Math.min(implicitWidth, Kirigami.Units.gridUnit * 3)
                }
                Item { Layout.fillWidth: true }
            }

            // in the middle: what changes the view of the model
            RowLayout {
                id: tools
                objectName: "tools"
                anchors.centerIn: parent
                spacing: 2
                visible: win.viewing && win.width > Kirigami.Units.gridUnit * 34
                enabled: modelView.ready

                BarButton {
                    objectName: "resetView"
                    icon.name: "zoom-fit-best"
                    text: i18n("Reset view")
                    shortcut: "R"
                    onClicked: modelView.resetView()
                }
                QQC2.ToolButton {
                    id: viewButton
                    objectName: "viewButton"
                    icon.name: "view-preview"
                    text: i18n("View")
                    onClicked: menu.toggle(viewButton, 0, viewButton.height, win.viewEntries())
                    QQC2.ToolTip.text: i18n("Look at the model from one side")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
                QQC2.ToolButton {
                    id: displayButton
                    objectName: "displayButton"
                    icon.name: "view-visible"
                    text: win.displayModeNames[Viewer.displayMode]
                    onClicked: menu.toggle(displayButton, 0, displayButton.height, win.displayEntries())
                    QQC2.ToolTip.text: i18n("How the model is shown (W)")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
                Rectangle { implicitWidth: 1; implicitHeight: Kirigami.Units.gridUnit; color: Style.separator; Layout.leftMargin: 4; Layout.rightMargin: 4 }
                BarButton {
                    objectName: "screenshot"
                    icon.name: "camera-photo"
                    text: i18n("Save picture")
                    shortcut: "Ctrl+S"
                    onClicked: win.screenshot()
                }
                BarButton {
                    objectName: "scenePaneButton"
                    icon.name: "lighttable"
                    text: i18n("Scene")
                    shortcut: "Ctrl+L"
                    checkable: true
                    checked: Viewer.pane === "scene"
                    onToggled: Viewer.pane = checked ? "scene" : ""
                }
                BarButton {
                    objectName: "infoPaneButton"
                    icon.name: "documentinfo"
                    text: i18n("Info")
                    shortcut: "Ctrl+I"
                    checkable: true
                    checked: Viewer.pane === "info"
                    onToggled: Viewer.pane = checked ? "info" : ""
                }
            }

            RowLayout {
                id: rightRow
                anchors.right: windowButtons.visible ? windowButtons.left : parent.right
                anchors.rightMargin: Kirigami.Units.smallSpacing * 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                BarButton {
                    objectName: "openTool"
                    icon.name: "document-open"
                    text: i18n("Open")
                    shortcut: "Ctrl+O"
                    onClicked: win.open()
                }
                BarButton {
                    objectName: "fullscreen"
                    icon.name: "view-fullscreen"
                    text: i18n("Full screen")
                    shortcut: "F11"
                    onClicked: win.setFullScreen(true)
                }
                BarButton {
                    id: more
                    objectName: "more"
                    icon.name: "overflow-menu"
                    text: i18n("More")
                    onClicked: {
                        menu.rightAligned = true;
                        menu.toggle(more, more.width, more.height, win.moreEntries());
                        menu.rightAligned = false;
                    }
                }
            }
            WindowButtons {
                id: windowButtons
                window: win
                visible: win.ownFrame
                anchors.right: parent.right
                anchors.top: parent.top
                height: parent.height - Kirigami.Units.smallSpacing
            }
        }

        // ---- start page, model, settings, pane ------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            StartPage {
                id: startPage
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.page === "start"
                onOpenRequested: win.open()
                onRecentMenu: (entry, tile) => {
                    win.recentEntry = entry;
                    menu.popupAtCursor(tile, [
                        { id: "recentOpen", text: i18n("Open"), icon: "document-open", enabled: entry.exists },
                        { id: "recentFolder", text: i18n("Show in folder"), icon: "folder-open", enabled: entry.exists },
                        sep(),
                        { id: "recentRemove", text: i18n("Remove from the list"), icon: "list-remove" }]);
                }
            }

            Item {
                id: stage
                objectName: "stage"
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.page === "model"

                // the view in a rounded frame, like the content of other ReBreeze apps
                Item {
                    id: frame
                    anchors.fill: parent
                    anchors.margins: win.fullScreen ? 0 : Kirigami.Units.smallSpacing * 2
                    anchors.topMargin: 0

                    ModelView {
                        id: modelView
                        objectName: "modelView"
                        anchors.fill: parent
                        source: Viewer.source
                        lighting: Viewer.lighting
                        background: Viewer.background
                        showGrid: Viewer.showGrid
                        showShadow: Viewer.showShadow
                        displayMode: Viewer.displayMode
                        textures: Viewer.textures
                        onContextMenu: menu.popupAtCursor(modelView, win.contextEntries())
                        // the small picture of the start page, once it is drawn
                        onLoaded: thumbnailTimer.restart()
                        // a file that cannot be shown is not one to come back to
                        onFailedChanged: if (failed) Viewer.removeRecent(Viewer.filePath)
                        layer.enabled: !win.fullScreen && Style.radiusLarge > 0
                        layer.effect: RoundedMask { radius: Style.radiusLarge }
                    }
                    Timer {
                        id: thumbnailTimer
                        interval: 900
                        onTriggered: if (modelView.ready) modelView.thumbnail()
                    }

                    Kirigami.LoadingPlaceholder {
                        anchors.centerIn: parent
                        visible: modelView.loading
                        text: i18n("Loading…")
                    }
                    ColumnLayout {
                        objectName: "loadError"
                        anchors.centerIn: parent
                        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 26)
                        visible: modelView.failed
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: "dialog-warning"
                            Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                            Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                            Layout.alignment: Qt.AlignHCenter
                        }
                        Kirigami.Heading {
                            text: i18n("This model cannot be shown")
                            level: 2
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: modelView.errorString
                            color: Style.subText
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                            visible: text !== ""
                        }
                        AccentButton {
                            text: i18n("Open another file")
                            icon.name: "document-open"
                            Layout.alignment: Qt.AlignHCenter
                            onClicked: win.open()
                        }
                    }

                    AnimationBar {
                        id: animationBar
                        view: modelView
                        menu: menu
                        visible: modelView.ready && modelView.animationCount > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Kirigami.Units.largeSpacing
                        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 30)
                    }

                    // full screen: the way back
                    BarButton {
                        objectName: "leaveFullScreen"
                        visible: win.fullScreen
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Kirigami.Units.largeSpacing
                        icon.name: "view-restore"
                        text: i18n("Leave full screen")
                        shortcut: i18nc("key", "Esc")
                        onClicked: win.setFullScreen(false)
                        background: Rectangle { radius: Style.radius; color: Style.raisedSolid; border.color: Style.cardBorder }
                    }
                }
            }

            Loader {
                id: settingsLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: win.page === "settings"
                visible: active
                sourceComponent: SettingsPage { onBack: win.page = win.hasModel ? "model" : "start" }
            }

            SidePane {
                id: sidePane
                view: modelView
                visible: Viewer.pane !== "" && win.page === "model" && !win.fullScreen
                Layout.preferredWidth: Kirigami.Units.gridUnit * 19
                Layout.fillHeight: true
                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
                onCloseRequested: Viewer.pane = ""
            }
        }
    }

    // a message for a moment (picture saved, an error)
    Notice {
        objectName: "toast"
        parent: win.contentItem
        z: 50
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: topBar.height + Kirigami.Units.largeSpacing
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 26)
        type: win.toastType
        text: win.toast
        actionText: win.toastPath !== "" ? i18n("Show in folder") : ""
        onAction: Viewer.showInFolder(win.toastPath)
        opacity: win.toast !== "" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
        Rectangle { anchors.fill: parent; z: -1; radius: parent.radius; color: Style.window }
    }

    // models dropped on the window
    DropArea {
        parent: win.contentItem
        anchors.fill: parent
        z: 60
        keys: ["text/uri-list"]
        onDropped: drop => {
            if (drop.hasUrls && Viewer.openFirst(drop.urls)) drop.acceptProposedAction();
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing * 2
            visible: parent.containsDrag
            radius: Style.radiusLarge
            color: Style.alpha(Style.accent, 0.12)
            border.color: Style.dropTarget
            border.width: 2
            QQC2.Label {
                anchors.centerIn: parent
                text: i18n("Drop to open")
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.4
                color: Style.text
            }
        }
    }

    // ---- own frame: resizing at the edges and a thin outline ----------------
    Repeater {
        model: win.ownFrame && !win.maximized ? [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.TopEdge | Qt.LeftEdge, c: Qt.SizeFDiagCursor }, { e: Qt.BottomEdge | Qt.RightEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.TopEdge | Qt.RightEdge, c: Qt.SizeBDiagCursor }, { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }] : []
        delegate: MouseArea {
            required property var modelData
            readonly property int edge: modelData.e
            readonly property int grip: 5
            readonly property int corner: 14
            z: 100
            x: (edge & Qt.RightEdge) ? win.width - (edge & (Qt.TopEdge | Qt.BottomEdge) ? corner : grip) : 0
            y: (edge & Qt.BottomEdge) ? win.height - (edge & (Qt.LeftEdge | Qt.RightEdge) ? corner : grip) : 0
            width: (edge & (Qt.LeftEdge | Qt.RightEdge)) ? ((edge & (Qt.TopEdge | Qt.BottomEdge)) ? corner : grip) : win.width
            height: (edge & (Qt.TopEdge | Qt.BottomEdge)) ? ((edge & (Qt.LeftEdge | Qt.RightEdge)) ? corner : grip) : win.height
            parent: win.contentItem
            cursorShape: modelData.c
            hoverEnabled: true
            onPressed: win.startSystemResize(edge)
        }
    }
    Rectangle {
        parent: win.contentItem
        anchors.fill: parent
        z: 99
        visible: win.ownFrame && !win.maximized
        color: "transparent"
        border.color: Style.separator
        radius: win.corners
    }

    Component.onCompleted: ownFrame = Viewer.ownTitleBar
}
