/*
    Main window: navigation on the left, the page on the right on a
    slightly darker, rounded surface – the same frame as the settings app.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 54
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 44
    minimumHeight: Kirigami.Units.gridUnit * 24
    visible: true
    title: i18n("Task Manager")
    color: Style.window

    // "processes", "performance", "settings"
    property string page: "processes"
    // the loaded page (tests)
    readonly property alias pageItem: pageLoader.item

    function show(name) {
        page = name;
    }
    // the warning's button: the apps that use the most memory first
    function showMemoryHogs() {
        System.processes.sortKey = "memory";
        System.processes.descending = true;
        page = "processes";
    }

    // ---- always on top ----------------------------------------------------
    // KWin needs the window mapped first, so it is applied a moment later
    Timer {
        id: applyAbove
        interval: 250
        onTriggered: System.keepAbove(win, System.alwaysOnTop)
    }
    Connections {
        target: System
        function onSettingsChanged() { applyAbove.restart(); }
    }
    onVisibleChanged: if (visible) applyAbove.restart()
    Component.onCompleted: applyAbove.restart()

    // a second start (Ctrl+Shift+Esc while open) brings this window up
    Connections {
        target: Instance
        function onActivateRequested() {
            System.activate(win);
            applyAbove.restart();
        }
    }

    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: {
            win.page = "processes";
            sidebar.searchField.forceActiveFocus();
        }
    }
    Shortcut {
        sequence: "Ctrl+1"
        onActivated: win.page = "processes"
    }
    Shortcut {
        sequence: "Ctrl+2"
        onActivated: win.page = "performance"
    }
    Shortcut {
        sequence: "Ctrl+3"
        onActivated: win.page = "settings"
    }
    Shortcut {
        sequence: "Ctrl+T"
        onActivated: System.alwaysOnTop = !System.alwaysOnTop
    }
    Shortcut {
        sequences: [StandardKey.Close]
        onActivated: win.close()
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            current: win.page
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
            Layout.maximumWidth: Kirigami.Units.gridUnit * 14
            Layout.fillWidth: false
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            onPageClicked: name => win.show(name)
            onSearchChanged: text => {
                System.processes.filter = text;
                if (text !== "") win.page = "processes";
            }
        }

        // content surface, rounded towards the window like Windows 11
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            color: Style.content
            radius: Style.radius * 2
            border.color: Style.cardBorder
            Layout.rightMargin: -radius
            Layout.bottomMargin: -radius

            Loader {
                id: pageLoader
                objectName: "pageLoader"
                anchors.fill: parent
                anchors.rightMargin: parent.radius
                anchors.bottomMargin: parent.radius
                clip: true
                sourceComponent: win.page === "performance" ? performancePage
                    : win.page === "settings" ? settingsPage : processesPage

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

    Component {
        id: processesPage
        ProcessesPage {
            onMemoryHogs: win.showMemoryHogs()
        }
    }
    Component {
        id: performancePage
        PerformancePage {
            onMemoryHogs: win.showMemoryHogs()
        }
    }
    Component {
        id: settingsPage
        SettingsPage {}
    }
}
