/*
    Main window of the viewer: a
    tool bar on top (name and place in the folder, zoom, turning, delete,
    info; slide show, full screen and more on the right), the picture in
    the middle with arrows on both sides, the film strip of the folder at
    the bottom and the info pane on the right. Full screen and the slide
    show hide everything but the picture; moving the mouse brings a small
    bar with the controls back.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ImageViewer
import ReBreeze.Ui
// qualified: its WindowGlass (the C++ half) would hide ReBreeze.Ui's, which
// draws the Mica layer
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 56
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 26
    minimumHeight: Kirigami.Units.gridUnit * 18
    visible: true
    title: Viewer.fileName !== "" ? i18nc("window title: file name – app", "%1 – Photos", Viewer.fileName) : i18n("Photos")
    color: Style.windowBackground
    WindowGlass { id: glass; objectName: "windowGlass"; window: win }

    // "viewer" or "settings"
    property string page: "viewer"
    property bool slideshow: false
    property bool slideshowPaused: false
    readonly property bool fullScreen: visibility === QQC2.ApplicationWindow.FullScreen
    // only the picture
    readonly property bool immersive: fullScreen || slideshow
    // the controls over the picture after the mouse moved (immersive)
    property bool peek: false
    property int restoreVisibility: QQC2.ApplicationWindow.Windowed
    readonly property bool hasPicture: Viewer.currentIndex >= 0
    // a message at the top of the picture for a moment
    property string toast: ""
    property string toastType: "info"
    // the message offers to bring the file back from the trash
    property bool toastUndo: false
    // for tests
    readonly property alias imageView: imageView
    readonly property alias pageItem: settingsLoader.item
    readonly property alias deleteDialog: askDelete
    readonly property alias menu: menu
    readonly property alias windowGlass: glass

    // ---- actions ------------------------------------------------------------
    function open() { Viewer.openDialog(win); }
    function next() { if (Viewer.next() && slideshow) slideshowTimer.restart(); }
    function previous() { if (Viewer.previous() && slideshow) slideshowTimer.restart(); }
    function setFullScreen(on) {
        if (on === fullScreen) return;
        if (on) {
            restoreVisibility = visibility === QQC2.ApplicationWindow.Maximized ? visibility : QQC2.ApplicationWindow.Windowed;
            showFullScreen();
        } else {
            visibility = restoreVisibility;
        }
    }
    function startSlideshow() {
        if (!hasPicture) return;
        page = "viewer";
        slideshowPaused = false;
        slideshow = true;
        setFullScreen(true);
        imageView.fit();
        slideshowTimer.restart();
    }
    function stopSlideshow() {
        if (!slideshow) return;
        slideshow = false;
        setFullScreen(false);
    }
    // Escape: out of the slide show, full screen or the settings
    function leave() {
        if (slideshow) stopSlideshow();
        else if (fullScreen) setFullScreen(false);
        else if (page === "settings") page = "viewer";
    }
    function askTrash() {
        if (!hasPicture) return;
        if (Viewer.confirmDelete) {
            askDelete.path = Viewer.currentUrl;
            askDelete.name = Viewer.fileName;
            askDelete.open();
        } else Viewer.trashCurrent();
    }
    function showToast(text, type, undo) {
        toastUndo = undo === true;
        toast = text;
        toastType = type || "info";
        toastTimer.restart();
    }
    function showPeek() {
        peek = true;
        peekTimer.restart();
    }

    Connections {
        target: Viewer
        function onTrashed(name) { win.showToast(i18n("“%1” was moved to the trash.", name), "positive", true); }
        function onRestored(name) { win.showToast(i18n("“%1” is back.", name), "positive"); }
        function onFailed(message) { win.showToast(message, "error"); }
    }
    onImmersiveChanged: if (!immersive) peek = false

    Timer {
        id: slideshowTimer
        interval: Viewer.slideshowInterval * 1000
        repeat: true
        running: win.slideshow && !win.slideshowPaused && !askDelete.opened && Viewer.count > 1
        onTriggered: if (!Viewer.next()) win.stopSlideshow()
    }
    Timer { id: peekTimer; interval: 2500; onTriggered: win.peek = false }
    Timer { id: toastTimer; interval: 5000; onTriggered: win.toast = "" }

    // ---- keys -----------------------------------------------------------------
    readonly property bool viewing: page === "viewer"
    Shortcut { sequences: ["Right", "PgDown"]; enabled: win.viewing; onActivated: win.next() }
    Shortcut { sequences: ["Left", "PgUp"]; enabled: win.viewing; onActivated: win.previous() }
    Shortcut { sequence: "Home"; enabled: win.viewing; onActivated: Viewer.first() }
    Shortcut { sequence: "End"; enabled: win.viewing; onActivated: Viewer.last() }
    Shortcut { sequences: [StandardKey.ZoomIn, "Ctrl+=", "+"]; enabled: win.viewing && win.hasPicture; onActivated: imageView.zoomIn() }
    Shortcut { sequences: [StandardKey.ZoomOut, "-"]; enabled: win.viewing && win.hasPicture; onActivated: imageView.zoomOut() }
    Shortcut { sequence: "Ctrl+0"; enabled: win.viewing; onActivated: imageView.fit() }
    Shortcut { sequence: "Ctrl+1"; enabled: win.viewing; onActivated: imageView.actualSize() }
    Shortcut { sequence: "Ctrl+R"; enabled: win.viewing && win.hasPicture; onActivated: imageView.rotate(90) }
    Shortcut { sequences: ["Ctrl+Shift+R", "Ctrl+L"]; enabled: win.viewing && win.hasPicture; onActivated: imageView.rotate(-90) }
    Shortcut { sequence: "F11"; onActivated: win.setFullScreen(!win.fullScreen) }
    Shortcut { sequence: "F5"; onActivated: win.slideshow ? win.stopSlideshow() : win.startSlideshow() }
    Shortcut { sequence: "Space"; enabled: win.slideshow; onActivated: win.slideshowPaused = !win.slideshowPaused }
    Shortcut { sequence: "Escape"; onActivated: win.leave() }
    Shortcut { sequences: [StandardKey.Delete]; enabled: win.viewing; onActivated: win.askTrash() }
    Shortcut { sequences: [StandardKey.Open]; onActivated: win.open() }
    Shortcut { sequence: "Ctrl+I"; enabled: win.viewing; onActivated: Viewer.showInfo = !Viewer.showInfo }
    Shortcut { sequences: [StandardKey.Copy]; enabled: win.viewing && win.hasPicture; onActivated: Viewer.copyImage() }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.page = win.page === "settings" ? "viewer" : "settings" }
    Shortcut { sequences: [StandardKey.Close, StandardKey.Quit]; onActivated: win.close() }

    // ---- menus ------------------------------------------------------------------
    Native.NativeMenu {
        id: menu
        translucent: Style.blur
        onTriggered: id => win.run(id)
    }
    function sep() { return { separator: true }; }
    function openWithEntry() {
        const apps = Viewer.apps().map(a => ({ id: "app:" + a.id, text: a.name, icon: a.iconName }));
        return { text: i18n("Open with"), icon: "document-open", enabled: hasPicture,
                 items: apps.concat(apps.length ? [sep()] : [], [{ id: "openWithOther", text: i18n("Other app…") }]) };
    }
    function contextEntries() {
        return [
            openWithEntry(),
            { id: "showInFolder", text: i18n("Show in folder"), icon: "folder-open" },
            { id: "copy", text: i18n("Copy"), icon: "edit-copy", shortcut: "Ctrl+C" },
            sep(),
            { id: "rotateLeft", text: i18n("Rotate view left"), icon: "object-rotate-left", shortcut: "Ctrl+Shift+R" },
            { id: "rotateRight", text: i18n("Rotate view right"), icon: "object-rotate-right", shortcut: "Ctrl+R" },
            { id: "fit", text: i18n("Fit to window"), icon: "zoom-fit-best", shortcut: "Ctrl+0" },
            { id: "actual", text: i18n("Actual size"), icon: "zoom-original", shortcut: "Ctrl+1" },
            sep(),
            { id: "slideshow", text: i18n("Slide show"), icon: "media-playback-start", shortcut: "F5" },
            { id: "fullscreen", text: fullScreen ? i18n("Leave full screen") : i18n("Full screen"),
              icon: fullScreen ? "view-restore" : "view-fullscreen", shortcut: "F11" },
            { id: "info", text: i18n("Info"), icon: "documentinfo", checkable: true, checked: Viewer.showInfo, shortcut: "Ctrl+I" },
            sep(),
            { id: "delete", text: i18n("Delete"), icon: "edit-delete", shortcut: "Del" }];
    }
    function moreEntries() {
        return [
            { id: "open", text: i18n("Open…"), icon: "document-open", shortcut: "Ctrl+O" },
            openWithEntry(),
            { id: "showInFolder", text: i18n("Show in folder"), icon: "folder-open", enabled: hasPicture },
            { id: "copy", text: i18n("Copy"), icon: "edit-copy", enabled: hasPicture, shortcut: "Ctrl+C" },
            sep(),
            { id: "slideshow", text: i18n("Slide show"), icon: "media-playback-start", enabled: hasPicture, shortcut: "F5" },
            { id: "filmstrip", text: i18n("Film strip"), icon: "view-list-icons", checkable: true, checked: Viewer.showFilmstrip },
            sep(),
            { id: "settings", text: i18n("Settings"), icon: "configure", shortcut: "Ctrl+," }];
    }
    function run(id) {
        if (id.startsWith("app:")) return Viewer.openWith(id.substring(4));
        if (id.startsWith("zoom:")) return imageView.zoomTo(+id.substring(5));
        switch (id) {
        case "open": return open();
        case "openWithOther": return Viewer.openWithDialog();
        case "showInFolder": return Viewer.showInFolder();
        case "copy": Viewer.copyImage(); return showToast(i18n("Copied."), "positive");
        case "rotateLeft": return imageView.rotate(-90);
        case "rotateRight": return imageView.rotate(90);
        case "fit": return imageView.fit();
        case "actual": return imageView.actualSize();
        case "slideshow": return startSlideshow();
        case "fullscreen": return setFullScreen(!fullScreen);
        case "info": return Viewer.showInfo = !Viewer.showInfo;
        case "filmstrip": return Viewer.showFilmstrip = !Viewer.showFilmstrip;
        case "settings": return page = "settings";
        case "delete": return askTrash();
        }
    }

    ConfirmDialog {
        id: askDelete
        objectName: "deleteDialog"
        // the picture the dialog was opened for, not the one shown when it is answered
        property url path
        property string name: ""
        title: i18n("Delete “%1”?", name)
        text: i18n("The picture is moved to the trash, where it can be restored.")
        acceptText: i18n("Delete")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: Viewer.trashFile(path)
    }

    // ---- the window -----------------------------------------------------------
    // the pointer moved: the controls show for a moment (immersive); it
    // hides with them
    HoverHandler {
        cursorShape: win.immersive && !win.peek ? Qt.BlankCursor : Qt.ArrowCursor
        onPointChanged: if (win.immersive) win.showPeek()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- tool bar ---------------------------------------------------------
        Item {
            id: topBar
            objectName: "topBar"
            visible: !win.immersive
            Layout.fillWidth: true
            implicitHeight: Kirigami.Units.gridUnit * 2.6

            RowLayout {
                id: nameRow
                anchors.left: parent.left
                anchors.leftMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, tools.x - Kirigami.Units.gridUnit - anchors.leftMargin)
                spacing: Kirigami.Units.smallSpacing * 2

                Kirigami.Icon {
                    source: "image-x-generic"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    objectName: "fileName"
                    textFormat: Text.PlainText
                    text: win.page === "settings" ? i18n("Settings") : Viewer.fileName !== "" ? Viewer.fileName : i18n("Photos")
                    elide: Text.ElideMiddle
                    Layout.fillWidth: implicitWidth > width
                    Layout.maximumWidth: implicitWidth
                    Layout.minimumWidth: Math.min(implicitWidth, Kirigami.Units.gridUnit * 3)
                }
                QQC2.Label {
                    objectName: "position"
                    textFormat: Text.PlainText
                    visible: win.hasPicture && win.page === "viewer"
                    text: i18nc("picture n of m", "%1 of %2", Viewer.currentIndex + 1, Viewer.count)
                    color: Style.subText
                }
                // the rest of the room, so name and place stay on the left
                Item { Layout.fillWidth: true }
            }

            // in the middle: what changes the view of the picture
            RowLayout {
                id: tools
                objectName: "tools"
                anchors.centerIn: parent
                spacing: 2
                visible: win.page === "viewer"
                enabled: win.hasPicture

                BarButton {
                    objectName: "zoomOut"
                    icon.name: "zoom-out"
                    text: i18n("Zoom out")
                    shortcut: "Ctrl+-"
                    onClicked: imageView.zoomOut()
                }
                QQC2.ToolButton {
                    id: zoomButton
                    objectName: "zoomLevel"
                    text: i18nc("zoom level in percent", "%1 %", Math.round(imageView.zoom * 100))
                    font.features: { "tnum": 1 }
                    implicitWidth: Math.max(implicitContentWidth + leftPadding + rightPadding, Kirigami.Units.gridUnit * 4)
                    onClicked: menu.toggle(zoomButton, 0, zoomButton.height, [
                        { id: "fit", text: i18n("Fit to window"), icon: "zoom-fit-best", shortcut: "Ctrl+0" },
                        { id: "actual", text: i18n("Actual size"), icon: "zoom-original", shortcut: "Ctrl+1" },
                        sep(),
                        { id: "zoom:0.25", text: i18nc("zoom level in percent", "%1 %", 25) },
                        { id: "zoom:0.5", text: i18nc("zoom level in percent", "%1 %", 50) },
                        { id: "zoom:2", text: i18nc("zoom level in percent", "%1 %", 200) },
                        { id: "zoom:4", text: i18nc("zoom level in percent", "%1 %", 400) }])
                    QQC2.ToolTip.text: i18n("Zoom")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    Accessible.name: i18n("Zoom: %1", text)
                }
                BarButton {
                    objectName: "zoomIn"
                    icon.name: "zoom-in"
                    text: i18n("Zoom in")
                    shortcut: "Ctrl++"
                    onClicked: imageView.zoomIn()
                }
                BarButton {
                    objectName: "fit"
                    icon.name: imageView.fitted ? "zoom-original" : "zoom-fit-best"
                    text: imageView.fitted ? i18n("Actual size") : i18n("Fit to window")
                    shortcut: imageView.fitted ? "Ctrl+1" : "Ctrl+0"
                    onClicked: imageView.fitted ? imageView.actualSize() : imageView.fit()
                }
                Rectangle { implicitWidth: 1; implicitHeight: Kirigami.Units.gridUnit; color: Style.separator; Layout.leftMargin: 4; Layout.rightMargin: 4 }
                BarButton {
                    objectName: "rotateLeft"
                    icon.name: "object-rotate-left"
                    text: i18n("Rotate view left")
                    shortcut: "Ctrl+Shift+R"
                    onClicked: imageView.rotate(-90)
                }
                BarButton {
                    objectName: "rotateRight"
                    icon.name: "object-rotate-right"
                    text: i18n("Rotate view right")
                    shortcut: "Ctrl+R"
                    onClicked: imageView.rotate(90)
                }
                Rectangle { implicitWidth: 1; implicitHeight: Kirigami.Units.gridUnit; color: Style.separator; Layout.leftMargin: 4; Layout.rightMargin: 4 }
                BarButton {
                    objectName: "delete"
                    icon.name: "edit-delete"
                    text: i18n("Delete")
                    shortcut: "Del"
                    onClicked: win.askTrash()
                }
                BarButton {
                    objectName: "info"
                    icon.name: "documentinfo"
                    text: i18n("Info")
                    shortcut: "Ctrl+I"
                    checkable: true
                    checked: Viewer.showInfo
                    onToggled: Viewer.showInfo = checked
                }
            }

            RowLayout {
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.smallSpacing * 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                BarButton {
                    objectName: "slideshow"
                    visible: win.page === "viewer"
                    enabled: win.hasPicture
                    icon.name: "media-playback-start"
                    text: i18n("Slide show")
                    shortcut: "F5"
                    onClicked: win.startSlideshow()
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
        }

        // ---- picture, info pane, settings ------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Item {
                id: stage
                objectName: "stage"
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.page === "viewer"

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    Item {
                        id: pictureArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        HoverHandler { id: stageHover }
                        // a black ground, if chosen, and always in full screen
                        Rectangle {
                            anchors.fill: parent
                            visible: win.immersive || Viewer.background === "black"
                            color: "black"
                        }

                        ImageView {
                            id: imageView
                            objectName: "imageView"
                            anchors.fill: parent
                            visible: win.hasPicture
                            source: Viewer.currentUrl
                            imageSize: Viewer.imageSize
                            animated: Viewer.animated
                            onTapped: if (win.immersive) win.showPeek()
                            onContextMenu: menu.popupAtCursor(imageView, win.contextEntries())
                            onSwiped: direction => direction > 0 ? win.next() : win.previous()
                        }

                        QQC2.Label {
                            objectName: "loadError"
                            anchors.centerIn: parent
                            width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 24)
                            visible: win.hasPicture && imageView.failed
                            text: i18n("This picture cannot be shown.") + (Viewer.error !== "" ? "\n" + Viewer.error : "")
                            color: win.immersive ? "white" : Style.subText
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                        }

                        EmptyState {
                            objectName: "emptyState"
                            anchors.centerIn: parent
                            visible: !win.hasPicture
                            onOpenRequested: win.open()
                        }

                        // previous and next at the sides, while the pointer is over the picture
                        Repeater {
                            model: [-1, 1]
                            delegate: QQC2.AbstractButton {
                                id: arrow
                                required property int modelData
                                objectName: modelData < 0 ? "previousArrow" : "nextArrow"
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: modelData < 0 ? parent.left : undefined
                                anchors.right: modelData > 0 ? parent.right : undefined
                                anchors.margins: Kirigami.Units.largeSpacing
                                width: Kirigami.Units.gridUnit * 2
                                height: Kirigami.Units.gridUnit * 3.2
                                hoverEnabled: true
                                enabled: Viewer.count > 1 && (Viewer.wrapAround
                                         || (modelData < 0 ? Viewer.currentIndex > 0 : Viewer.currentIndex < Viewer.count - 1))
                                opacity: enabled && (stageHover.hovered && !win.immersive || win.peek) ? 1 : 0
                                visible: opacity > 0
                                Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
                                onClicked: modelData < 0 ? win.previous() : win.next()
                                Accessible.name: modelData < 0 ? i18n("Previous picture") : i18n("Next picture")
                                QQC2.ToolTip.text: Accessible.name
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                                background: Rectangle {
                                    radius: Style.radius
                                    color: arrow.down ? Style.cardPressed : arrow.hovered ? Style.raisedSolid : Style.alpha(Style.raisedSolid, 0.85)
                                    border.color: arrow.visualFocus ? Kirigami.Theme.highlightColor : Style.cardBorder
                                    border.width: arrow.visualFocus ? 2 : 1
                                }
                                contentItem: Kirigami.Icon {
                                    source: arrow.modelData < 0 ? "go-previous" : "go-next"
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                    color: Style.text
                                }
                            }
                        }

                        // a message for a moment (moved to the trash, an error)
                        Notice {
                            objectName: "toast"
                            anchors.top: parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.topMargin: Kirigami.Units.largeSpacing
                            width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 26)
                            type: win.toastType
                            text: win.toast
                            actionText: win.toastUndo ? i18n("Undo") : ""
                            onAction: { win.toastUndo = false; Viewer.undoTrash(); }
                            opacity: win.toast !== "" ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
                            // readable on the picture
                            Rectangle { anchors.fill: parent; z: -1; radius: parent.radius; color: Style.window }
                        }

                        // full screen and slide show: the controls after the mouse moved
                        Rectangle {
                            id: floatingBar
                            objectName: "floatingBar"
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Kirigami.Units.gridUnit
                            width: floatRow.implicitWidth + Kirigami.Units.smallSpacing * 4
                            height: floatRow.implicitHeight + Kirigami.Units.smallSpacing * 2
                            radius: Style.radiusLarge
                            color: Style.raisedSolid
                            border.color: Style.cardBorder
                            opacity: win.immersive && win.peek ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
                            HoverHandler { onHoveredChanged: if (hovered) peekTimer.stop(); else peekTimer.restart() }

                            RowLayout {
                                id: floatRow
                                anchors.centerIn: parent
                                spacing: 2
                                BarButton { icon.name: "go-previous"; text: i18n("Previous picture"); shortcut: "Left"; onClicked: win.previous() }
                                BarButton {
                                    objectName: "playPause"
                                    icon.name: win.slideshow && !win.slideshowPaused ? "media-playback-pause" : "media-playback-start"
                                    text: !win.slideshow ? i18n("Slide show") : win.slideshowPaused ? i18n("Continue") : i18n("Pause")
                                    shortcut: win.slideshow ? i18nc("key", "Space") : "F5"
                                    onClicked: win.slideshow ? win.slideshowPaused = !win.slideshowPaused : win.startSlideshow()
                                }
                                BarButton { icon.name: "go-next"; text: i18n("Next picture"); shortcut: "Right"; onClicked: win.next() }
                                Rectangle { implicitWidth: 1; implicitHeight: Kirigami.Units.gridUnit; color: Style.separator; Layout.leftMargin: 4; Layout.rightMargin: 4 }
                                BarButton {
                                    icon.name: imageView.fitted ? "zoom-original" : "zoom-fit-best"
                                    text: imageView.fitted ? i18n("Actual size") : i18n("Fit to window")
                                    onClicked: imageView.fitted ? imageView.actualSize() : imageView.fit()
                                }
                                BarButton {
                                    objectName: "leaveFullScreen"
                                    icon.name: "view-restore"
                                    text: win.slideshow ? i18n("End slide show") : i18n("Leave full screen")
                                    shortcut: i18nc("key", "Esc")
                                    onClicked: win.leave()
                                }
                            }
                        }
                    }

                    Filmstrip {
                        id: filmstrip
                        Layout.fillWidth: true
                        visible: Viewer.showFilmstrip && Viewer.count > 1 && !win.immersive
                    }
                }
            }

            Loader {
                id: settingsLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: win.page === "settings"
                visible: active
                sourceComponent: SettingsPage { onBack: win.page = "viewer" }
            }

            InfoPane {
                id: infoPane
                visible: Viewer.showInfo && win.page === "viewer" && !win.immersive && win.hasPicture
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                Layout.fillHeight: true
                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
                onCloseRequested: Viewer.showInfo = false
            }
        }
    }

    // pictures dropped on the window
    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: drop => {
            if (drop.hasUrls && Viewer.openFirst(drop.urls)) {
                win.page = "viewer";
                drop.acceptProposedAction();
            }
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
}
