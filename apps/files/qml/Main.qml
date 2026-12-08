/*
    Main window: tabs on top, every tab a full Explorer (navigation,
    commands, places, files, details). Shortcuts that work everywhere in
    the window are here; the ones for the file list are in FolderView.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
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
    flags: Files.ownTitleBar ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    function toggleMaximized() {
        if (maximized) showNormal();
        else showMaximized();
    }
    color: Style.windowBackground
    // the compositor blurs what is behind the see-through parts (the shared
    // glass setting of ReBreeze.Ui)
    WindowGlass { window: win }
    title: tab ? i18nc("window title: folder – app", "%1 – Files", tab.title) : i18n("Files")

    property int currentIndex: 0
    // the properties window opened last (tests)
    property var lastProperties: null
    readonly property var tabPage: tabRepeater.count > currentIndex ? tabRepeater.itemAt(currentIndex) : null
    // the explorer the shortcuts work on: the side in use of a split view
    readonly property var tab: tabPage ? tabPage.pane : null
    readonly property alias tabCount: tabRepeater.count
    function tabAt(i) { return tabRepeater.itemAt(i); }

    // "rebreeze:home" is the start page
    function newTab(url, background) {
        tabModel.insert(currentIndex + 1, { startUrl: (url || "rebreeze:home").toString() });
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
        const urls = startUrls.length ? startUrls : ["rebreeze:home"];
        for (const u of urls) tabModel.append({ startUrl: u });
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        TabStrip {
            id: strip
            Layout.fillWidth: true
            model: tabModel
            window: win
            titleBar: Files.ownTitleBar
            tabs: tabRepeater
            currentIndex: win.currentIndex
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
                    required property int index
                    initialUrl: startUrl
                    current: index === win.currentIndex
                    onOpenInNewTab: (url, background) => win.newTab(url, background)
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
    }
}
