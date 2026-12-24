/*
    Main window of the player: a top bar
    (menu button, name, search), the navigation on the left, the library
    pages on the rounded content surface and the control bar along the
    bottom. The playing view covers the pages; in full screen a video
    fills the screen and the control bar comes up when the pointer moves.

    Files and folders dropped on the window play at once.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui
// as Native: its WindowGlass (the bare KWin request) would hide the one of
// ReBreeze.Ui, which also draws the blurred wallpaper (Mica)
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 60
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 34
    minimumHeight: Kirigami.Units.gridUnit * 24
    visible: true
    title: player.current ? i18nc("window title: what plays – app", "%1 – Media Player", player.current.title) : i18n("Media Player")
    color: Style.windowBackground
    WindowGlass { id: glass; window: win }
    // the see-through layer under the window (tests)
    readonly property alias windowGlass: glass

    // "home", "music", "videos", "queue", "settings" or "nowplaying"
    property string page: "home"
    // the library page under the playing view
    property string libraryPage: "home"
    readonly property alias pageItem: pageLoader.item
    readonly property alias player: player
    readonly property alias itemMenu: itemMenu
    readonly property alias nowPlaying: nowPlaying
    readonly property alias playerBar: bar
    readonly property bool fullScreen: visibility === Window.FullScreen
    // a video in full screen: nothing but the video, the bar on demand
    readonly property bool immersive: page === "nowplaying" && fullScreen
    property bool barShown: true

    function show(name) {
        if (name !== "nowplaying") libraryPage = name;
        else if (!player.current) return;
        page = name;
    }
    function toggleFullScreen() {
        if (fullScreen) { win.showNormal(); return; }
        if (player.current) page = "nowplaying";
        win.showFullScreen();
    }
    // files and folders (urls): play them, or add them to the queue
    // (read in a worker: a big folder does not freeze the window; true: something was handed over)
    function openUrls(urls, enqueue) {
        if (!urls || urls.length === 0) return false;
        expandThen(urls, items => {
            if (items.length === 0) return;
            if (enqueue) player.enqueue(items);
            else player.playItems(items, 0);
        });
        return true;
    }
    property int expandCount: 0
    property var expandJobs: ({})
    function expandThen(urls, then) {
        const id = ++expandCount;
        expandJobs[id] = then;
        Library.expandAsync(urls, id);
    }
    Connections {
        target: Library
        function onExpanded(id, items) {
            const then = win.expandJobs[id];
            delete win.expandJobs[id];
            if (then) then(items);
        }
    }

    // ---- the player ---------------------------------------------------------
    Player {
        id: player
        videoOutput: nowPlaying.videoOutput
        onOpenUri: uri => win.openUrls([uri], false)
        onCurrentChanged: {
            // a video opens the playing view (setting)
            if (current && current.video && Config.videoFullView && win.page !== "nowplaying") win.show("nowplaying");
        }
    }

    Component.onCompleted: {
        if (Instance.startUrls.length > 0) {
            openUrls(Instance.startUrls, false);
        } else if (Config.rememberQueue && Config.savedQueue.length > 0) {
            // the queue of the last time, ready but not playing
            expandThen(Config.savedQueue, items => {
                // not if something was started meanwhile
                if (items.length > 0 && player.queue.length === 0) player.restoreQueue(items, Config.savedIndex);
            });
        }
    }
    onClosing: Config.saveQueue(player.queue.map(x => x.url), player.index)

    // no screen saver or lock while a video plays
    Binding { target: ScreenSaver; property: "inhibit"; value: player.playing && player.hasVideo }

    Connections {
        target: Instance
        function onOpenRequested(urls) { win.openUrls(urls, false); }
        function onActivateRequested() { Instance.raise(win); }
    }
    Connections {
        target: Mpris
        function onRaiseRequested() { Instance.raise(win); }
        function onQuitRequested() { win.close(); }
    }

    // ---- keyboard ------------------------------------------------------------
    // not while typing in the search field
    readonly property bool typing: activeFocusItem !== null && activeFocusItem instanceof TextInput
    Shortcut { sequence: "Space"; enabled: !win.typing; onActivated: player.toggle() }
    Shortcut { sequence: "Media Play"; onActivated: player.toggle() }
    Shortcut { sequence: "Ctrl+P"; onActivated: player.toggle() }
    // arrow keys belong to a focused slider, spin box or choice
    readonly property bool arrowsTaken: typing || (activeFocusItem !== null
        && (activeFocusItem instanceof QQC2.Slider || activeFocusItem instanceof QQC2.SpinBox || activeFocusItem instanceof QQC2.ComboBox))
    Shortcut { sequence: "Left"; enabled: !win.arrowsTaken; onActivated: player.seekBy(-Config.seekStep * 1000) }
    Shortcut { sequence: "Right"; enabled: !win.arrowsTaken; onActivated: player.seekBy(Config.seekStep * 1000) }
    Shortcut { sequences: ["Ctrl+Left", "Media Previous"]; onActivated: player.previous() }
    Shortcut { sequences: ["Ctrl+Right", "Media Next"]; onActivated: player.next() }
    Shortcut { sequence: "M"; enabled: !win.typing; onActivated: Config.muted = !Config.muted }
    Shortcut { sequence: "Ctrl+Up"; onActivated: player.setVolume(Config.volume + 0.05) }
    Shortcut { sequence: "Ctrl+Down"; onActivated: player.setVolume(Config.volume - 0.05) }
    Shortcut { sequences: ["F11", "F"]; enabled: !win.typing || win.fullScreen; onActivated: win.toggleFullScreen() }
    Shortcut {
        sequence: "Escape"
        onActivated: win.fullScreen ? win.showNormal() : (win.page === "nowplaying" ? win.show(win.libraryPage) : undefined)
    }
    Shortcut { sequences: [StandardKey.Open]; onActivated: fileDialog.open() }
    Shortcut { sequences: [StandardKey.Find]; onActivated: { if (win.page === "nowplaying" || win.page === "settings") win.show("music"); search.forceActiveFocus(); } }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.show("home") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.show("music") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.show("videos") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.show("queue") }
    Shortcut { sequence: "Ctrl+5"; onActivated: win.show("nowplaying") }
    Shortcut { sequences: [StandardKey.Quit, StandardKey.Close]; onActivated: win.close() }

    // ---- layout -------------------------------------------------------------
    Item {
        id: frame
        anchors.fill: parent

        ColumnLayout {
            id: libraryView
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: bar.top
            spacing: 0
            visible: win.page !== "nowplaying"

            // ---- top bar ----------------------------------------------------
            Item {
                Layout.fillWidth: true
                implicitHeight: Kirigami.Units.gridUnit * 2.6

                RowLayout {
                    id: titleRow
                    anchors.left: parent.left
                    anchors.leftMargin: Kirigami.Units.smallSpacing * 2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Kirigami.Units.smallSpacing * 2
                    QQC2.ToolButton {
                        objectName: "sidebarToggle"
                        icon.name: "application-menu"
                        onClicked: Config.sidebarCollapsed = !Config.sidebarCollapsed
                        QQC2.ToolTip.text: Config.sidebarCollapsed ? i18n("Show navigation") : i18n("Collapse navigation")
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                        Accessible.name: QQC2.ToolTip.text
                    }
                    Kirigami.Icon {
                        source: "multimedia-player"
                        fallback: "media-playback-start"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    QQC2.Label { text: i18n("Media Player") }
                }
                SearchField {
                    id: search
                    objectName: "search"
                    placeholderText: i18n("Search the library")
                    anchors.centerIn: parent
                    width: Math.min(Kirigami.Units.gridUnit * 22, parent.width - 2 * (titleRow.width + Kirigami.Units.gridUnit * 1.5))
                    onTextChanged: if (text !== "" && win.page !== "music" && win.page !== "videos") win.show("music")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Sidebar {
                    id: sidebar
                    current: win.page
                    collapsed: Config.sidebarCollapsed
                    queueCount: player.queue.length
                    readonly property int targetWidth: collapsed ? collapsedWidth : Style.sidebarWidth
                    Layout.preferredWidth: targetWidth
                    Layout.maximumWidth: targetWidth
                    Behavior on Layout.preferredWidth { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                    Behavior on Layout.maximumWidth { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                    Layout.fillHeight: true
                    onPageClicked: name => win.show(name)
                }

                ContentSurface {
                    // the bar below has its own edge: no rounded corner at the bottom
                    Layout.bottomMargin: 0
                    Loader {
                        id: pageLoader
                        objectName: "pageLoader"
                        anchors.fill: parent
                        clip: true
                        readonly property string name: win.page === "nowplaying" ? win.libraryPage : win.page
                        sourceComponent: name === "music" ? musicPage : name === "videos" ? videosPage
                                       : name === "queue" ? queuePage : name === "settings" ? settingsPage : homePage
                        transform: Translate { id: shift }
                        ParallelAnimation {
                            id: enter
                            NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                            NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                        }
                        onLoaded: {
                            shift.y = Kirigami.Units.gridUnit;
                            enter.restart();
                        }
                    }
                }
            }
        }

        NowPlaying {
            id: nowPlaying
            player: win.player
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: win.immersive ? parent.bottom : bar.top
            visible: win.page === "nowplaying"
            fullScreen: win.fullScreen
            barShown: win.barShown
            onBack: { if (win.fullScreen) win.showNormal(); win.show(win.libraryPage); }
            onToggleFullScreen: win.toggleFullScreen()
            onActivity: win.wake()
        }

        PlayerBar {
            id: bar
            player: win.player
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            fullScreen: win.fullScreen
            overVideo: win.immersive && player.hasVideo
            opacity: !win.immersive || win.barShown ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
            onOpenNowPlaying: win.page === "nowplaying" ? win.show(win.libraryPage) : win.show("nowplaying")
            onToggleFullScreen: win.toggleFullScreen()
            onMenuRequested: id => win.menuAction(id)
            HoverHandler { id: barHover }
        }
    }

    // in full screen the bar hides after a moment without movement
    function wake() {
        barShown = true;
        hideTimer.restart();
    }
    Timer {
        id: hideTimer
        interval: 2500
        running: win.immersive
        onTriggered: if (win.immersive && player.playing && !barHover.hovered) win.barShown = false
    }
    onImmersiveChanged: wake()

    function menuAction(id) {
        if (id === "openFiles") fileDialog.open();
        else if (id === "openFolder") folderDialog.open();
        else if (id === "nowPlaying") show("nowplaying");
        else if (id === "queue") show("queue");
        else if (id === "clearQueue") player.clear();
        else if (id === "settings") show("settings");
    }

    // ---- pages ------------------------------------------------------------------
    Component {
        id: homePage
        HomePage {
            player: win.player
            onOpenFiles: fileDialog.open()
            onOpenFolder: folderDialog.open()
            onShowPage: name => win.show(name)
            onItemMenu: (item, x, y, items, index) => win.showItemMenu(item, x, y, items)
        }
    }
    Component {
        id: musicPage
        MusicPage {
            player: win.player
            filter: search.text
            onItemMenu: (item, x, y, items, index) => win.showItemMenu(item, x, y, items)
        }
    }
    Component {
        id: videosPage
        VideosPage {
            player: win.player
            filter: search.text
            onItemMenu: (item, x, y, items, index) => win.showItemMenu(item, x, y, items)
        }
    }
    Component {
        id: queuePage
        QueuePage {
            player: win.player
            onOpenFiles: fileDialog.open()
        }
    }
    Component {
        id: settingsPage
        SettingsPage {}
    }

    // ---- the menu of library items ---------------------------------------------
    function showItemMenu(item, x, y, items) {
        itemMenu.items = items;
        const one = items.length === 1 ? items[0] : null;
        itemMenu.popup(item, x, y, [
            { id: "play", text: i18n("Play"), icon: "media-playback-start", bold: true },
            { id: "next", text: i18n("Play next"), icon: "media-skip-forward" },
            { id: "enqueue", text: i18n("Add to the play queue"), icon: "list-add" },
            { separator: true },
            { id: "folder", text: i18n("Open the folder"), icon: "folder-open", enabled: one !== null && (one.folder || "") !== "" }
        ]);
    }
    Native.NativeMenu {
        id: itemMenu
        objectName: "itemMenu"
        property var items: []
        onTriggered: id => {
            if (id === "play") player.playItems(items, 0);
            else if (id === "next") player.playNext(items);
            else if (id === "enqueue") player.enqueue(items);
            else if (id === "folder") Qt.openUrlExternally(Library.localUrl(items[0].folder));
        }
    }

    // ---- open ---------------------------------------------------------------
    FileDialog {
        id: fileDialog
        title: i18n("Open media files")
        fileMode: FileDialog.OpenFiles
        nameFilters: [i18n("Audio and video (%1)", "*.mp3 *.flac *.ogg *.oga *.opus *.m4a *.aac *.wav *.wma *.mp4 *.m4v *.mkv *.webm *.avi *.mov *.ogv *.wmv *.mpg *.mpeg"),
                      i18n("All files (*)")]
        currentFolder: Library.localUrl(Config.musicFolders[0])
        onAccepted: win.openUrls(selectedFiles, false)
    }
    FolderDialog {
        id: folderDialog
        title: i18n("Open a folder")
        currentFolder: Library.localUrl(Config.musicFolders[0])
        onAccepted: win.openUrls([selectedFolder], false)
    }

    // ---- drag and drop --------------------------------------------------------
    DropArea {
        id: drop
        objectName: "dropArea"
        anchors.fill: parent
        keys: ["text/uri-list"]
        onEntered: drag => drag.accept(Qt.CopyAction)
        onDropped: drop => {
            if (win.openUrls(drop.urls, false)) drop.accept(Qt.CopyAction);
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            visible: drop.containsDrag
            radius: Style.radiusLarge
            color: Style.alpha(Style.accent, 0.12)
            border.color: Style.accent
            border.width: 2
            QQC2.Label {
                anchors.centerIn: parent
                text: i18n("Drop to play")
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                color: Style.text
            }
        }
    }
}
