/*
    The clock window: the navigation on the left (alarms, timer,
    stopwatch, world clock, focus, settings at the bottom), the page on
    the rounded surface beside it. See-through with Mica when the shared
    setting is on (WindowGlass); its own title bar when chosen.

    The same process rings alarms and timers (Ringer): the window may be
    closed, the background part (--background) keeps running. Without
    it, closing the window quits the clock.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 50
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 26
    minimumHeight: Kirigami.Units.gridUnit * 26
    // the background part starts without a window
    visible: !System.startsHidden
    title: i18n("Clock")

    // ---- frame ------------------------------------------------------------------------
    // with the own title bar the app draws the frame (client side), as in
    // the Files app; set once at the start, then only by the switch
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    Connections {
        target: Config
        function onChanged() {
            if (Config.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            const wasVisible = win.visible;
            win.visible = false;
            Qt.callLater(() => {
                Config.releaseWindow(win);
                win.ownFrame = Config.ownTitleBar;
                win.reframed++;
                if (!wasVisible) return;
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

    WindowGlass { id: glass; window: win; radius: win.corners }
    readonly property alias windowGlass: glass

    // closing: the background part stays, a plain window quits
    onClosing: close => {
        if (System.background) {
            close.accepted = false;
            win.hide();
        } else {
            Qt.quit();
        }
    }

    // ---- pages ------------------------------------------------------------------------
    // alarms, timer, stopwatch, world, focus or settings
    property string page: "alarms"
    readonly property alias pageLoader: pageLoader
    readonly property alias ringer: ringer
    readonly property alias sidebar: sidebar
    readonly property bool narrow: width < Kirigami.Units.gridUnit * 38

    function openPage(p) {
        if (["alarms", "timer", "stopwatch", "world", "focus", "settings"].indexOf(p) < 0) return;
        page = p;
        Config.page = p;
    }
    function bringUp(p) {
        if (p) openPage(p);
        System.activate(win);
    }

    // a second start of the clock: this window, on that page
    Connections {
        target: Instance
        function onActivateRequested(p) { win.bringUp(p); }
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.openPage("alarms") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.openPage("timer") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.openPage("stopwatch") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.openPage("world") }
    Shortcut { sequence: "Ctrl+5"; onActivated: win.openPage("focus") }
    Shortcut { sequences: [StandardKey.Preferences]; onActivated: win.openPage("settings") }
    Shortcut { sequences: [StandardKey.Close]; onActivated: win.close() }
    // the background part keeps ringing: it only closes the window
    Shortcut { sequences: [StandardKey.Quit]; onActivated: System.background ? win.close() : Qt.quit() }

    // ---- what rings -------------------------------------------------------------------
    Ringer {
        id: ringer
        mainWindow: win
    }

    // ---- layout -----------------------------------------------------------------------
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

            TitleBar {
                objectName: "titleBar"
                visible: win.ownFrame
                window: win
                iconSource: "preferences-system-time"
                Layout.fillWidth: true
            }
            Item { implicitHeight: Kirigami.Units.smallSpacing; visible: !win.ownFrame }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Sidebar {
                    id: sidebar
                    objectName: "sidebar"
                    current: win.page
                    collapsed: win.narrow
                    readonly property int targetWidth: collapsed ? collapsedWidth : Kirigami.Units.gridUnit * 12
                    Layout.preferredWidth: targetWidth
                    Layout.maximumWidth: targetWidth
                    Behavior on Layout.preferredWidth { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                    Behavior on Layout.maximumWidth { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                    Layout.fillHeight: true
                    onPageClicked: name => win.openPage(name)
                }

                // the pages, rounded towards the window
                ContentSurface {
                    Loader {
                        id: pageLoader
                        objectName: "pageLoader"
                        anchors.fill: parent
                        clip: true
                        sourceComponent: win.page === "timer" ? timerPage
                            : win.page === "stopwatch" ? stopwatchPage
                            : win.page === "world" ? worldPage
                            : win.page === "focus" ? focusPage
                            : win.page === "settings" ? settingsPage : alarmsPage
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
    }

    Component { id: alarmsPage; AlarmsPage {} }
    Component { id: timerPage; TimerPage { onMiniRequested: id => ringer.showMini(id) } }
    Component { id: stopwatchPage; StopwatchPage {} }
    Component { id: worldPage; WorldPage {} }
    Component { id: focusPage; FocusPage {} }
    Component { id: settingsPage; SettingsPage {} }

    // ---- own frame: resizing at the edges and a thin outline ----------------------------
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

    Component.onCompleted: {
        ownFrame = Config.ownTitleBar;
        page = Config.page;
        if (startPage !== "") openPage(startPage);
    }
}
