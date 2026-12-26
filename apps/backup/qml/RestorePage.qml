/*
    Restoring: the backups as a timeline on the left (newest on top, by
    day), the chosen backup like a folder on the right, with a search
    (this backup or all of them) and a preview of the chosen file. A file
    or folder goes back to its place or to another folder; a single file
    also has its older versions to choose from.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

Item {
    id: page
    objectName: "restorePage"

    // the chosen entry: Entry::toMap() (with snapshot)
    property var selected: null
    readonly property bool searching: Timeline.searchText !== ""
    readonly property var shown: searching ? Timeline.results : Timeline.entries
    property string message: ""
    property bool messageOk: true
    property string restoredWhere: ""
    readonly property alias restoreDialog: restoreDialog
    readonly property alias versionsDialog: versionsDialog
    readonly property alias timelineList: timelineList
    readonly property alias fileList: fileList
    readonly property alias searchField: searchField
    readonly property bool wide: width > Kirigami.Units.gridUnit * 34

    function snapshotTime(id) {
        for (const s of Backups.snapshots) if (s.id === id) return s.time;
        return null;
    }
    // a backup from the timeline: the same folder in it, if it has it
    function choose(id) {
        selected = null;
        if (Timeline.path !== "" && Timeline.snapshot !== "") Timeline.browse(id, Timeline.path);
        else Timeline.browseHome(id);
    }
    function open(entry) {
        if (entry.dir) {
            Timeline.clearSearch();
            searchField.text = "";
            selected = null;
            Timeline.browse(entry.snapshot, entry.path);
        } else {
            select(entry);
        }
    }
    function select(entry) {
        selected = entry;
        Timeline.preview(entry.snapshot, entry.path, entry.dir);
    }
    // to its place: ask first if something is there now
    function restoreHere(entry, snapshot) {
        const e = entry || selected;
        if (!e) return;
        const snap = snapshot || e.snapshot;
        if (Timeline.existsNow(e.path)) restoreDialog.ask(e, snap);
        else Timeline.restore(snap, e.path, "", "keep");
    }
    function restoreTo(folder, entry, snapshot) {
        const e = entry || selected;
        if (!e) return;
        Timeline.restore(snapshot || e.snapshot, e.path, folder, "keep");
    }

    Connections {
        target: Timeline
        function onRestored(ok, where, msg) {
            page.messageOk = ok;
            page.restoredWhere = where;
            page.message = ok ? i18n("Restored to %1", Format.pretty(where)) : msg;
        }
        function onBrowsed() {
            // the folder is not in that backup: its home folder instead
            if (Timeline.error !== "" && Timeline.snapshot !== "") Timeline.browseHome(Timeline.snapshot);
        }
    }
    Connections {
        target: Backups
        function onSnapshotsChanged() {
            if (Timeline.snapshot === "" && Backups.snapshots.length > 0)
                Timeline.browseHome(Backups.snapshots[Backups.snapshots.length - 1].id);
        }
    }
    Component.onCompleted: {
        if (Timeline.snapshot === "" && Backups.snapshots.length > 0)
            Timeline.browseHome(Backups.snapshots[Backups.snapshots.length - 1].id);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.gridUnit
        anchors.topMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        PageTitle {
            title: i18n("Restore")
            pinned: false
            Layout.fillWidth: true
            SearchField {
                id: searchField
                objectName: "search"
                visible: Backups.snapshots.length > 0
                placeholderText: allBackups.checked ? i18n("Search all backups") : i18n("Search this backup")
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                onTextChanged: searchDelay.restart()
                Timer {
                    id: searchDelay
                    interval: 400
                    onTriggered: searchField.text.trim() === "" ? Timeline.clearSearch() : Timeline.search(searchField.text, allBackups.checked)
                }
            }
            QQC2.CheckBox {
                id: allBackups
                objectName: "allBackups"
                visible: Backups.snapshots.length > 0
                text: i18n("All backups")
                onToggled: if (searchField.text.trim() !== "") Timeline.search(searchField.text, checked)
            }
        }

        Notice {
            objectName: "restoreNotice"
            visible: page.message !== ""
            type: page.messageOk ? "info" : "error"
            text: page.message
            actionText: page.messageOk && !System.test ? i18n("Show") : ""
            onAction: System.openFolder(page.restoredWhere.substring(0, page.restoredWhere.lastIndexOf("/")))
            Layout.fillWidth: true
        }

        EmptyState {
            objectName: "noBackups"
            visible: Backups.snapshots.length === 0
            iconName: "document-revert"
            title: !Settings.configured ? i18n("No backup set up") : !Backups.targetReady ? i18n("The backup is not reachable") : i18n("No backups yet")
            text: !Settings.configured ? i18n("Set up a backup first; its files can then be restored here.")
                : !Backups.targetReady ? (Settings.targetKind === "drive" ? i18n("Plug in the backup drive to see its backups.") : i18n("Connect to the backup target to see its backups."))
                : i18n("The first backup appears here when it is done.")
        }
        Item { Layout.fillHeight: true; visible: Backups.snapshots.length === 0 }

        RowLayout {
            visible: Backups.snapshots.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing

            // ---- the timeline ----
            Rectangle {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                Layout.fillHeight: true
                radius: Style.radius
                color: Style.card
                border.color: Style.cardBorder
                ListView {
                    id: timelineList
                    objectName: "timeline"
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    clip: true
                    // newest first, each with its day for the sections
                    model: Format.tick, Backups.snapshots.slice().reverse().map(s => Object.assign({ day: Format.day(s.time) }, s))
                    section.property: "day"
                    section.delegate: QQC2.Label {
                        required property string section
                        text: section
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        topPadding: Kirigami.Units.smallSpacing * 2
                        leftPadding: Kirigami.Units.largeSpacing
                        bottomPadding: Kirigami.Units.smallSpacing
                    }
                    delegate: QQC2.ItemDelegate {
                        required property var modelData
                        required property int index
                        objectName: "backup-" + index
                        width: ListView.view.width
                        highlighted: Timeline.snapshot === modelData.id
                        onClicked: page.choose(modelData.id)
                        contentItem: RowLayout {
                            spacing: Kirigami.Units.largeSpacing
                            Rectangle {
                                implicitWidth: Kirigami.Units.smallSpacing * 2
                                implicitHeight: implicitWidth
                                radius: width / 2
                                color: highlighted ? Style.accent : Style.subText
                            }
                            QQC2.Label {
                                text: Format.time(modelData.time)
                                font.weight: highlighted ? Font.DemiBold : Font.Normal
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                visible: modelData.added >= 0
                                text: i18nc("space a backup needed", "+%1", Format.size(modelData.added))
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                            }
                        }
                    }
                }
            }

            // ---- the chosen backup ----
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.ToolButton {
                        objectName: "up"
                        icon.name: "go-up"
                        enabled: !page.searching && Timeline.path !== "/" && Timeline.path !== ""
                        onClicked: { page.selected = null; Timeline.up(); }
                        QQC2.ToolTip.text: i18n("Up")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: i18n("Up")
                    }
                    QQC2.Label {
                        objectName: "where"
                        text: page.searching ? i18np("1 result for “%2”", "%1 results for “%2”", Timeline.results.length, Timeline.searchText)
                                             : Format.pretty(Timeline.path)
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: {
                            const t = page.snapshotTime(Timeline.snapshot);
                            return t ? i18n("Backup of %1", Format.date(t)) : "";
                        }
                        visible: !page.searching || !allBackups.checked
                        color: Style.subText
                    }
                    QQC2.BusyIndicator {
                        running: Timeline.busy
                        visible: running
                        implicitWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing * 2
                        implicitHeight: implicitWidth
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Kirigami.Units.largeSpacing

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Style.radius
                        color: Style.card
                        border.color: Style.cardBorder
                        ListView {
                            id: fileList
                            objectName: "files"
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing
                            clip: true
                            model: page.shown
                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                            delegate: FileRow {
                                required property var modelData
                                required property int index
                                objectName: "file-" + index
                                width: ListView.view.width
                                entry: modelData
                                showPlace: page.searching
                                backupTime: page.searching && allBackups.checked ? page.snapshotTime(modelData.snapshot) : null
                                highlighted: page.selected !== null && page.selected.path === modelData.path && page.selected.snapshot === modelData.snapshot
                                onClicked: page.select(modelData)
                                onDoubleClicked: page.open(modelData)
                            }
                        }
                        QQC2.Label {
                            anchors.centerIn: parent
                            visible: fileList.count === 0 && !Timeline.busy
                            text: page.searching ? i18n("Nothing found") : i18n("This folder is empty")
                            color: Style.subText
                        }
                    }

                    // ---- preview and actions ----
                    Rectangle {
                        objectName: "previewPane"
                        visible: page.selected !== null && page.wide
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        Layout.fillHeight: true
                        radius: Style.radius
                        color: Style.card
                        border.color: Style.cardBorder
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Image {
                                    objectName: "previewImage"
                                    anchors.fill: parent
                                    visible: Timeline.previewKind === "image" && Timeline.previewPath === (page.selected ? page.selected.path : "")
                                    source: visible ? Timeline.previewImage : ""
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize.width: width * 2
                                    asynchronous: true
                                }
                                QQC2.ScrollView {
                                    anchors.fill: parent
                                    visible: Timeline.previewKind === "text"
                                    QQC2.TextArea {
                                        objectName: "previewText"
                                        text: Timeline.previewText
                                        readOnly: true
                                        wrapMode: Text.Wrap
                                        font.family: "monospace"
                                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                                        background: null
                                    }
                                }
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    visible: Timeline.previewKind === "folder" || Timeline.previewKind === "none"
                                    width: Kirigami.Units.iconSizes.huge
                                    height: width
                                    source: page.selected && page.selected.dir ? "folder" : "text-x-generic"
                                }
                            }
                            QQC2.Label {
                                text: page.selected ? page.selected.name : ""
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                text: page.selected ? (page.selected.dir ? i18n("Folder") : Format.size(page.selected.size)) + " · " + i18n("changed %1", Format.date(page.selected.mtime)) : ""
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }

                // ---- actions for the chosen entry ----
                RowLayout {
                    Layout.fillWidth: true
                    visible: page.selected !== null
                    QQC2.Label {
                        text: page.selected ? Format.pretty(page.selected.path) : ""
                        color: Style.subText
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                    QQC2.Button {
                        objectName: "versions"
                        visible: page.selected !== null && !page.selected.dir
                        text: i18n("Older versions…")
                        icon.name: "view-history"
                        onClicked: versionsDialog.openFor(page.selected.path)
                    }
                    QQC2.Button {
                        objectName: "restoreTo"
                        text: i18n("Restore to…")
                        icon.name: "folder-open"
                        onClicked: folderDialog.open()
                    }
                    AccentButton {
                        objectName: "restore"
                        text: i18n("Restore")
                        icon.name: "document-revert"
                        onClicked: page.restoreHere()
                    }
                }
            }
        }
    }

    Dialogs.FolderDialog {
        id: folderDialog
        title: i18n("Restore to")
        currentFolder: "file://" + Format.home()
        onAccepted: page.restoreTo(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")))
    }

    RestoreDialog {
        id: restoreDialog
        objectName: "restoreDialog"
    }
    VersionsDialog {
        id: versionsDialog
        objectName: "versionsDialog"
        onRestoreVersion: (entry, mode) => Timeline.restore(entry.snapshot, entry.path, "", mode)
    }
}
