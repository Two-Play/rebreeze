/*
    Main window: a top bar (menu button that collapses the navigation,
    app name, search in the middle, "always on top" pin), below it the
    navigation on the left and the page on a slightly darker, rounded
    surface – the frame of the settings app.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 54
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 34
    minimumHeight: Kirigami.Units.gridUnit * 20
    visible: true
    title: i18n("Task Manager")
    // see-through with the desktop blurred behind, when the shared glass
    // setting is on (ReBreeze.Ui)
    color: Style.windowBackground
    WindowGlass { window: win }
    // minimized or hidden: the readings stop until the window is back
    Binding { target: System; property: "hidden"; value: !win.visible || win.visibility === Window.Minimized }

    // a narrow window: the navigation folds to its strip of symbols by itself, so
    // the list keeps room for names (the setting stays as the user chose it)
    readonly property bool narrow: width < Kirigami.Units.gridUnit * 44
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
            search.forceActiveFocus();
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- top bar ----------------------------------------------------------
        Item {
            id: topBar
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
                    enabled: !win.narrow
                    onClicked: System.sidebarCollapsed = !System.sidebarCollapsed
                    QQC2.ToolTip.text: System.sidebarCollapsed ? i18n("Show navigation") : i18n("Collapse navigation")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    Accessible.name: QQC2.ToolTip.text
                }
                Kirigami.Icon {
                    source: "utilities-system-monitor"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: i18n("Task Manager")
                }
            }

            // in the middle of the window, as long as there is room beside the title
            SearchField {
                id: search
                objectName: "search"
                placeholderText: i18n("Find a process")
                anchors.centerIn: parent
                width: Math.min(Kirigami.Units.gridUnit * 22,
                                parent.width - 2 * (Math.max(titleRow.width, pin.width) + Kirigami.Units.gridUnit * 1.5))
                onTextChanged: {
                    System.processes.filter = text;
                    if (text !== "") win.page = "processes";
                }
            }

            // always on top: pinned like a note on the screen
            QQC2.ToolButton {
                id: pin
                objectName: "pin"
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.smallSpacing * 2
                anchors.verticalCenter: parent.verticalCenter
                icon.name: "window-pin"
                checkable: true
                checked: System.alwaysOnTop
                onToggled: System.alwaysOnTop = checked
                QQC2.ToolTip.text: System.alwaysOnTop ? i18n("Always on top: on (Ctrl+T)") : i18n("Always on top (Ctrl+T)")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                Accessible.name: i18n("Always on top")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Sidebar {
                id: sidebar
                current: win.page
                collapsed: System.sidebarCollapsed || win.narrow
                readonly property int targetWidth: collapsed ? collapsedWidth : Style.sidebarWidth
                Layout.preferredWidth: targetWidth
                Layout.maximumWidth: targetWidth
                Behavior on Layout.preferredWidth { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                Behavior on Layout.maximumWidth { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                Layout.fillWidth: false
                Layout.fillHeight: true
                onPageClicked: name => win.show(name)
            }

            // content surface, rounded towards the window
            ContentSurface {

                Loader {
                    id: pageLoader
                    objectName: "pageLoader"
                    anchors.fill: parent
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
