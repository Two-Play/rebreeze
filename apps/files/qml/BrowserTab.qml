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
        // a zip, 7z or tar opens as a folder, like in the Explorer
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

    Component.onCompleted: navigate(initialUrl)

    FolderModel {
        id: folder
        url: browser.isHome ? "" : browser.url
        sortKey: Files.sortKey
        groupKey: Files.groupKey
        descending: Files.descending
        showHidden: Files.showHidden
        filter: search.text.length && !isSearch ? search.text : ""
        onRedirected: u => {
            const h = browser.history.slice();
            h[browser.historyIndex] = u.toString();
            browser.history = h;
        }
    }
    onUrlChanged: {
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
        banner.text = text;
        banner.visible = true;
    }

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
                        text: i18n("Refresh")
                        shortcutText: "F5"
                        onClicked: browser.reload()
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
                    }

                    QQC2.TextField {
                        id: search
                        objectName: "search"
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 14
                        Layout.minimumWidth: Kirigami.Units.gridUnit * 6
                        Layout.fillWidth: true
                        implicitHeight: Look.barHeight
                        placeholderText: browser.isHome ? i18n("Search Home") : browser.folder.isSearch ? i18n("Search") : i18n("Search %1", browser.title)
                        leftPadding: Kirigami.Units.gridUnit * 1.8
                        Accessible.name: i18n("Search")
                        background: Rectangle {
                            radius: Style.radius
                            color: Style.field
                            border.color: search.activeFocus ? Style.accent : Style.fieldBorder
                            Behavior on border.color { ColorAnimation { duration: Style.fast } }
                            // the accent line at the bottom while typing, like Windows 11
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: search.activeFocus ? parent.width - 2 * parent.radius : 0
                                height: 2
                                radius: 1
                                color: Style.accent
                                Behavior on width { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                            }
                        }
                        Kirigami.Icon {
                            anchors.left: parent.left
                            anchors.leftMargin: Kirigami.Units.smallSpacing * 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: Kirigami.Units.iconSizes.small
                            height: width
                            source: "search"
                            isMask: true
                            color: Style.subText
                        }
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
                    Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                    Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                    Layout.bottomMargin: Kirigami.Units.smallSpacing * 1.5
                    tab: browser
                }
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Style.separator
            }
        }

        // ---- message (mount failed, …) -------------------------------------
        Kirigami.InlineMessage {
            id: banner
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
                    Layout.preferredWidth: Files.sidebarWidth > 0 ? Files.sidebarWidth : Style.sidebarWidth
                    tab: browser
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
                            Files.sidebarWidth = Math.round(Math.max(Kirigami.Units.gridUnit * 8, Math.min(Kirigami.Units.gridUnit * 24, startW + dx)));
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
                            visible: Files.showDetailsPane
                            Layout.fillHeight: true
                            implicitWidth: 1
                            color: Style.separator
                        }
                        DetailsPane {
                            visible: Files.showDetailsPane
                            Layout.fillHeight: true
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                            tab: browser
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

    // the file list gets the keyboard when the tab is shown
    onActiveChanged: if (active && view) view.forceActiveFocus()
}
