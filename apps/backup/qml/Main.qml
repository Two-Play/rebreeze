/*
    The backup window: the navigation on the left (overview, restore,
    system snapshots, setup at the bottom), the page on the rounded
    surface beside it. See-through with Mica when the shared setting is on
    (WindowGlass).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 56
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 30
    minimumHeight: Kirigami.Units.gridUnit * 26
    visible: true
    title: i18n("Backup")
    color: Style.windowBackground

    WindowGlass { id: glass; window: win }
    readonly property alias windowGlass: glass

    // overview, restore, snapshots or setup
    property string page: "overview"
    readonly property alias pageLoader: pageLoader
    readonly property alias sidebar: sidebar
    readonly property bool narrow: width < Kirigami.Units.gridUnit * 42

    function openPage(p) {
        if (["overview", "restore", "snapshots", "setup"].indexOf(p) < 0) return;
        page = p;
        Settings.page = p;
    }

    Connections {
        target: Instance
        function onActivateRequested(p) {
            if (p) win.openPage(p);
            System.activate(win);
        }
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.openPage("overview") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.openPage("restore") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.openPage("snapshots") }
    Shortcut { sequences: [StandardKey.Preferences]; onActivated: win.openPage("setup") }
    Shortcut { sequences: [StandardKey.Close, StandardKey.Quit]; onActivated: win.close() }
    Shortcut { sequences: [StandardKey.Refresh]; onActivated: { Backups.refresh(); Snapper.refresh(); } }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        Item { implicitHeight: Kirigami.Units.smallSpacing }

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

            ContentSurface {
                Loader {
                    id: pageLoader
                    objectName: "pageLoader"
                    anchors.fill: parent
                    clip: true
                    sourceComponent: win.page === "restore" ? restorePage
                        : win.page === "snapshots" ? snapshotsPage
                        : win.page === "setup" ? setupPage : overviewPage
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

    Component { id: overviewPage; OverviewPage { onOpenPage: p => win.openPage(p) } }
    Component { id: restorePage; RestorePage {} }
    Component { id: snapshotsPage; SnapshotsPage {} }
    Component { id: setupPage; SetupPage {} }

    Component.onCompleted: {
        page = Settings.page;
        if (startPage !== "") openPage(startPage);
        // nothing set up yet: start with the setup
        if (!Settings.configured && startPage === "") page = "overview";
    }
}
