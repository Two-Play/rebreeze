/*
    The file picker ("Open file…", "Save as…") that apps get through the
    desktop portal (src/picker.cpp makes one per request). It is a tab of
    the file manager – address bar, search, places, the three views, a
    command bar with "New folder", sorting and view – and below it the bar
    of a dialog: the file name, the file type, the app's own choices and
    Open/Save and Cancel.

    Double-click (or Enter) opens a folder and picks a file. Saving over a
    file asks first; a name that is a folder goes into that folder.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: picker

    // ---- the request (set by PickerPortal) -------------------------------------
    // "open", "save" or "saveFiles" (a folder for several files)
    property string mode: "open"
    property bool multiple: false
    // folders instead of files (also for saveFiles)
    property bool directory: false
    property string acceptLabel: ""
    // [{ name, globs: ["*.png"], mimes: ["image/png"] }]
    property var filters: []
    property int filterIndex: -1
    // [{ id, label, options: [{ id, label }], selected }]; no options: a check box
    property var choices: []
    property url startFolder
    property string currentName: ""
    property var saveFiles: []
    // the app's window is known: the dialog sits on it, else it stays on top
    property bool hasParent: false

    // the answer: { accepted, urls: [string], choices: [{ id, value }], filter }
    signal finished(var result)

    readonly property bool saving: mode === "save"
    readonly property var currentFilter: filterIndex >= 0 && filterIndex < filters.length ? filters[filterIndex] : null
    property var choiceValues: ({})
    property bool done: false
    // the name field was typed into (else it follows the selection)
    property bool nameEdited: false
    readonly property alias tab: browser
    readonly property alias nameText: nameField.text

    width: Kirigami.Units.gridUnit * 54
    height: Kirigami.Units.gridUnit * 34
    minimumWidth: Kirigami.Units.gridUnit * 30
    minimumHeight: Kirigami.Units.gridUnit * 20
    visible: false
    flags: Qt.Dialog | (hasParent ? 0 : Qt.WindowStaysOnTopHint)
    color: Style.windowBackground
    WindowGlass { window: picker }

    // ---- answering --------------------------------------------------------------

    function finish(accepted, urls) {
        if (done) return;
        done = true;
        const chosen = [];
        for (const c of choices) {
            let value = choiceValues[c.id] !== undefined ? choiceValues[c.id] : c.selected;
            // an option the app named that does not exist: the box shows the first, so that is the answer
            if (c.options.length > 0 && !c.options.some(o => o.id === value)) value = c.options[0].id;
            chosen.push({ id: c.id, value: String(value) });
        }
        finished({ accepted: accepted, urls: (urls || []).map(u => u.toString()), choices: chosen, filter: filterIndex });
    }
    function cancel() { finish(false, []); }
    onClosing: cancel()

    readonly property bool canAccept: {
        if (mode === "saveFiles") return !browser.isHome || browser.folder.selectionCount > 0;
        if (nameField.text.trim() !== "" && (saving || nameEdited)) return true;
        if (saving) return false;
        if (directory) return !browser.isHome || browser.folder.selectionCount > 0;
        return browser.folder.selectionCount > 0 && !browser.isHome;
    }
    // a file picked from the search or the start page: its own folder
    property url pickedFolder
    // the folder new names go into
    readonly property url baseFolder: browser.isHome || browser.folder.isSearch
                                      ? (pickedFolder.toString() !== "" ? pickedFolder : Files.homeUrl) : browser.folder.url

    function selectedItems() {
        const out = [];
        if (browser.isHome) return out;
        const m = browser.folder;
        for (const r of m.selectedRows()) out.push(m.get(r));
        return out;
    }

    // the Open/Save button, Enter in the name field
    function accept() {
        const text = nameField.text.trim();
        if (mode === "saveFiles") return acceptSaveFiles();
        if (saving) return acceptSave(text);
        if (text !== "" && nameEdited) return acceptTyped(text);
        const items = selectedItems();
        if (!items.length) {
            if (directory && !browser.isHome) finish(true, [browser.folder.url]);
            return;
        }
        if (directory) {
            finish(true, items.filter(i => i.isDir).map(i => i.targetUrl));
            return;
        }
        // a folder among the selection: go into it
        if (items.length === 1 && items[0].isDir) {
            browser.navigate(items[0].targetUrl);
            return;
        }
        const files = items.filter(i => !i.isDir).map(i => i.targetUrl);
        if (files.length) finish(true, multiple ? files : [files[0]]);
    }
    // names typed in: "a.txt", "a.txt" "b.txt", a path, a folder to go to
    function acceptTyped(text) {
        const names = [];
        const quoted = text.match(/"[^"]+"/g);
        if (multiple && quoted && quoted.length) for (const q of quoted) names.push(q.substring(1, q.length - 1));
        else names.push(text);
        const urls = names.map(n => Files.urlFromText(n, baseFolder));
        if (urls.length === 1 && Files.exists(urls[0]) && Files.isFolder(urls[0])) {
            if (directory) finish(true, urls);
            else enterFolder(urls[0]);
            return;
        }
        const missing = urls.filter(u => !Files.exists(u));
        if (missing.length) {
            browser.showMessage(i18n("“%1” was not found.", Files.displayPath(missing[0])));
            return;
        }
        finish(true, urls);
    }
    function enterFolder(url) {
        browser.navigate(url);
        nameEdited = false;
        nameField.text = saving ? picker.currentName : "";
    }
    // the name with the extension of the chosen file type, if it has none
    function withExtension(name) {
        const ext = filterExtension(currentFilter);
        if (ext === "" || name.indexOf(".") > 0) return name;
        return name + ext;
    }
    // ".png" when the file type is just "*.png"
    function filterExtension(filter) {
        if (!filter || filter.globs.length < 1) return "";
        const m = /^\*(\.[A-Za-z0-9_+.-]+)$/.exec(filter.globs[0]);
        return m ? m[1] : "";
    }
    // does the name exist: on disk, or (other places) in the folder shown
    function taken(url, name, inShown) {
        if (Files.exists(url)) return true;
        return inShown !== false && !url.toString().startsWith("file:") && !browser.isHome && !browser.folder.isSearch && browser.folder.indexOfName(name) >= 0;
    }
    function acceptSave(text) {
        if (text === "") return;
        const typed = Files.urlFromText(text, baseFolder);
        if (Files.exists(typed) && Files.isFolder(typed)) {
            enterFolder(typed);
            return;
        }
        if (!browser.isHome && !browser.folder.isSearch && !browser.folder.writable) {
            browser.showMessage(i18n("This folder cannot be changed. Choose another one."));
            return;
        }
        const url = Files.urlFromText(withExtension(text), baseFolder);
        if (taken(url, Files.displayPath(url).split("/").pop())) {
            replaceDialog.urls = [url];
            replaceDialog.title = i18n("Replace “%1”?", Files.displayPath(url).split("/").pop());
            replaceDialog.text = i18n("A file with this name already exists in this folder. Replacing it overwrites its contents.");
            replaceDialog.open();
            return;
        }
        finish(true, [url]);
    }
    function acceptSaveFiles() {
        const items = selectedItems().filter(i => i.isDir);
        const folder = items.length === 1 ? items[0].targetUrl : baseFolder;
        const base = folder.toString().replace(/\/$/, "");
        // the names as they are saved (the portal cuts them the same way)
        const names = saveFiles.map(n => n.substring(n.lastIndexOf("/") + 1)).filter(n => n !== "" && n !== "." && n !== "..");
        const existing = names.filter(n => taken(base + "/" + encodeURIComponent(n), n, items.length !== 1));
        if (existing.length) {
            replaceDialog.urls = [folder];
            replaceDialog.title = i18np("Replace %1 file?", "Replace %1 files?", existing.length);
            replaceDialog.text = i18n("These already exist in the folder and are overwritten: %1", existing.join(", "));
            replaceDialog.open();
            return;
        }
        finish(true, [folder]);
    }

    // a file picked with double-click or Enter in the list
    function picked(urls) {
        if (mode === "saveFiles" || directory) return;
        if (saving) {
            pickedFolder = browser.isHome || browser.folder.isSearch ? Files.parentUrl(urls[0]) : "";
            nameEdited = true;
            nameField.text = Files.displayPath(urls[0]).split("/").pop();
            accept();
            return;
        }
        finish(true, multiple ? urls : [urls[0]]);
    }

    // the name field shows what is selected (while not typed into)
    Connections {
        target: browser.folder
        function onSelectionChanged() {
            const items = picker.selectedItems();
            if (picker.saving) {
                // a file clicked: its name, to save over it
                if (items.length === 1 && !items[0].isDir) {
                    picker.nameEdited = false;
                    nameField.text = items[0].name;
                    picker.pickedFolder = browser.folder.isSearch ? Files.parentUrl(items[0].targetUrl) : "";
                } else if (items.length === 0) {
                    picker.pickedFolder = "";
                }
                return;
            }
            if (picker.nameEdited && nameField.activeFocus) return;
            picker.nameEdited = false;
            const shown = items.filter(i => picker.directory ? i.isDir : !i.isDir).map(i => i.name);
            nameField.text = shown.length > 1 ? shown.map(n => "\"" + n + "\"").join(" ") : (shown[0] || "");
        }
    }

    // test helpers (tests/picker.sh drives the dialog with them)
    function selectNames(names) {
        const m = browser.folder;
        const rows = names.map(n => m.indexOfName(n)).filter(r => r >= 0);
        m.setSelected(rows, false);
        return m.selectionCount;
    }
    function shownNames() {
        const m = browser.folder, out = [];
        for (let i = 0; i < m.count; ++i) out.push(m.get(i).name);
        return out;
    }
    function typeName(text) {
        nameField.text = text;
        nameEdited = true;
    }

    // ---- keyboard -------------------------------------------------------------------
    Shortcut {
        sequence: "Escape"
        // Escape belongs to the address bar, the search and other text fields while
        // they are edited (the name field excepted: nothing to undo there)
        enabled: !replaceDialog.visible && !(browser.view && browser.view.renamingUrl !== "")
                 && !(picker.activeFocusItem && picker.activeFocusItem !== nameField.contentItem && picker.activeFocusItem !== nameField
                      && picker.activeFocusItem.cursorPosition !== undefined)
        onActivated: picker.cancel()
    }
    Shortcut {
        sequences: ["Alt+Left", StandardKey.Back]
        onActivated: browser.back()
    }
    Shortcut {
        sequences: ["Alt+Right", StandardKey.Forward]
        onActivated: browser.forward()
    }
    Shortcut {
        sequence: "Alt+Up"
        onActivated: browser.up()
    }
    Shortcut {
        sequences: [StandardKey.Refresh, "Ctrl+R"]
        onActivated: browser.reload()
    }
    Shortcut {
        sequences: ["Ctrl+L", "Alt+D", "F4"]
        onActivated: browser.editAddress()
    }
    Shortcut {
        sequences: [StandardKey.Find, "Ctrl+E", "F3"]
        onActivated: browser.focusSearch()
    }
    Shortcut {
        sequences: ["Ctrl+H", "Alt+."]
        onActivated: Files.showHidden = !Files.showHidden
    }
    Shortcut {
        sequence: "Ctrl+Shift+N"
        onActivated: browser.newFolder()
    }
    Shortcut {
        sequence: "Ctrl+1"
        onActivated: Files.viewMode = "details"
    }
    Shortcut {
        sequence: "Ctrl+2"
        onActivated: Files.viewMode = "tiles"
    }
    Shortcut {
        sequence: "Ctrl+3"
        onActivated: Files.viewMode = "icons"
    }

    // the properties of a file (right-click menu)
    Component {
        id: propertiesComponent
        PropertiesWindow {}
    }
    Connections {
        target: Files
        enabled: picker.active
        function onPropertiesRequested(urls) {
            const w = propertiesComponent.createObject(picker, { urls: urls, transientParent: picker });
            w.show();
            w.requestActivate();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        BrowserTab {
            id: browser
            Layout.fillWidth: true
            Layout.fillHeight: true
            picker: true
            active: true
            initialUrl: picker.startFolder.toString()
            nameFilters: picker.currentFilter ? picker.currentFilter.globs : []
            mimeFilters: picker.currentFilter ? picker.currentFilter.mimes : []
            foldersOnly: picker.directory
            singleSelection: !picker.multiple
            onPicked: urls => picker.picked(urls)
            // no tabs here: a place or folder "in a new tab" opens right here
            onOpenInNewTab: url => browser.navigate(url)
        }

        // ---- the dialog's bar ---------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: bar.implicitHeight + Kirigami.Units.gridUnit * 1.4
            color: Style.raised
            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: Style.separator
            }

            GridLayout {
                id: bar
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.gridUnit
                anchors.rightMargin: Kirigami.Units.gridUnit
                columns: 3
                columnSpacing: Kirigami.Units.smallSpacing * 2
                rowSpacing: Kirigami.Units.smallSpacing * 2

                QQC2.Label {
                    text: picker.mode === "saveFiles" ? i18n("Files:") : picker.directory ? i18n("Folder:") : i18n("File name:")
                    color: Style.text
                }
                QQC2.TextField {
                    id: nameField
                    objectName: "nameField"
                    Layout.fillWidth: true
                    Layout.columnSpan: filterBox.visible ? 1 : 2
                    readOnly: picker.mode === "saveFiles"
                    text: picker.mode === "saveFiles" ? picker.saveFiles.join(", ") : picker.saving ? picker.currentName : ""
                    placeholderText: picker.saving ? i18n("Name of the file") : ""
                    onTextEdited: picker.nameEdited = true
                    onAccepted: if (picker.canAccept) picker.accept()
                    Keys.onDownPressed: if (browser.view) browser.view.forceActiveFocus()
                    Accessible.name: i18n("File name")
                }
                QQC2.ComboBox {
                    id: filterBox
                    objectName: "filterBox"
                    visible: picker.filters.length > 0 && picker.mode !== "saveFiles" && !picker.directory
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                    model: picker.filters.map(f => f.name || f.globs.concat(f.mimes).join(", "))
                    currentIndex: picker.filterIndex
                    onActivated: i => picker.chooseFilter(i)
                    Accessible.name: i18n("File type")
                }

                // the app's own choices (encoding, "open read-only", …), then the buttons
                Flow {
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing * 3
                    Repeater {
                        model: picker.choices
                        delegate: RowLayout {
                            id: choice
                            required property var modelData
                            spacing: Kirigami.Units.smallSpacing
                            QQC2.Label {
                                visible: choice.modelData.options.length > 0
                                text: choice.modelData.label
                                color: Style.text
                            }
                            QQC2.ComboBox {
                                visible: choice.modelData.options.length > 0
                                model: choice.modelData.options.map(o => o.label)
                                currentIndex: Math.max(0, choice.modelData.options.findIndex(o => o.id === choice.modelData.selected))
                                onActivated: i => picker.setChoice(choice.modelData.id, choice.modelData.options[i].id)
                                Accessible.name: choice.modelData.label
                            }
                            QQC2.CheckBox {
                                visible: choice.modelData.options.length === 0
                                text: choice.modelData.label
                                checked: choice.modelData.selected === "true"
                                onToggled: picker.setChoice(choice.modelData.id, checked ? "true" : "false")
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: Kirigami.Units.smallSpacing * 2
                    QQC2.Button {
                        id: acceptButton
                        objectName: "acceptButton"
                        text: picker.acceptLabel !== "" ? picker.acceptLabel
                            : picker.saving ? i18n("Save")
                            : picker.mode === "saveFiles" ? i18n("Save here")
                            : picker.directory ? i18n("Select folder") : i18n("Open")
                        icon.name: picker.saving || picker.mode === "saveFiles" ? "document-save" : picker.directory ? "folder-open" : "document-open"
                        highlighted: true
                        enabled: picker.canAccept
                        onClicked: picker.accept()
                    }
                    QQC2.Button {
                        text: i18n("Cancel")
                        icon.name: "dialog-cancel"
                        onClicked: picker.cancel()
                    }
                }
            }
        }
    }

    function setChoice(id, value) {
        const v = Object.assign({}, choiceValues);
        v[id] = value;
        choiceValues = v;
    }
    // another file type: the list shows those files, a name being saved
    // gets its extension
    function chooseFilter(i) {
        const before = filterExtension(currentFilter);
        filterIndex = i;
        if (!saving) return;
        const after = filterExtension(currentFilter);
        const name = nameField.text;
        if (after === "") return;
        if (before !== "" && name.toLowerCase().endsWith(before.toLowerCase())) nameField.text = name.substring(0, name.length - before.length) + after;
        else if (name.lastIndexOf(".") > 0) nameField.text = name.substring(0, name.lastIndexOf(".")) + after;
    }

    ConfirmDialog {
        id: replaceDialog
        property var urls: []
        acceptText: i18n("Replace")
        acceptIcon: "document-replace"
        destructive: true
        onAccepted: picker.finish(true, urls)
    }

    Component.onCompleted: {
        if (saving) {
            // the name without its extension is ready to be typed over
            nameField.forceActiveFocus();
            const dot = currentName.lastIndexOf(".");
            nameField.select(0, dot > 0 ? dot : currentName.length);
        }
    }
    // opening: the list has the keyboard
    Connections {
        target: browser
        function onViewChanged() {
            if (!picker.saving && browser.view && !nameField.activeFocus) browser.view.forceActiveFocus();
        }
    }
}
