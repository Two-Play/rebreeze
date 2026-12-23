/*
    Own page "Keyboard shortcuts" (replaces kcm_keys): the global
    shortcuts of apps and system parts, the common shortcuts of all apps
    (copy, paste, …), shortcuts that start an app or a command, and
    shortcut schemes. A search covers all of them; each group has a level
    of its own. Keys already used elsewhere are named and can be taken
    over, like in the KDE module. Talks to kglobalaccel and writes the
    common shortcuts to kdeglobals (DeskShortcuts).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

OwnPage {
    id: page
    area: "workspace"
    title: i18n("Keyboard shortcuts")

    property int tick: 0
    function refresh() { tick++; }
    readonly property var components: { page.tick; return DeskShortcuts.components(); }
    readonly property var all: { page.tick; return DeskShortcuts.actions(); }
    // id → component, with the number of actions and changed ones
    readonly property var byId: {
        const map = {};
        for (const c of components) map[c.id] = Object.assign({ count: 0, changed: 0 }, c);
        for (const a of all) {
            const c = map[a.component];
            if (!c) continue;
            c.count++;
            if (a.keys.join("\n") !== a.defaults.join("\n")) c.changed++;
        }
        return map;
    }
    readonly property var sections: [
        ["app", i18n("Apps")],
        ["command", i18n("Commands and scripts")],
        ["system", i18n("System")],
        ["common", i18n("Common shortcuts in all apps")]
    ]
    function inSection(type) {
        return Object.values(byId).filter(c => c.type === type && c.count > 0).sort((a, b) => a.name.localeCompare(b.name));
    }
    readonly property int changedCount: Object.values(byId).reduce((n, c) => n + c.changed, 0)

    property string component: ""
    readonly property var current: byId[component] || null
    property string query: ""
    trail: current && query === "" ? [current.name] : []
    function goToLevel(index) { if (index === 0) component = ""; }
    onComponentChanged: contentItem.contentY = 0

    readonly property var shown: {
        const q = query.trim().toLowerCase();
        if (q !== "") {
            return all.filter(a => {
                const c = byId[a.component];
                return a.name.toLowerCase().indexOf(q) >= 0 || (c && c.name.toLowerCase().indexOf(q) >= 0)
                    || a.keys.some(k => k.toLowerCase().indexOf(q) >= 0 || Sys.keyText(k).toLowerCase().indexOf(q) >= 0);
            }).sort((a, b) => a.name.localeCompare(b.name)).slice(0, 100);
        }
        return component === "" ? [] : all.filter(a => a.component === component).sort((a, b) => a.name.localeCompare(b.name));
    }

    // ---- Changing keys, with the check for keys used elsewhere -----------
    function apply(action, keys) {
        const added = keys.filter(k => action.keys.indexOf(k) < 0);
        for (const k of added) {
            const other = all.find(a => a !== action && a.keys.indexOf(k) >= 0
                                        && !(a.component === action.component && a.action === action.action));
            if (other) {
                conflict.action = action;
                conflict.keys = keys;
                conflict.key = k;
                conflict.other = other;
                conflict.open();
                return;
            }
        }
        if (!DeskShortcuts.setKeys(action.component, action.action, keys)) message = i18n("The shortcut could not be saved.");
        refresh();
    }
    // set keys without the check (tests, schemes)
    function set(action, keys) {
        DeskShortcuts.setKeys(action.component, action.action, keys);
        refresh();
    }
    // the shortcuts of "id" ("" = all) that differ from their defaults
    function changedActions(id) {
        return all.filter(a => (id === "" || a.component === id) && a.keys.join("\n") !== a.defaults.join("\n"));
    }
    // back to the defaults; a default key another action uses is not taken
    // from it: that action stays as it is and is counted in the message
    function resetComponent(id) {
        const todo = changedActions(id);
        let skipped = 0, failed = 0;
        for (const a of todo) {
            const clash = a.defaults.some(k => all.some(o => o !== a && o.keys.indexOf(k) >= 0 && todo.indexOf(o) < 0));
            if (clash) { skipped++; continue; }
            if (!DeskShortcuts.setKeys(a.component, a.action, a.defaults)) failed++;
        }
        refresh();
        message = failed > 0 ? i18np("%1 shortcut could not be saved.", "%1 shortcuts could not be saved.", failed)
                : skipped > 0 ? i18np("%1 shortcut was left as it is: its default keys are used by another action.", "%1 shortcuts were left as they are: their default keys are used by other actions.", skipped)
                : "";
    }
    function askReset() {
        groupAsk.count = changedActions(component).length;
        groupAsk.open();
    }
    ConfirmDialog {
        id: groupAsk
        property int count: 0
        title: i18n("Put the shortcuts back to their defaults?")
        text: i18np("%1 shortcut of this group is changed and goes back to its default.", "%1 shortcuts of this group are changed and go back to their defaults.", count)
        acceptText: i18n("Put back")
        acceptIcon: "edit-undo"
        onAccepted: page.resetComponent(page.component)
    }

    property string message: ""
    // for tests: the "keys already in use" dialog
    readonly property alias conflictDialog: conflict

    // ---- Overview ------------------------------------------------------------
    SearchField {
        id: search
        Layout.fillWidth: true
        placeholderText: i18n("Search for an action or keys")
        onTextChanged: page.query = text
    }
    Notice {
        visible: page.message !== ""
        text: page.message
        actionText: i18n("OK")
        onAction: page.message = ""
    }
    Notice {
        visible: page.components.length === 0
        type: "error"
        text: i18n("The shortcut service (kglobalaccel) does not answer, so the shortcuts cannot be shown.")
    }

    ColumnLayout {
        visible: page.query === "" && page.component === ""
        spacing: 4
        Layout.fillWidth: true

        Repeater {
            model: page.sections
            delegate: ColumnLayout {
                id: section
                required property var modelData
                readonly property var items: { page.byId; return page.inSection(modelData[0]); }
                visible: items.length > 0
                spacing: 4
                Layout.fillWidth: true
                SectionLabel { text: section.modelData[1] }
                Repeater {
                    model: section.items
                    delegate: SettingCard {
                        required property var modelData
                        iconName: modelData.icon
                        maskIcon: modelData.type === "common" || modelData.type === "command"
                        title: modelData.name
                        subtitle: {
                            const parts = [i18np("1 shortcut", "%1 shortcuts", modelData.count)];
                            if (modelData.changed > 0) parts.push(i18np("1 changed", "%1 changed", modelData.changed));
                            if (modelData.type === "command") parts.push(modelData.exec);
                            if (!modelData.active && modelData.type === "system") parts.push(i18n("Not running"));
                            return parts.join(" · ");
                        }
                        onClicked: page.component = modelData.id
                    }
                }
            }
        }

        SectionLabel { text: i18n("Add and share") }
        SettingCard {
            id: addCard
            iconName: "list-add"
            title: i18n("Add a shortcut")
            subtitle: i18n("That starts an app, a command or a script")
            onClicked: addMenu.popup(addCard, addCard.width, addCard.height, [
                { id: "app", text: i18n("App…"), icon: "applications-all" },
                { id: "command", text: i18n("Command or script…"), icon: "scriptnew" }
            ])
            NativeMenu {
                id: addMenu
                rightAligned: true
                onTriggered: id => id === "app" ? appPicker.open() : commandDialog.edit("")
            }
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Import a scheme")
            subtitle: i18n("A ready-made set of shortcuts, or one from a file")
            onClicked: importDialog.open()
        }
        SettingCard {
            iconName: "document-export"
            title: i18n("Export a scheme")
            subtitle: i18n("Save your shortcuts to a file")
            onClicked: exportDialog.open()
        }
        SettingCard {
            iconName: "edit-undo"
            title: i18n("Put all shortcuts back to their defaults")
            subtitle: page.changedCount > 0 ? i18np("1 shortcut is changed", "%1 shortcuts are changed", page.changedCount) : i18n("Nothing is changed")
            enabled: page.changedCount > 0
            onClicked: resetDialog.open()
        }
    }

    // ---- One group or the search results -----------------------------------
    ColumnLayout {
        visible: page.query !== "" || page.current !== null
        spacing: 4
        Layout.fillWidth: true

        SettingCard {
            visible: page.query === "" && page.current !== null && page.current.type === "command"
            iconName: "system-run"
            title: i18n("Command")
            subtitle: page.current ? page.current.exec : ""
            chevron: false
            QQC2.Button {
                text: i18n("Change")
                icon.name: "document-edit"
                onClicked: commandDialog.edit(page.component)
            }
        }
        QQC2.Label {
            visible: page.query !== "" && page.shown.length === 0
            text: i18n("No shortcut found.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.shown
            delegate: DeskShortcutRow {
                required property var modelData
                shortcut: modelData
                context: page.query !== "" && page.byId[modelData.component] ? page.byId[modelData.component].name : ""
                onKeysChosen: keys => page.apply(modelData, keys)
            }
        }

        SectionLabel {
            visible: page.query === "" && page.current !== null
            text: i18n("More")
        }
        SettingCard {
            visible: page.query === "" && page.current !== null && page.current.changed > 0
            iconName: "edit-undo"
            title: i18n("Put these shortcuts back to their defaults")
            onClicked: page.askReset()
        }
        SettingCard {
            // apps and commands added here, and parts that are gone
            visible: page.query === "" && page.current !== null
                     && (page.current.type === "app" || page.current.type === "command" || (page.current.type === "system" && !page.current.active))
            iconName: "edit-delete"
            title: page.current && page.current.type === "command" ? i18n("Remove this command") : i18n("Remove these shortcuts")
            subtitle: page.current && page.current.type === "system" ? i18n("This part is not running; its shortcuts are left over") : ""
            onClicked: removeDialog.open()
        }
    }

    // ---- Dialogs ---------------------------------------------------------------
    FormDialog {
        id: conflict
        property var action: null
        property var keys: []
        property string key: ""
        property var other: null
        title: i18n("Keys already in use")
        acceptText: i18n("Use them here")
        onAccepted: {
            if (!other || !action) return;
            DeskShortcuts.setKeys(other.component, other.action, other.keys.filter(k => k !== key));
            DeskShortcuts.setKeys(action.component, action.action, keys);
            page.refresh();
        }
        onRejected: page.refresh()
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: conflict.other ? i18n("%1 already does “%2” (%3). Take the keys away from it and use them for “%4”?",
                                        Sys.keyText(conflict.key), conflict.other.name,
                                        page.byId[conflict.other.component] ? page.byId[conflict.other.component].name : conflict.other.component,
                                        conflict.action.name) : ""
        }
    }

    DeskAppPicker {
        id: appPicker
        exclude: Object.values(page.byId).filter(c => c.type === "app").map(c => c.id)
        onPicked: app => {
            const id = DeskShortcuts.addApp(app.id);
            page.refresh();
            if (page.byId[id]) page.component = id;
            else page.message = i18n("%1 has no actions that can get a shortcut.", app.name);
        }
    }

    FormDialog {
        id: commandDialog
        property string component: ""
        function edit(id) {
            component = id;
            const c = page.byId[id];
            commandField.text = c ? c.exec : "";
            nameField.text = c ? c.name : "";
            open();
            commandField.forceActiveFocus();
        }
        title: component === "" ? i18n("Add a command") : i18n("Change the command")
        acceptText: component === "" ? i18n("Add") : i18n("Save")
        acceptEnabled: commandField.text.trim() !== ""
        onAccepted: {
            const name = nameField.text.trim() || DeskShortcuts.commandName(commandField.text);
            if (component === "") {
                const id = DeskShortcuts.addCommand(commandField.text.trim(), name);
                page.refresh();
                page.component = id;
            } else {
                DeskShortcuts.editCommand(component, commandField.text.trim(), name);
                page.refresh();
            }
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18n("Type a command or choose a script. Then give it keys.")
            color: Style.subText
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.TextField {
                id: commandField
                Layout.fillWidth: true
                placeholderText: i18n("Command")
                font.family: "monospace"
                Accessible.name: placeholderText
                onAccepted: if (commandDialog.acceptEnabled) commandDialog.accept()
            }
            QQC2.Button {
                text: i18n("Choose…")
                icon.name: "document-open"
                onClicked: scriptPicker.open()
            }
        }
        QQC2.TextField {
            id: nameField
            Layout.fillWidth: true
            placeholderText: i18n("Name")
            Accessible.name: placeholderText
            onAccepted: if (commandDialog.acceptEnabled) commandDialog.accept()
        }
    }
    FileDialog {
        id: scriptPicker
        title: i18n("Choose a script")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Scripts (*.sh *.bash *.zsh *.py *.pl)"), i18n("All files (*)")]
        onAccepted: {
            commandField.text = DeskShortcuts.quotedPath(selectedFile);
            if (nameField.text === "") nameField.text = DeskShortcuts.commandName(commandField.text).replace(/\.[^.]*$/, "");
        }
    }

    FormDialog {
        id: importDialog
        readonly property var schemes: DeskShortcuts.schemes()
        title: i18n("Import a scheme")
        acceptText: schemeBox.currentIndex === schemeBox.count - 1 ? i18n("Choose a file…") : i18n("Import")
        onAccepted: {
            if (schemeBox.currentIndex === schemeBox.count - 1) {
                schemeFile.fileMode = FileDialog.OpenFile;
                schemeFile.open();
            } else {
                page.importFrom(schemes[schemeBox.currentIndex].path);
            }
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18n("The shortcuts in the scheme replace yours right away. Shortcuts it does not mention stay as they are.")
            color: Style.subText
        }
        QQC2.ComboBox {
            id: schemeBox
            Layout.fillWidth: true
            model: importDialog.schemes.map(s => s.name).concat([i18n("From a file")])
            Accessible.name: i18n("Scheme")
            WheelGuard {}
        }
    }
    function importFrom(path) {
        const n = DeskShortcuts.importScheme(path);
        refresh();
        message = n < 0 ? i18n("The file could not be read.") : i18np("1 shortcut changed.", "%1 shortcuts changed.", n);
    }

    FormDialog {
        id: exportDialog
        property var chosen: ({})
        readonly property var groups: Object.values(page.byId).filter(c => c.count > 0).sort((a, b) => a.name.localeCompare(b.name))
        onAboutToShow: {
            const all = {};
            for (const c of groups) all[c.id] = true;
            chosen = all;
        }
        title: i18n("Export a scheme")
        acceptText: i18n("Save…")
        acceptEnabled: Object.keys(chosen).some(k => chosen[k])
        onAccepted: { schemeFile.fileMode = FileDialog.SaveFile; schemeFile.open(); }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18n("Which shortcuts go into the file:")
            color: Style.subText
        }
        QQC2.CheckBox {
            text: i18n("All")
            checked: exportDialog.groups.every(c => exportDialog.chosen[c.id])
            onToggled: {
                const all = {};
                for (const c of exportDialog.groups) all[c.id] = checked;
                exportDialog.chosen = all;
            }
        }
        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 14
            ListView {
                clip: true
                model: exportDialog.groups
                delegate: QQC2.CheckDelegate {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.name
                    icon.name: modelData.icon
                    checked: exportDialog.chosen[modelData.id] === true
                    onToggled: {
                        const c = Object.assign({}, exportDialog.chosen);
                        c[modelData.id] = checked;
                        exportDialog.chosen = c;
                    }
                }
            }
        }
    }
    FileDialog {
        id: schemeFile
        title: fileMode === FileDialog.SaveFile ? i18n("Export a scheme") : i18n("Import a scheme")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Shortcut schemes (*.kksrc)")]
        defaultSuffix: "kksrc"
        onAccepted: {
            if (fileMode === FileDialog.SaveFile) {
                const ok = DeskShortcuts.exportScheme(selectedFile, Object.keys(exportDialog.chosen).filter(k => exportDialog.chosen[k]));
                page.message = ok ? i18n("Saved to %1.", DeskShortcuts.localFile(selectedFile)) : i18n("The file could not be saved.");
            } else {
                page.importFrom(DeskShortcuts.localFile(selectedFile));
            }
        }
    }

    FormDialog {
        id: resetDialog
        title: i18n("Put all shortcuts back?")
        acceptText: i18n("Put back")
        destructive: true
        onAccepted: page.resetComponent("")
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18np("1 changed shortcut gets its default keys again.", "%1 changed shortcuts get their default keys again.", page.changedCount)
        }
    }
    FormDialog {
        id: removeDialog
        title: page.current ? i18n("Remove “%1”?", page.current.name) : ""
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: {
            const id = page.component;
            page.component = "";
            DeskShortcuts.removeComponent(id);
            page.refresh();
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: page.current && page.current.type === "command" ? i18n("The command and its keys are removed.")
                                                                  : i18n("All its shortcuts are removed. The app itself stays.")
        }
    }
}
