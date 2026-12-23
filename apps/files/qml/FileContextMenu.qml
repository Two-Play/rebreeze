/*
    Right-click menus: on files the frequent
    actions (cut, copy, rename, delete) as a row of symbols on top, then
    open, open with, and the rest; on the free space view, sorting, new
    and paste. Shown as real QMenus, like Dolphin's.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Files
import ReBreeze.Ui
import ReBreeze.Ui.Native

Item {
    id: menus
    objectName: "fileMenu"

    required property Item view
    required property Item tab
    readonly property var folder: tab.folder
    // the items the menu is for
    property var urls: []
    property var item: ({})
    property var apps: []
    readonly property bool single: urls.length === 1
    readonly property bool dir: single && item.isDir === true
    readonly property bool trash: folder.isTrash
    readonly property bool opened: qmenu.opened
    // for the tests: what the menu holds and where it was asked to open
    readonly property alias qmenu: qmenu
    function closeAll() {
        qmenu.close();
    }
    readonly property bool local: folder.url.toString().startsWith("file:")
    // all chosen items are archives (zip, 7z, tar, …)
    property bool archives: false
    // Ark's own entries; the app packs and unpacks itself
    readonly property var packing: ["compressfileitemaction", "extractfileitemaction"]

    // where the menu appears, in the view's coordinates (Wayland does not
    // tell the app where the pointer is, so it must be given)
    property point at
    function openFor(row, pos) {
        at = pos === undefined ? Qt.point(view.width / 2, view.height / 3) : pos;
        if (row >= 0) {
            urls = folder.selectedUrls();
            item = folder.get(row);
            const mimes = folder.selectedMimeTypes();
            apps = dir || trash ? [] : Files.appsFor(mimes);
            archives = mimes.length > 0 && mimes.every(m => Archives.isArchive(m));
            qmenu.popup(view, at.x, at.y, itemEntries());
        } else {
            urls = [];
            item = {};
            apps = [];
            archives = false;
            qmenu.popup(view, at.x, at.y, freeEntries());
        }
    }

    // a real QMenu like Dolphin's: placed by KWin at the pointer, it may
    // reach past the window
    NativeMenu {
        id: qmenu
        translucent: Style.blur
        onTriggered: id => menus.run(id)
    }

    // ---- what the menus hold --------------------------------------------------------

    function sep() { return { separator: true }; }
    function itemEntries() {
        const e = [];
        e.push({ iconRow: [
            { id: "cut", icon: "edit-cut", text: i18n("Cut"), enabled: !trash },
            { id: "copy", icon: "edit-copy", text: i18n("Copy") },
            { id: "rename", icon: "edit-rename", text: i18n("Rename"), enabled: !trash && (single || (folder.writable && !folder.isSearch)) },
            { id: "delete", icon: trash ? "edit-delete-shred" : "edit-delete", text: trash ? i18n("Delete permanently") : i18n("Move to trash"), label: i18n("Delete") }] });
        e.push(sep());
        if (!trash) e.push({ id: "open", text: i18n("Open"), icon: dir ? "folder-open" : "document-open", bold: true, shortcut: "Enter" });
        if (dir && !trash) {
            e.push({ id: "newTab", text: i18n("Open in new tab"), icon: "tab-new" });
            e.push({ id: "newWindow", text: i18n("Open in new window"), icon: "window-new" });
        }
        if (!dir && !trash) {
            const items = apps.map(a => ({ id: "app:" + a.id, text: a.name, icon: a.iconName }));
            if (items.length) items.push(sep());
            items.push({ id: "openWithDialog", text: i18n("Choose another app…") });
            e.push({ text: i18n("Open with"), icon: "system-run", items: items });
        }
        if (trash) e.push({ id: "restore", text: i18n("Restore"), icon: "edit-undo" });
        // split view: straight to the folder on the other side
        const other = tab.otherPane;
        if (!trash && other) {
            const there = !other.isHome && other.folder.writable && !other.folder.isSearch && other.url !== tab.url;
            e.push(sep());
            e.push({ id: "copyOther", text: i18n("Copy to the other side"), icon: "edit-copy", enabled: there });
            e.push({ id: "moveOther", text: i18n("Move to the other side"), icon: "edit-cut", enabled: there && folder.writable });
        }
        // archives: unpack them, or pack the selection
        if (!trash && archives) {
            e.push(sep());
            e.push({ id: "extractHere", text: i18n("Extract here"), icon: "archive-extract" });
            if (single) e.push({ id: "extractTo", text: i18n("Extract to \"%1\"", Archives.baseName(item.name) + "/"), icon: "archive-extract" });
        }
        if (!trash && local && !folder.isSearch && Archives.formats.length) {
            if (!archives) e.push(sep());
            e.push({ text: i18n("Compress to"), icon: "archive-insert",
                     items: Archives.formats.map(f => ({ id: "compress:" + f.format, text: f.text,
                                                         icon: f.format === "zip" ? "application-zip" : "package-x-generic" })) });
        }
        e.push(sep());
        if (dir && !trash) {
            e.push({ id: "pasteInto", text: i18n("Paste into folder"), icon: "edit-paste", enabled: Files.canPaste });
            if (!Places.isPinned(urls[0] || "")) e.push({ id: "pin", text: i18n("Pin to Quick access"), icon: "window-pin" });
        }
        e.push({ id: "copyPath", text: i18n("Copy path"), icon: "edit-copy-path" });
        if (dir && local) e.push({ id: "terminal", text: i18n("Open in terminal"), icon: "utilities-terminal" });
        if (!trash) e.push({ id: "selectAll", text: i18n("Select all"), icon: "edit-select-all", shortcut: "Ctrl+A" });
        // what other apps offer for these files: compress, send, …
        if (!trash) e.push({ fileActions: urls, exclude: packing });
        e.push(sep());
        e.push({ id: "properties", text: i18n("Properties"), icon: "document-properties", shortcut: "Alt+Enter" });
        return e;
    }
    function freeEntries() {
        const mode = (m, size, text, key) => ({ id: "mode:" + m + ":" + (size || 0), text: text, radio: "mode", shortcut: key || "",
                                                checked: Files.viewMode === m && (!size || Files.iconSize === size) });
        const sort = (k, text) => ({ id: "sort:" + k, text: text, radio: "sort", checked: Files.sortKey === k });
        // headings only exist in the details view
        const group = (k, text) => ({ id: "group:" + k, text: text, radio: "group", checked: Files.groupKey === k, enabled: Files.viewMode === "details" });
        return [
            { text: i18n("View"), icon: "view-list-icons", items: [
                mode("icons", 160, i18n("Large icons")), mode("icons", 96, i18n("Medium icons")), mode("icons", 64, i18n("Small icons")),
                mode("tiles", 0, i18n("Tiles"), "Ctrl+2"), mode("details", 0, i18n("Details"), "Ctrl+1"),
                sep(),
                { id: "hidden", text: i18n("Hidden files"), checkable: true, checked: Files.showHidden, shortcut: "Ctrl+H" },
                { id: "detailsPane", text: i18n("Details pane"), checkable: true, checked: Files.showDetailsPane, shortcut: "Alt+P" }] },
            { text: i18n("Sort by"), icon: "view-sort", items: [
                sort("name", i18n("Name")), sort("modified", i18n("Date modified")), sort("type", i18n("Type")), sort("size", i18n("Size")),
                sep(),
                { id: "ascending", text: i18n("Ascending"), radio: "order", checked: !Files.descending },
                { id: "descending", text: i18n("Descending"), radio: "order", checked: Files.descending }] },
            { text: i18n("Group by"), icon: "view-group", items: [
                group("", i18n("(None)")), group("name", i18n("Name")), group("modified", i18n("Date modified")),
                group("type", i18n("Type")), group("size", i18n("Size"))] },
            { id: "refresh", text: i18n("Refresh"), icon: "view-refresh", shortcut: "F5" },
            sep(),
            { id: "paste", text: i18n("Paste"), icon: "edit-paste", enabled: Files.canPaste && folder.writable, shortcut: "Ctrl+V" },
            { id: "undo", text: Files.canUndo ? Files.undoText : i18n("Undo"), icon: "edit-undo", enabled: Files.canUndo, shortcut: "Ctrl+Z" },
            sep(),
            { text: i18n("New"), icon: "list-add", enabled: folder.writable, items: [
                { id: "newFolder", text: i18n("Folder"), icon: "folder-new", shortcut: "Ctrl+Shift+N" },
                { id: "newText", text: i18n("Text document"), icon: "text-plain" }] },
            sep(),
        ].concat(local ? [{ id: "terminalHere", text: i18n("Open in terminal"), icon: "utilities-terminal" }] : []).concat([
            { id: "selectAll", text: i18n("Select all"), icon: "edit-select-all", enabled: folder.count > 0, shortcut: "Ctrl+A" },
            { fileActions: [folder.url], exclude: packing },
            sep(),
            { id: "folderProperties", text: i18n("Properties"), icon: "document-properties" }]);
    }

    // ---- what the entries do ----------------------------------------------------------

    function run(id) {
        if (id.startsWith("app:")) return Files.openWith(urls, id.substring(4));
        if (id.startsWith("mode:")) {
            const p = id.split(":");
            Files.viewMode = p[1];
            if (+p[2]) Files.iconSize = +p[2];
            return;
        }
        if (id.startsWith("sort:")) return Files.sortKey = id.substring(5);
        if (id.startsWith("group:")) return Files.groupKey = id.substring(6);
        if (id.startsWith("compress:")) return folder.expectNew(Archives.compress(urls, id.substring(9)), false);
        switch (id) {
        case "cut": return Files.cut(urls);
        case "copy": return Files.copy(urls);
        case "copyOther": return Files.drop(urls, tab.otherPane.folder.url, "copy");
        case "moveOther": return Files.drop(urls, tab.otherPane.folder.url, "move");
        case "rename": return view.startRename();
        case "delete": return trash ? Files.remove(urls) : Files.trash(urls);
        case "open": return view.activateSelection();
        case "newTab": return tab.openInNewTab(urls[0], false);
        case "newWindow": return Files.newWindow(urls[0]);
        case "openWithDialog": return Files.openWithDialog(urls);
        case "restore": return Files.restore(urls);
        // in search results the folder is the search: each archive goes next to itself
        case "extractHere": return urls.forEach(u => Archives.extract([u], folder.isSearch ? Files.parentUrl(u) : folder.url, false));
        case "extractTo": return urls.forEach(u => Archives.extract([u], folder.isSearch ? Files.parentUrl(u) : folder.url, true));
        case "pasteInto": return Files.paste(urls[0]);
        case "pin": return Places.addPlace(urls[0], item.name);
        case "copyPath": return Files.copyPath(urls);
        case "terminal": return Files.openTerminal(urls[0]);
        case "properties": return Files.properties(urls);
        case "ascending": return Files.descending = false;
        case "descending": return Files.descending = true;
        case "refresh": return tab.reload();
        case "hidden": return Files.showHidden = !Files.showHidden;
        case "detailsPane": return Files.showDetailsPane = !Files.showDetailsPane;
        case "paste": return Files.paste(folder.url);
        case "undo": return Files.undo();
        case "newFolder": return tab.newFolder();
        case "newText": return tab.newTextFile();
        case "terminalHere": return Files.openTerminal(folder.url);
        case "selectAll": return folder.selectAll();
        case "folderProperties": return Files.properties([folder.url]);
        }
    }
}
