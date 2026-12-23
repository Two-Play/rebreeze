/*
    One tab: the raised band (navigation buttons, address bar, search,
    command bar), below it the places, the files or the start page, the
    details pane and the status bar. Every tab has its own folder, history
    and selection.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

Item {
    id: browser

    property string initialUrl: "rebreeze:home"
    property bool active: false
    signal openInNewTab(url url, bool background)

    // ---- split view (TabPage.qml) ---------------------------------------------
    property bool splitPane: false
    property Item otherPane: null
    property bool sidebarShown: true
    property bool detailsShown: true
    // whom the places and the details pane work on
    property Item sideTarget: browser
    property Item detailsTarget: browser
    signal splitToggleRequested()
    signal focusRequested()
    function containsItem(item) {
        for (; item; item = item.parent) if (item === browser) return true;
        return false;
    }

    // ---- as the file picker (Picker.qml) --------------------------------------
    // files that are opened are handed to the picker instead of an app;
    // the command bar keeps only what a dialog needs
    property bool picker: false
    signal picked(var urls)
    property var nameFilters: []
    property var mimeFilters: []
    property bool foldersOnly: false
    property bool singleSelection: false

    readonly property string url: history.length ? history[historyIndex] : ""
    readonly property bool isHome: url === "rebreeze:home"
    readonly property string title: isHome ? i18n("Home") : (folder.title || url)
    readonly property string iconName: isHome ? "go-home" : (folder.iconName || "folder")
    readonly property alias folder: folder
    readonly property Item view: content.item && !isHome ? content.item : null

    property var history: []
    property int historyIndex: 0
    readonly property bool canBack: historyIndex > 0
    readonly property bool canForward: historyIndex < history.length - 1
    readonly property bool canUp: !isHome && Files.parentUrl(url).toString() !== ""

    function navigate(target) {
        const u = target.toString();
        if (u === "" ) return;
        if (u === url) {
            reload();
            return;
        }
        const h = history.slice(0, historyIndex + 1);
        h.push(u);
        history = h;
        historyIndex = h.length - 1;
    }
    function back() { if (canBack) historyIndex--; }
    function forward() { if (canForward) historyIndex++; }
    function up() {
        if (isHome) return;
        const p = Files.parentUrl(url).toString();
        if (p !== "") {
            // the folder we came from is selected in its parent
            folder.expectNew(url, false);
            navigate(p);
        }
    }
    function reload() { folder.reload(); }
    // the archive this folder is in, or ""
    readonly property string archive: isHome ? "" : Archives.archiveFile(url).toString()
    // inside an archive: all of it next to the archive file, then show it there
    function extractAll() {
        const file = archive;
        if (file === "") return;
        const where = Files.parentUrl(file);
        navigate(where);
        Archives.extract([file], where, true);
    }
    function editAddress() { address.edit(); }
    function focusSearch() { search.forceActiveFocus(); search.selectAll(); }
    function newFolder() {
        if (!isHome && folder.writable) folder.expectNew(Files.newFolder(folder.url), true);
    }
    function newTextFile() {
        if (!isHome && folder.writable) folder.expectNew(Files.newTextFile(folder.url), true);
    }
    function zoom(step) {
        if (Files.viewMode !== "icons") {
            Files.viewMode = "icons";
            return;
        }
        const sizes = [48, 64, 96, 128, 192, 256];
        let i = sizes.indexOf(Files.iconSize);
        if (i < 0) i = 2;
        Files.iconSize = sizes[Math.max(0, Math.min(sizes.length - 1, i + step))];
    }
    function openMoreMenu() { commands.openMore(); }
    // open what was activated: folders here, files with their app
    function activate(urls, isDirs, mimes) {
        if (urls.length === 1 && isDirs[0]) {
            navigate(urls[0]);
            return;
        }
        if (picker) {
            browser.picked(urls);
            return;
        }
        // a zip, 7z or tar opens as a folder
        if (urls.length === 1 && mimes && Archives.canBrowse(mimes[0])) {
            const inside = Archives.browseUrl(urls[0], mimes[0]);
            if (inside.toString() !== "") {
                navigate(inside);
                return;
            }
        }
        const files = [];
        for (let i = 0; i < urls.length; ++i) {
            if (isDirs[i]) browser.openInNewTab(urls[i], true);
            else files.push(urls[i]);
        }
        if (files.length) Files.open(files);
    }
    // files from the start page (recent files)
    function openFiles(urls) {
        if (picker) browser.picked(urls);
        else Files.open(urls);
    }

    Component.onCompleted: navigate(initialUrl)

    FolderModel {
        id: folder
        url: browser.isHome ? "" : browser.url
        sortKey: Files.sortKey
        groupKey: Files.groupKey
        descending: Files.descending
        showHidden: Files.showHidden
        filter: search.text.length && !isSearch ? search.text : ""
        nameFilters: browser.nameFilters
        mimeFilters: browser.mimeFilters
        foldersOnly: browser.foldersOnly
        singleSelection: browser.singleSelection
        onRedirected: u => {
            const h = browser.history.slice();
            h[browser.historyIndex] = u.toString();
            browser.history = h;
        }
    }
    onUrlChanged: {
        banner.visible = false;
        // a new folder starts unfiltered; a search keeps its text
        if (!folder.isSearch) search.text = "";
    }

    Connections {
        target: Places
        function onReady(u) { if (browser.active && browser.pendingPlace) { browser.pendingPlace = false; browser.navigate(u); } }
        function onFailed(message) { if (browser.active) browser.showMessage(message); }
    }
    property bool pendingPlace: false
    function openPlace(row) {
        pendingPlace = true;
        Places.open(row);
    }
    function showMessage(text) {
        banner.operation = false;
        banner.text = text;
        banner.visible = true;
    }
    function hideMessage() { banner.visible = false; }
    function showOperations() { operations.open(); }
    function batchRename() {
        const rows = folder.selectedRows();
        if (rows.length < 2) return;
        if (renameWindow) renameWindow.close();
        renameWindow = batchComponent.createObject(browser, {
            urls: folder.selectedUrls(), dirs: rows.map(r => folder.get(r).isDir), taken: folder.allNames(),
            transientParent: browser.Window.window });
        renameWindow.show();
        renameWindow.requestActivate();
    }
    // the open one, if any
    property var renameWindow: null
    Component {
        id: batchComponent
        BatchRenameWindow {
            id: renaming
            onClosing: {
                if (browser.renameWindow === renaming) browser.renameWindow = null;
                if (browser.view) browser.view.forceActiveFocus();
                destroy();
            }
        }
    }
    // a typed path to a file: its folder, with the file selected
    function reveal(file) {
        const strip = u => u.toString().replace(/\/$/, "");
        const parent = Files.parentUrl(file);
        if (strip(parent) !== strip(url)) navigate(parent);
        folder.expectNew(file, false);
    }
    Connections {
        target: Files
        enabled: browser.active
        function onOperationProblem(message) {
            browser.showMessage(message);
            banner.operation = true;
        }
    }
    OperationsDialog { id: operations }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- the raised band ----------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: band.implicitHeight
            color: Style.raised

            ColumnLayout {
                id: band
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing * 2
                    Layout.bottomMargin: Kirigami.Units.smallSpacing

                    BarButton {
                        icon.name: "go-previous"
                        enabled: browser.canBack
                        text: i18n("Back")
                        shortcutText: "Alt+Left"
                        onClicked: browser.back()
                    }
                    BarButton {
                        icon.name: "go-next"
                        enabled: browser.canForward
                        text: i18n("Forward")
                        shortcutText: "Alt+Right"
                        onClicked: browser.forward()
                    }
                    BarButton {
                        icon.name: "go-up"
                        enabled: browser.canUp
                        text: i18n("Up")
                        shortcutText: "Alt+Up"
                        onClicked: browser.up()
                    }
                    BarButton {
                        icon.name: folder.loading ? "process-stop" : "view-refresh"
                        enabled: !browser.isHome
                        text: folder.loading ? i18n("Stop") : i18n("Refresh")
                        shortcutText: folder.loading ? "Esc" : "F5"
                        onClicked: folder.loading ? folder.stop() : browser.reload()
                    }

                    AddressBar {
                        id: address
                        Layout.fillWidth: true
                        url: browser.url
                        isHome: browser.isHome
                        title: browser.title
                        iconName: browser.iconName
                        onNavigateRequested: u => browser.navigate(u)
                        onNewTabRequested: u => browser.openInNewTab(u, true)
                        onInvalid: message => browser.showMessage(message)
                        onFileRequested: u => browser.reveal(u)
                        onAccepted: browser.hideMessage()
                    }

                    // the shared search field (ReBreeze.Ui): frame, focus
                    // animation and magnifier like every text field
                    SearchField {
                        id: search
                        objectName: "search"
                        Layout.preferredWidth: Kirigami.Units.gridUnit * (browser.splitPane ? 7 : 14)
                        Layout.maximumWidth: Kirigami.Units.gridUnit * (browser.splitPane ? 9 : 14)
                        Layout.minimumWidth: Kirigami.Units.gridUnit * (browser.splitPane ? 5 : 6)
                        Layout.fillWidth: true
                        implicitHeight: Look.barHeight
                        placeholderText: browser.isHome ? i18n("Search Home") : browser.folder.isSearch ? i18n("Search") : i18n("Search %1", browser.title)
                        Accessible.name: i18n("Search")
                        // Enter searches all subfolders, typing only filters this one
                        onAccepted: {
                            if (text.trim() === "") return;
                            const base = browser.isHome ? Files.homeUrl : (folder.isSearch ? Files.parentUrl(folder.url) : folder.url);
                            browser.navigate(Files.searchUrl(base, text.trim()));
                        }
                        Keys.onEscapePressed: {
                            text = "";
                            if (browser.view) browser.view.forceActiveFocus();
                        }
                        Keys.onDownPressed: if (browser.view) browser.view.forceActiveFocus()
                    }
                }

                CommandBar {
                    id: commands
                    Layout.fillWidth: true
                    // never widens the band (a narrow side of a split view)
                    Layout.minimumWidth: 0
                    Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                    Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                    Layout.bottomMargin: Kirigami.Units.smallSpacing * 1.5
                    tab: browser
                    picker: browser.picker
                }
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Style.separator
            }
            // which side of a split view is in use
            Rectangle {
                objectName: "paneMarker"
                visible: browser.splitPane && browser.active
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 2
                color: Style.accent
            }
        }

        // ---- message (mount failed, …) -------------------------------------
        Kirigami.InlineMessage {
            id: banner
            objectName: "banner"
            property bool operation: false
            actions: [
                Kirigami.Action {
                    text: i18n("Show files")
                    visible: banner.operation
                    onTriggered: operations.open()
                }
            ]
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            type: Kirigami.MessageType.Error
            showCloseButton: true
            visible: false
        }

        // ---- places | files | details ---------------------------------------
        // the places sit on the band's surface like the navigation of the
        // other apps; files and details on the rounded content surface
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Style.raised

            RowLayout {
                anchors.fill: parent
                spacing: 0

                Sidebar {
                    id: sidebar
                    Layout.fillHeight: true
                    // while the edge is dragged: the new width, written to the settings on release
                    property real dragWidth: -1
                    Layout.preferredWidth: dragWidth > 0 ? dragWidth : Files.sidebarWidth > 0 ? Files.sidebarWidth : Style.sidebarWidth
                    visible: browser.sidebarShown
                    tab: browser.sideTarget
                    // above the content surface, so its edge can be grabbed
                    z: 1

                    // drag the edge to resize the places
                    MouseArea {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.rightMargin: -4
                        width: 6
                        cursorShape: Qt.SplitHCursor
                        property real startX
                        property real startW
                        onPressed: mouse => {
                            startX = mapToItem(null, mouse.x, 0).x;
                            startW = sidebar.width;
                        }
                        onPositionChanged: mouse => {
                            const dx = mapToItem(null, mouse.x, 0).x - startX;
                            sidebar.dragWidth = Math.round(Math.max(Kirigami.Units.gridUnit * 8, Math.min(Kirigami.Units.gridUnit * 24, startW + dx)));
                        }
                        onReleased: {
                            if (sidebar.dragWidth > 0) Files.sidebarWidth = sidebar.dragWidth;
                            sidebar.dragWidth = -1;
                        }
                        onDoubleClicked: Files.sidebarWidth = 0
                    }
                }

                ContentSurface {
                    color: Style.surfaceBackground

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        ColumnLayout {
                            id: filesColumn
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            Loader {
                                id: content
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                sourceComponent: browser.isHome ? homePage : folderPage

                                // folders and the start page fade in and rise a little
                                transform: Translate { id: shift }
                                ParallelAnimation {
                                    id: enter
                                    NumberAnimation { target: content; property: "opacity"; from: 0.2; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                                }
                                function play() {
                                    shift.y = Kirigami.Units.gridUnit * 0.6;
                                    enter.restart();
                                }
                                Connections {
                                    target: browser
                                    function onUrlChanged() { content.play(); }
                                }
                            }

                            StatusBar {
                                Layout.fillWidth: true
                                tab: browser
                            }
                        }

                        Rectangle {
                            visible: Files.showDetailsPane && browser.detailsShown
                            Layout.fillHeight: true
                            implicitWidth: 1
                            color: Style.separator
                        }
                        DetailsPane {
                            visible: Files.showDetailsPane && browser.detailsShown
                            Layout.fillHeight: true
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                            tab: browser.detailsTarget
                        }
                    }
                }
            }
        }
    }

    Component {
        id: homePage
        HomePage {
            tab: browser
        }
    }
    Component {
        id: folderPage
        FolderView {
            tab: browser
            model: folder
        }
    }

    // while files are dragged: what letting go would do
    Rectangle {
        objectName: "dragHint"
        visible: browser.active && Files.dragHint !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.gridUnit * 3
        z: 20
        width: hint.implicitWidth + Kirigami.Units.gridUnit * 2
        height: hint.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: height / 2
        color: Style.accent
        QQC2.Label {
            id: hint
            anchors.centerIn: parent
            text: Files.dragHint
            color: Style.accentText
            font.weight: Font.DemiBold
        }
        // Ctrl or Shift pressed without moving the pointer
        Timer {
            running: parent.visible
            repeat: true
            interval: 100
            onTriggered: Files.refreshDragHint()
        }
    }

    // a press anywhere picks this side of a split view (the handler only
    // watches, the press goes on to what is under it)
    Item {
        anchors.fill: parent
        visible: browser.splitPane
        z: 50
        PointHandler {
            acceptedButtons: Qt.AllButtons
            onActiveChanged: if (active) browser.focusRequested()
        }
    }

    // the file list gets the keyboard when the tab is shown, unless
    // something else of it already has it
    onActiveChanged: if (active && view && !containsItem(Window.activeFocusItem)) view.forceActiveFocus()
}
