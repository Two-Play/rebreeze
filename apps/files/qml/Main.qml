/*
    Main window: tabs on top, every tab a full file manager (navigation,
    commands, places, files, details). Shortcuts that work everywhere in
    the window are here; the ones for the file list are in FolderView.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 30
    minimumHeight: Kirigami.Units.gridUnit * 20
    visible: true
    // with the own title bar the app draws the frame (client side)
    // set once at the start, then only by the switch below (no binding: it
    // has to differ from the setting for a moment)
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    // who draws the frame is settled when a window is shown, so a change
    // means hiding it for a moment
    Connections {
        target: Files
        function onSettingsChanged() {
            if (Files.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            win.visible = false;
            Qt.callLater(() => {
                Files.releaseWindow(win);
                win.ownFrame = Files.ownTitleBar;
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
    // its own frame is rounded like the others, filling the screen it is not
    readonly property int corners: ownFrame && !maximized ? Style.windowRadius : 0
    color: corners > 0 ? "transparent" : Style.windowBackground
    // the compositor blurs what is behind the see-through parts (the shared
    // glass setting of ReBreeze.Ui)
    WindowGlass { window: win; radius: win.corners }
    title: tab ? i18nc("window title: folder – app", "%1 – Files", tab.title) : i18n("Files")

    property int currentIndex: 0
    // the properties window opened last (tests)
    property var lastProperties: null
    readonly property var tabPage: tabRepeater.count > currentIndex ? tabRepeater.itemAt(currentIndex) : null
    // the file view the shortcuts work on: the side in use of a split view
    readonly property var tab: tabPage ? tabPage.pane : null
    readonly property alias tabCount: tabRepeater.count
    function tabAt(i) { return tabRepeater.itemAt(i); }

    // "rebreeze:home" is the start page
    function newTab(url, background) {
        tabModel.insert(currentIndex + 1, tabEntry({ url: (url || "rebreeze:home").toString() }));
        if (!background) currentIndex = currentIndex + 1;
    }
    function closeTab(i) {
        if (tabModel.count <= 1) {
            win.close();
            return;
        }
        tabModel.remove(i);
        if (currentIndex >= tabModel.count) currentIndex = tabModel.count - 1;
        else if (i < currentIndex) currentIndex--;
    }

    ListModel { id: tabModel }
    // every row has the same roles (a ListModel takes them from the first)
    function tabEntry(t) {
        return { startUrl: t.url, startSplit: !!t.split, startSplitUrl: t.splitUrl || "",
                 startRatio: t.ratio || 0.5, startSide: t.side || 0 };
    }

    // ---- as it was closed ------------------------------------------------------
    // only a window started on its own: one opened for a folder (from another
    // app, Ctrl+N, a tab pulled out) neither takes over nor replaces it
    readonly property bool keepsSession: startUrls.length === 0
    property string savedSession: ""
    property size normalSize
    function sessionNow() {
        const tabs = [];
        for (let i = 0; i < tabRepeater.count; ++i) {
            const p = tabRepeater.itemAt(i);
            tabs.push({ url: p.leftPane.url, split: p.split, splitUrl: p.rightPane ? p.rightPane.url : "",
                        ratio: p.ratio, side: p.focusedSide });
        }
        return { tabs: tabs, current: currentIndex, width: normalSize.width, height: normalSize.height, maximized: maximized };
    }
    function saveSession() {
        if (!keepsSession || !Files.restoreTabs || tabRepeater.count === 0) return;
        if (visibility === Window.Windowed) normalSize = Qt.size(width, height);
        const now = sessionNow(), text = JSON.stringify(now);
        if (text === savedSession) return;
        savedSession = text;
        Files.saveSession(now);
    }
    // also while open: logging out or a crash may not close the window
    Timer {
        interval: 3000
        repeat: true
        running: win.keepsSession && Files.restoreTabs
        onTriggered: win.saveSession()
    }
    onClosing: saveSession()
    // a folder that is gone (a drive not plugged in) opens as the start page
    function stillThere(url) {
        return url.startsWith("file:") && !Files.exists(url) ? "rebreeze:home" : url;
    }
    function restoreSession() {
        const s = keepsSession && Files.restoreTabs ? Files.session() : {};
        if (!s.tabs || !s.tabs.length) return false;
        if (s.width > 0 && s.height > 0) {
            width = s.width;
            height = s.height;
        }
        for (const t of s.tabs)
            tabModel.append(tabEntry({ url: stillThere(t.url), split: t.split, splitUrl: stillThere(t.splitUrl || ""),
                                       ratio: t.ratio, side: t.side }));
        currentIndex = Math.max(0, Math.min(tabModel.count - 1, s.current || 0));
        if (s.maximized) showMaximized();
        return true;
    }
    function moveTab(from, to) {
        if (from === to || from < 0 || to < 0) return;
        // keep the tabs as they are: the model only holds the start url
        tabModel.move(from, to, 1);
        if (currentIndex === from) currentIndex = to;
        else if (from < currentIndex && to >= currentIndex) currentIndex--;
        else if (from > currentIndex && to <= currentIndex) currentIndex++;
    }
    // a tab pulled out of the window opens in a window of its own
    function detachTab(i) {
        const page = tabRepeater.itemAt(i);
        if (!page || tabModel.count < 2) return;
        Files.newWindow(page.url);
        closeTab(i);
    }

    // one properties window per request, next to this window
    Component {
        id: propertiesComponent
        PropertiesWindow {}
    }
    Connections {
        target: Files
        function onPropertiesRequested(urls) {
            const w = propertiesComponent.createObject(win, { urls: urls, transientParent: win });
            win.lastProperties = w;
            w.show();
            w.requestActivate();
        }
    }
    Component.onCompleted: {
        ownFrame = Files.ownTitleBar;
        normalSize = Qt.size(width, height);
        if (restoreSession()) return;
        const urls = startUrls.length ? startUrls : ["rebreeze:home"];
        for (const u of urls) tabModel.append(tabEntry({ url: u }));
    }

    Shortcut {
        sequences: [StandardKey.AddTab, "Ctrl+T"]
        onActivated: win.newTab()
    }
    Shortcut {
        sequences: [StandardKey.Close]
        onActivated: strip.closeAnimated(win.currentIndex)
    }
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: Files.newWindow(win.tab ? win.tab.url : Files.homeUrl)
    }
    Shortcut {
        sequences: [StandardKey.NextChild, "Ctrl+PgDown"]
        onActivated: win.currentIndex = (win.currentIndex + 1) % tabModel.count
    }
    Shortcut {
        sequences: [StandardKey.PreviousChild, "Ctrl+PgUp"]
        onActivated: win.currentIndex = (win.currentIndex - 1 + tabModel.count) % tabModel.count
    }
    Shortcut {
        sequences: ["Alt+Left", StandardKey.Back]
        onActivated: win.tab.back()
    }
    Shortcut {
        sequences: ["Alt+Right", StandardKey.Forward]
        onActivated: win.tab.forward()
    }
    Shortcut {
        sequence: "Alt+Up"
        onActivated: win.tab.up()
    }
    Shortcut {
        sequence: "Alt+Home"
        onActivated: win.tab.navigate("rebreeze:home")
    }
    Shortcut {
        sequences: [StandardKey.Refresh, "Ctrl+R"]
        onActivated: win.tab.reload()
    }
    Shortcut {
        sequences: ["Ctrl+L", "Alt+D", "F4"]
        onActivated: win.tab.editAddress()
    }
    Shortcut {
        sequences: [StandardKey.Find, "Ctrl+E", "F3"]
        onActivated: win.tab.focusSearch()
    }
    Shortcut {
        sequences: ["Ctrl+H", "Alt+."]
        onActivated: Files.showHidden = !Files.showHidden
    }
    Shortcut {
        sequence: "Alt+P"
        onActivated: Files.showDetailsPane = !Files.showDetailsPane
    }
    Shortcut {
        sequence: "Ctrl+Shift+N"
        onActivated: win.tab.newFolder()
    }
    Shortcut {
        sequences: [StandardKey.Undo]
        enabled: Files.canUndo
        onActivated: Files.undo()
    }
    Shortcut {
        sequence: "Ctrl+1"
        onActivated: Files.viewMode = "details"
    }
    Shortcut {
        sequence: "Ctrl+2"
        onActivated: Files.viewMode = "tiles"
    }
    Shortcut {
        sequence: "Ctrl+3"
        onActivated: Files.viewMode = "icons"
    }
    Shortcut {
        sequences: [StandardKey.ZoomIn]
        onActivated: win.tab.zoom(1)
    }
    Shortcut {
        sequences: [StandardKey.ZoomOut]
        onActivated: win.tab.zoom(-1)
    }
    Shortcut {
        sequence: "Ctrl+Shift+S"
        onActivated: win.tabPage.toggleSplit()
    }
    Shortcut {
        sequence: "F6"
        onActivated: win.tabPage.switchSide()
    }
    Shortcut {
        sequence: "F10"
        onActivated: win.tab.openMoreMenu()
    }

    // what the corners of the shape cut off
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: win.corners
        visible: false
        layer.enabled: win.corners > 0
    }
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: win.corners > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            TabStrip {
                id: strip
                objectName: "tabStrip"
                Layout.fillWidth: true
                model: tabModel
                window: win
                titleBar: Files.ownTitleBar
                pages: tabRepeater
                currentIndex: win.currentIndex
                // a tab: the folder's name and icon, from its page
                tabInfo: (index, model, page) => ({ title: page ? page.title : "", icon: page ? page.iconName : "" })
                implicitHeight: Math.round(Kirigami.Units.gridUnit * 2.3)
                minTabWidth: Kirigami.Units.gridUnit * 3.5
                maxTabWidth: Kirigami.Units.gridUnit * 14
                leadingSpace: Kirigami.Units.smallSpacing * 2
                idleChipOpacity: 0.65
                outline: true
                animateClose: true
                detachable: true
                newOnMiddleClick: Files.ownTitleBar
                newText: i18n("New tab")
                newShortcut: "Ctrl+T"
                closeShortcut: "Ctrl+W"
                onActivated: i => win.currentIndex = i
                onCloseRequested: i => win.closeTab(i)
                onNewRequested: win.newTab()
                onMoveRequested: (from, to) => win.moveTab(from, to)
                onDetachRequested: i => win.detachTab(i)
            }

            StackLayout {
                id: stack
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: win.currentIndex

                Repeater {
                    id: tabRepeater
                    model: tabModel
                    delegate: TabPage {
                        required property string startUrl
                        required property bool startSplit
                        required property string startSplitUrl
                        required property real startRatio
                        required property int startSide
                        required property int index
                        initialUrl: startUrl
                        Component.onCompleted: if (startSplit) restoreSplit(startSplitUrl, startRatio, startSide)
                        current: index === win.currentIndex
                        onOpenInNewTab: (url, background) => win.newTab(url, background)
                    }
                }
            }
        }
    }

    // ---- own frame: resizing at the edges -----------------------------------------
    Repeater {
        model: Files.ownTitleBar && !win.maximized ? [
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
    // a thin outline, the window has no frame of its own then
    Rectangle {
        parent: win.contentItem
        anchors.fill: parent
        z: 99
        visible: Files.ownTitleBar && !win.maximized
        color: "transparent"
        border.color: Style.separator
        radius: win.corners
    }
}
