/*
    Command bar: New, then cut, copy, paste,
    rename and delete as symbols, sorting and view as menus, the rest
    behind "…". On the right the trash actions and the details pane.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui
import ReBreeze.Ui.Native

RowLayout {
    id: bar

    required property Item tab
    // in the file picker: a new folder, sorting and view; the rest (cut,
    // copy, delete, …) stays in the right-click menu
    property bool picker: false
    readonly property var folder: tab.folder
    readonly property bool inFolder: !tab.isHome
    readonly property bool hasSelection: inFolder && folder.selectionCount > 0
    readonly property bool canChange: hasSelection && !folder.isTrash
    // archives chosen (zip, 7z, tar, …), or the view is inside one
    readonly property bool archivesChosen: hasSelection && !folder.isTrash && folder.selectionCount > 0
                                           && folder.selectedMimeTypes().every(m => Archives.isArchive(m))
    readonly property bool insideArchive: tab.archive !== ""

    spacing: Kirigami.Units.smallSpacing

    function openMore() { menu.toggle(more, 0, more.height, moreEntries()); }

    // the dropdowns are real QMenus, like the right-click menu
    NativeMenu {
        id: menu
        translucent: Style.blur
        onTriggered: id => bar.run(id)
    }

    function sep() { return { separator: true }; }
    function newEntries() {
        return [
            { id: "newFolder", text: i18n("Folder"), icon: "folder-new", shortcut: "Ctrl+Shift+N" },
            { id: "newText", text: i18n("Text document"), icon: "text-plain" }];
    }
    function sortEntries() {
        const sort = (k, text) => ({ id: "sort:" + k, text: text, radio: "sort", checked: Files.sortKey === k });
        // headings only exist in the details view
        const group = (k, text) => ({ id: "group:" + k, text: text, radio: "group", checked: Files.groupKey === k, enabled: Files.viewMode === "details" });
        return [
            sort("name", i18n("Name")), sort("modified", i18n("Date modified")), sort("type", i18n("Type")), sort("size", i18n("Size")),
            sep(),
            { text: i18n("Group by"), icon: "view-group", items: [
                group("", i18n("(None)")), group("name", i18n("Name")), group("modified", i18n("Date modified")),
                group("type", i18n("Type")), group("size", i18n("Size"))] },
            sep(),
            { id: "ascending", text: i18n("Ascending"), radio: "order", checked: !Files.descending },
            { id: "descending", text: i18n("Descending"), radio: "order", checked: Files.descending }];
    }
    // half a window: what keys and the context menu offer too steps back
    readonly property bool narrow: tab.splitPane && width < Kirigami.Units.gridUnit * 30
    function viewEntries() {
        const mode = (m, size, text, icon, key) => ({ id: "mode:" + m + ":" + (size || 0), text: text, icon: icon, radio: "mode",
                                                      shortcut: key || "", checked: Files.viewMode === m && (!size || Files.iconSize === size) });
        const toggle = (id, text, icon, on, extra) => Object.assign({ id: id, text: text, icon: icon || "", checkable: true, checked: on }, extra || {});
        return [
            mode("icons", 256, i18n("Extra large icons"), "view-list-icons"), mode("icons", 160, i18n("Large icons"), "view-list-icons"),
            mode("icons", 96, i18n("Medium icons"), "view-list-icons"), mode("icons", 64, i18n("Small icons"), "view-list-icons"),
            mode("tiles", 0, i18n("Tiles"), "view-list-tree", "Ctrl+2"), mode("details", 0, i18n("Details"), "view-list-details", "Ctrl+1"),
            sep(),
            toggle("detailsPane", i18n("Details pane"), "view-split-left-right", Files.showDetailsPane, { shortcut: "Alt+P" }),
            toggle("hidden", i18n("Hidden items"), "view-hidden", Files.showHidden, { shortcut: "Ctrl+H" }),
            toggle("extensions", i18n("File name extensions"), "", Files.showExtensions),
            toggle("checkboxes", i18n("Item check boxes"), "", Files.checkboxes)]
            // the app's own settings do not belong in a file dialog
            .concat(picker ? [] : [sep(), toggle("titleBar", i18n("Tabs in the title bar"), "window", Files.ownTitleBar),
                                   toggle("restoreTabs", i18n("Reopen tabs on start"), "", Files.restoreTabs)])
            // two folders side by side; a dialog has no room for that
            .concat(picker ? [] : [toggle("split", i18n("Split view"), "", tab.splitPane,
                                          { shortcut: "Ctrl+Shift+S" })]);
    }
    function moreEntries() {
        return [
            { id: "undo", text: Files.canUndo ? Files.undoText : i18n("Undo"), icon: "edit-undo", enabled: Files.canUndo, shortcut: "Ctrl+Z" },
            { id: "operations", text: i18n("File operations…"), icon: "view-history" },
            sep(),
            { id: "selectAll", text: i18n("Select all"), icon: "edit-select-all", enabled: inFolder, shortcut: "Ctrl+A" },
            { id: "selectNone", text: i18n("Select none"), icon: "edit-select-none", enabled: hasSelection },
            { id: "invert", text: i18n("Invert selection"), icon: "edit-select-invert", enabled: inFolder },
            sep(),
            { id: "pin", text: i18n("Pin to Quick access"), icon: "window-pin",
              enabled: inFolder && !folder.isSearch && !Places.isPinned(folder.url) },
            { id: "terminal", text: i18n("Open in terminal"), icon: "utilities-terminal",
              enabled: inFolder && folder.url.toString().startsWith("file:") },
            { id: "newWindow", text: i18n("New window"), icon: "window-new", shortcut: "Ctrl+N" },
            sep(),
            { id: "properties", text: i18n("Properties"), icon: "document-properties", enabled: inFolder }];
    }
    function run(id) {
        if (id.startsWith("mode:")) {
            const p = id.split(":");
            Files.viewMode = p[1];
            if (+p[2]) Files.iconSize = +p[2];
            return;
        }
        if (id.startsWith("sort:")) return Files.sortKey = id.substring(5);
        if (id.startsWith("group:")) return Files.groupKey = id.substring(6);
        switch (id) {
        case "newFolder": return tab.newFolder();
        case "newText": return tab.newTextFile();
        case "ascending": return Files.descending = false;
        case "descending": return Files.descending = true;
        case "split": return tab.splitToggleRequested();
        case "detailsPane": return Files.showDetailsPane = !Files.showDetailsPane;
        case "hidden": return Files.showHidden = !Files.showHidden;
        case "extensions": return Files.showExtensions = !Files.showExtensions;
        case "checkboxes": return Files.checkboxes = !Files.checkboxes;
        // the window is shown anew with the other frame (Main.qml)
        case "titleBar": return Qt.callLater(() => Files.ownTitleBar = !Files.ownTitleBar);
        case "restoreTabs": return Files.restoreTabs = !Files.restoreTabs;
        case "undo": return Files.undo();
        case "operations": return tab.showOperations();
        case "selectAll": return folder.selectAll();
        case "selectNone": return folder.clearSelection();
        case "invert": return folder.invertSelection();
        case "pin": return Places.addPlace(folder.url, tab.title);
        case "terminal": return Files.openTerminal(folder.url);
        case "newWindow": return Files.newWindow(inFolder ? folder.url : Files.homeUrl);
        case "properties": return Files.properties(hasSelection ? folder.selectedUrls() : [folder.url]);
        }
    }

    BarButton {
        id: newButton
        visible: !bar.picker
        icon.name: "list-add"
        text: i18n("New")
        showText: !bar.narrow
        showArrow: true
        enabled: bar.inFolder && bar.folder.writable
        onClicked: menu.toggle(newButton, 0, newButton.height, bar.newEntries())
    }
    BarButton {
        visible: bar.picker
        icon.name: "folder-new"
        text: i18n("New folder")
        shortcutText: "Ctrl+Shift+N"
        showText: true
        enabled: bar.inFolder && bar.folder.writable
        onClicked: bar.tab.newFolder()
    }

    Separator {}

    BarButton {
        visible: !bar.picker && !bar.narrow
        icon.name: "edit-cut"
        text: i18n("Cut")
        shortcutText: "Ctrl+X"
        enabled: bar.canChange
        onClicked: Files.cut(bar.folder.selectedUrls())
    }
    BarButton {
        visible: !bar.picker && !bar.narrow
        icon.name: "edit-copy"
        text: i18n("Copy")
        shortcutText: "Ctrl+C"
        enabled: bar.hasSelection
        onClicked: Files.copy(bar.folder.selectedUrls())
    }
    BarButton {
        visible: !bar.picker && !bar.narrow
        icon.name: "edit-paste"
        text: i18n("Paste")
        shortcutText: "Ctrl+V"
        enabled: bar.inFolder && bar.folder.writable && Files.canPaste
        onClicked: Files.paste(bar.folder.url)
    }
    BarButton {
        visible: !bar.picker
        icon.name: "edit-rename"
        text: i18n("Rename")
        shortcutText: "F2"
        enabled: bar.canChange
        onClicked: if (bar.tab.view) bar.tab.view.startRename()
    }
    BarButton {
        visible: !bar.picker
        icon.name: bar.folder.isTrash ? "edit-delete-shred" : "edit-delete"
        text: bar.folder.isTrash ? i18n("Delete permanently") : i18n("Move to trash")
        shortcutText: i18nc("keyboard key", "Del")
        enabled: bar.hasSelection
        onClicked: bar.folder.isTrash ? Files.remove(bar.folder.selectedUrls()) : Files.trash(bar.folder.selectedUrls())
    }

    Separator { visible: !bar.picker }

    BarButton {
        id: sortButton
        icon.name: "view-sort"
        text: i18n("Sort")
        showText: bar.width > Kirigami.Units.gridUnit * 34
        showArrow: true
        enabled: bar.inFolder
        onClicked: menu.toggle(sortButton, 0, sortButton.height, bar.sortEntries())
    }

    BarButton {
        id: viewButton
        icon.name: Files.viewMode === "details" ? "view-list-details" : Files.viewMode === "tiles" ? "view-list-tree" : "view-list-icons"
        text: i18n("View")
        showText: bar.width > Kirigami.Units.gridUnit * 34
        showArrow: true
        onClicked: menu.toggle(viewButton, 0, viewButton.height, bar.viewEntries())
    }

    BarButton {
        id: more
        visible: !bar.picker
        icon.name: "overflow-menu"
        text: i18n("See more")
        shortcutText: "F10"
        onClicked: bar.openMore()
    }

    Item { Layout.fillWidth: true }

    // ---- archives ---------------------------------------------------------------
    BarButton {
        visible: !bar.picker && (bar.archivesChosen || bar.insideArchive)
        icon.name: "archive-extract"
        text: i18n("Extract all")
        showText: true
        onClicked: bar.insideArchive ? bar.tab.extractAll()
                                      : bar.folder.selectedUrls().forEach(u => Archives.extract([u], bar.folder.isSearch ? Files.parentUrl(u) : bar.folder.url, true))
    }

    // ---- trash ----------------------------------------------------------------
    BarButton {
        visible: bar.folder.isTrash && bar.inFolder
        icon.name: "edit-undo"
        text: bar.hasSelection ? i18n("Restore") : i18n("Restore all")
        showText: true
        enabled: bar.folder.count > 0
        onClicked: {
            if (!bar.hasSelection) bar.folder.selectAll();
            Files.restore(bar.folder.selectedUrls());
        }
    }
    BarButton {
        visible: bar.folder.isTrash && bar.inFolder
        icon.name: "trash-empty"
        text: i18n("Empty trash")
        showText: true
        enabled: bar.folder.count > 0
        onClicked: Files.emptyTrash()
    }

    BarButton {
        // a side of a split view has it on the right only, when there is room
        visible: bar.tab.detailsShown && !bar.narrow
        icon.name: "view-split-left-right"
        text: i18n("Details")
        shortcutText: "Alt+P"
        showText: bar.width > Kirigami.Units.gridUnit * 40
        checked: Files.showDetailsPane
        onClicked: Files.showDetailsPane = !Files.showDetailsPane
    }

    component Separator: Rectangle {
        implicitWidth: 1
        implicitHeight: Look.barHeight * 0.55
        color: Style.separator
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.rightMargin: Kirigami.Units.smallSpacing
    }
}
