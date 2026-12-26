/*
    The storage window: the navigation on the left (overview, clean-up,
    snapshots, automatic), the page on the rounded surface beside it.
    See-through with Mica when the shared setting is on (WindowGlass).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 56
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 30
    minimumHeight: Kirigami.Units.gridUnit * 26
    visible: true
    title: i18n("Storage")
    color: Style.windowBackground

    WindowGlass { id: glass; window: win }
    readonly property alias windowGlass: glass

    // overview, cleanup, snapshots or automatic
    property string page: "overview"
    readonly property alias pageLoader: pageLoader
    readonly property alias sidebar: sidebar
    readonly property bool narrow: width < Kirigami.Units.gridUnit * 40

    function openPage(p) {
        if (["overview", "cleanup", "snapshots", "automatic"].indexOf(p) < 0) return;
        page = p;
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.openPage("overview") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.openPage("cleanup") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.openPage("snapshots") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.openPage("automatic") }
    Shortcut { sequences: [StandardKey.Refresh]; onActivated: { Storage.refresh(); Storage.scanAll(); } }
    Shortcut { sequences: [StandardKey.Close]; onActivated: win.close() }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: Qt.quit() }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: Kirigami.Units.smallSpacing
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
                sourceComponent: win.page === "cleanup" ? cleanupPage
                    : win.page === "snapshots" ? snapshotsPage
                    : win.page === "automatic" ? automaticPage : overviewPage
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

    Component { id: overviewPage; OverviewPage { onOpenPage: p => win.openPage(p) } }
    Component { id: cleanupPage; CleanupPage { onOpenPage: p => win.openPage(p) } }
    Component { id: snapshotsPage; SnapshotsPage {} }
    Component { id: automaticPage; AutomaticPage {} }

    // every clean-up says how it went, whichever page is open
    Toast { id: toast; objectName: "toast" }
    readonly property alias toast: toast
    Connections {
        target: Storage
        function onCleaned(id, ok, freed, count, message) {
            const cat = Storage.category(id);
            if (ok) toast.show(i18n("%1: %2 freed", cat.title, Storage.formatSize(freed)), "positive");
            else toast.show(message !== "" ? message : i18n("%1: not everything could be removed", cat.title), "negative");
        }
        function onLimitsChanged(config, ok, message) {
            toast.show(ok ? i18n("Timeline limits of %1 changed", config) : message, ok ? "positive" : "negative");
        }
        function onRulesDone(freed, done, errors) {
            toast.show(errors.length > 0 ? errors[0] : i18n("Automatic clean-up: %1 freed", Storage.formatSize(freed)), errors.length > 0 ? "negative" : "positive");
        }
    }

    Component.onCompleted: {
        if (startPage !== "") openPage(startPage);
        Storage.refresh();
        Storage.scanAll();
    }
}
