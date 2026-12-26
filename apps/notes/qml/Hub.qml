/*
    The overview of all notes: search, a colour filter, the notes as
    cards (pinned ones first), the archive and the recently deleted notes.
    A click on a card puts the note on the desktop and in front. "Show
    all" and "Hide all" for the notes on the desktop; import and export,
    the settings.

    Closing it leaves the notes on the desktop.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtCore
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Notes
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native
import "colors.js" as Colors

QQC2.ApplicationWindow {
    id: hub

    property var app

    width: Kirigami.Units.gridUnit * 52
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 26
    minimumHeight: Kirigami.Units.gridUnit * 20
    visible: false
    title: i18n("Notes")
    color: Style.windowBackground

    WindowGlass { id: glass; window: hub }
    readonly property alias windowGlass: glass

    // notes, archive or trash
    property string view: ["notes", "archive", "trash"].indexOf(Settings.view) >= 0 ? Settings.view : "notes"
    readonly property alias filter: filter
    readonly property alias grid: grid
    readonly property alias searchField: search
    readonly property alias menu: menu
    readonly property alias settingsDialog: settingsDialog
    readonly property alias undoBar: undoBar
    property string lastDeleted: ""

    function bringUp() {
        if (!visible) show();
        Desktop.activate(hub);
    }
    function openView(v) {
        view = v;
        Settings.view = v;
    }
    function exportNote(id) {
        exportDialog.noteId = id;
        const t = Notes.title(id).replace(/[\/\\:*?\x22<>|]+/g, " ").trim();
        exportDialog.selectedFile = exportDialog.currentFolder + "/" + (t !== "" ? t : i18n("Note")) + ".md";
        bringUp();
        exportDialog.open();
    }
    function deleteNote(id) {
        Notes.remove(id);
        lastDeleted = id;
        undoBar.show(i18n("Note deleted"));
    }
    function when(ms) {
        if (!ms) return "";
        const d = new Date(ms), now = new Date();
        const day = 86400000;
        const start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        if (ms >= start) return i18n("Today, %1", Qt.formatTime(d, Qt.locale().timeFormat(Locale.ShortFormat)));
        if (ms >= start - day) return i18n("Yesterday, %1", Qt.formatTime(d, Qt.locale().timeFormat(Locale.ShortFormat)));
        return Qt.formatDate(d, Qt.locale().dateFormat(Locale.ShortFormat));
    }

    onClosing: close => {
        close.accepted = false;
        hub.hide();
        Qt.callLater(app.maybeQuit);
    }

    Shortcut { sequences: [StandardKey.New]; onActivated: hub.app.newNote("") }
    Shortcut { sequences: [StandardKey.Find]; onActivated: search.forceActiveFocus() }
    Shortcut { sequences: [StandardKey.Close]; onActivated: hub.close() }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: Qt.quit() }

    NoteFilter {
        id: filter
        store: Notes
        mode: hub.view
        search: search.text
        color: colorFilter.current
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- the head ------------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                source: "knotes"
                fallback: "view-pim-notes"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            QQC2.Label {
                text: i18n("Notes")
                font.pointSize: Style.titleSize * 0.8
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            SearchField {
                id: search
                objectName: "search"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                placeholderText: i18n("Search notes")
            }
            AccentButton {
                objectName: "newNote"
                text: i18n("New note")
                icon.name: "list-add"
                onClicked: hub.app.newNote("")
            }
            QQC2.ToolButton {
                id: menuButton
                objectName: "hubMenu"
                icon.name: "overflow-menu"
                Accessible.name: i18n("More")
                QQC2.ToolTip.text: i18n("More")
                QQC2.ToolTip.visible: hovered
                onClicked: menu.toggle(menuButton, menuButton.width, menuButton.height, hub.menuEntries())
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            PillTabs {
                id: tabs
                objectName: "tabs"
                model: [
                    { value: "notes", text: i18n("Notes") },
                    { value: "archive", text: i18n("Archive") },
                    { value: "trash", text: Notes.trashCount > 0 ? i18n("Recently deleted (%1)", Notes.trashCount) : i18n("Recently deleted") }
                ]
                value: hub.view
                onPicked: v => hub.openView(v)
            }
            // one colour, or all
            Row {
                id: colorFilter
                objectName: "colorFilter"
                property string current: ""
                spacing: 2
                Repeater {
                    model: [""].concat(Colors.names)
                    delegate: QQC2.AbstractButton {
                        id: dot
                        required property string modelData
                        objectName: "filter-" + (modelData === "" ? "all" : modelData)
                        width: Kirigami.Units.gridUnit * 1.3
                        height: width
                        hoverEnabled: true
                        Accessible.name: modelData === "" ? i18n("All colours") : i18n("Only %1 notes", hub.colorLabel(modelData))
                        QQC2.ToolTip.text: Accessible.name
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                        onClicked: colorFilter.current = (colorFilter.current === modelData && modelData !== "") ? "" : modelData
                        background: Rectangle {
                            radius: width / 2
                            color: colorFilter.current === dot.modelData ? Style.selected : dot.hovered ? Style.navHover : "transparent"
                            border.color: colorFilter.current === dot.modelData ? Style.selectedBorder : "transparent"
                        }
                        contentItem: Item {
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.55
                                height: width
                                radius: width / 2
                                visible: dot.modelData !== ""
                                color: dot.modelData !== "" ? Colors.dot(dot.modelData) : "transparent"
                                border.color: Qt.rgba(0, 0, 0, 0.2)
                            }
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                visible: dot.modelData === ""
                                width: Kirigami.Units.iconSizes.small
                                height: width
                                source: "color-management"
                                fallback: "colors-chromatic"
                            }
                        }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            QQC2.ToolButton {
                objectName: "showAll"
                text: i18n("Show all")
                icon.name: "view-visible"
                display: hub.width > Kirigami.Units.gridUnit * 44 ? QQC2.AbstractButton.TextBesideIcon : QQC2.AbstractButton.IconOnly
                enabled: Notes.count > Notes.openCount
                QQC2.ToolTip.text: i18n("Show all notes on the desktop")
                QQC2.ToolTip.visible: hovered
                onClicked: Notes.showAll()
            }
            QQC2.ToolButton {
                objectName: "hideAll"
                text: i18n("Hide all")
                icon.name: "view-hidden"
                display: hub.width > Kirigami.Units.gridUnit * 44 ? QQC2.AbstractButton.TextBesideIcon : QQC2.AbstractButton.IconOnly
                enabled: Notes.openCount > 0
                QQC2.ToolTip.text: i18n("Take all notes off the desktop")
                QQC2.ToolTip.visible: hovered
                onClicked: Notes.hideAll()
            }
        }

        // ---- the notes -----------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Style.surfaceBackground
            radius: Style.radiusLarge
            border.color: Style.cardBorder
            Layout.rightMargin: -radius
            Layout.bottomMargin: -radius
            topRightRadius: 0

            ColumnLayout {
                anchors.fill: parent
                anchors.rightMargin: parent.radius
                anchors.bottomMargin: parent.radius
                spacing: 0

                Notice {
                    objectName: "trashNotice"
                    visible: hub.view === "trash" && Notes.trashCount > 0
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.gridUnit
                    Layout.bottomMargin: 0
                    title: i18n("Deleted notes are kept for 30 days")
                    text: i18n("Then they are removed for good, with their pictures.")
                    actionText: i18n("Delete all now")
                    onAction: emptyAsk.open()
                }

                GridView {
                    id: grid
                    objectName: "grid"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: filter
                    readonly property int columns: Math.max(1, Math.floor((width - leftMargin - rightMargin) / (Kirigami.Units.gridUnit * 13)))
                    leftMargin: Kirigami.Units.gridUnit
                    rightMargin: Kirigami.Units.gridUnit
                    topMargin: Kirigami.Units.gridUnit
                    bottomMargin: Kirigami.Units.gridUnit
                    cellWidth: Math.floor((width - leftMargin - rightMargin) / columns)
                    cellHeight: Kirigami.Units.gridUnit * 11
                    boundsBehavior: Flickable.StopAtBounds
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                    delegate: NoteCard {
                        overview: hub
                        mode: hub.view
                        width: grid.cellWidth
                        height: grid.cellHeight
                    }
                }
            }

            EmptyState {
                objectName: "emptyState"
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 4
                visible: filter.count === 0
                iconName: hub.view === "trash" ? "edit-delete" : hub.view === "archive" ? "archive-insert" : search.text !== "" ? "search" : "view-pim-notes"
                title: search.text !== "" || colorFilter.current !== "" ? i18n("No notes found")
                    : hub.view === "trash" ? i18n("Nothing deleted lately")
                    : hub.view === "archive" ? i18n("The archive is empty")
                    : i18n("No notes yet")
                text: search.text !== "" || colorFilter.current !== "" ? i18n("Try other words or another colour.")
                    : hub.view === "trash" ? i18n("Deleted notes stay here for 30 days.")
                    : hub.view === "archive" ? i18n("Archived notes leave the desktop and wait here.")
                    : i18n("A note is a small window on the desktop. Start one here or with Ctrl+N.")
                QQC2.Button {
                    visible: hub.view === "notes" && search.text === "" && colorFilter.current === ""
                    text: i18n("New note")
                    icon.name: "list-add"
                    onClicked: hub.app.newNote("")
                }
            }
        }
    }

    // ---- undo after deleting ----------------------------------------------------------------
    Rectangle {
        id: undoBar
        objectName: "undoBar"
        property string message
        function show(m) {
            message = m;
            visible = true;
            undoTimer.restart();
        }
        visible: false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.gridUnit
        width: undoRow.implicitWidth + Kirigami.Units.gridUnit * 1.5
        height: undoRow.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: Style.radius + 2
        color: Style.raisedSolid
        border.color: Style.cardBorder
        RowLayout {
            id: undoRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label { text: undoBar.message; textFormat: Text.PlainText }
            QQC2.Button {
                objectName: "undoDelete"
                text: i18n("Undo")
                icon.name: "edit-undo"
                onClicked: {
                    Notes.restore(hub.lastDeleted);
                    undoBar.visible = false;
                }
            }
        }
        Timer {
            id: undoTimer
            interval: 8000
            onTriggered: undoBar.visible = false
        }
    }

    // ---- menus and dialogs ----------------------------------------------------------------------
    function colorLabel(c) {
        switch (c) {
        case "yellow": return i18n("Yellow");
        case "orange": return i18n("Orange");
        case "pink": return i18n("Pink");
        case "purple": return i18n("Purple");
        case "blue": return i18n("Blue");
        case "teal": return i18n("Teal");
        case "green": return i18n("Green");
        default: return i18n("Grey");
        }
    }
    function menuEntries() {
        const e = [
            { id: "showAll", text: i18n("Show all notes"), icon: "view-visible", enabled: Notes.count > Notes.openCount },
            { id: "hideAll", text: i18n("Hide all notes"), icon: "view-hidden", enabled: Notes.openCount > 0 },
            { separator: true },
            { id: "import", text: i18n("Import a note…"), icon: "document-import" }
        ];
        if (Notes.knotesAvailable) e.push({ id: "knotes", text: i18n("Import from the earlier notes app"), icon: "knotes" });
        e.push({ id: "folder", text: i18n("Open the notes folder"), icon: "folder-open" });
        e.push({ separator: true });
        e.push({ id: "settings", text: i18n("Settings…"), icon: "configure" });
        return e;
    }
    Native.NativeMenu {
        id: menu
        rightAligned: true
        onTriggered: key => {
            if (key === "showAll") Notes.showAll();
            else if (key === "hideAll") Notes.hideAll();
            else if (key === "import") importDialog.open();
            else if (key === "knotes") {
                const n = Notes.importKNotes();
                importedAsk.text = n > 0 ? i18np("One note was imported. It is in the overview.", "%1 notes were imported. They are in the overview.", n)
                                         : i18n("There were no notes left to import.");
                importedAsk.open();
            }
            else if (key === "folder") Qt.openUrlExternally(Notes.folderUrl);
            else if (key === "settings") settingsDialog.open();
        }
    }

    ConfirmDialog {
        id: emptyAsk
        title: i18n("Delete all deleted notes now?")
        text: i18np("One note is removed for good. This cannot be undone.", "%1 notes are removed for good. This cannot be undone.", Notes.trashCount)
        acceptText: i18n("Delete for good")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: Notes.emptyTrash()
    }
    ConfirmDialog {
        id: importedAsk
        title: i18n("Import")
        cancelVisible: false
    }
    ConfirmDialog {
        id: purgeAsk
        property string noteId
        title: i18n("Delete this note for good?")
        text: i18n("It cannot be brought back.")
        acceptText: i18n("Delete for good")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: Notes.purge(noteId)
    }
    function askPurge(id) {
        purgeAsk.noteId = id;
        purgeAsk.open();
    }

    SettingsDialog {
        id: settingsDialog
        hub: hub
    }

    FileDialog {
        id: exportDialog
        property string noteId
        title: i18n("Export note")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "md"
        currentFolder: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
        nameFilters: [i18n("Markdown (*.md)")]
        onAccepted: Notes.exportNote(noteId, selectedFile)
    }
    FileDialog {
        id: importDialog
        title: i18n("Import notes")
        fileMode: FileDialog.OpenFiles
        nameFilters: [i18n("Notes (*.md *.markdown *.txt)")]
        onAccepted: {
            for (const f of selectedFiles) Notes.importFile(f);
            hub.openView("notes");
        }
    }
}
