/*
    Own page "Font management" (replaces KDE's font installer module):
    the installed fonts, personal and system-wide, with a preview in each
    font, a search and groups; install font files, remove, enable and
    disable fonts and move them between the personal and the system
    folder. Every change goes through KDE's font installer service
    (org.kde.fontinst), like in the KDE module; changes to system fonts
    ask for the administrator password there. One family's styles are a
    level of their own, the groups another one. Like kfontinst, it also
    finds fonts installed twice, exports fonts as an archive, makes a
    sample sheet (PDF, to print) and opens KDE's "Get new fonts" window.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Font management")

    // "" = the list, "family" = one family, "groups" = the groups,
    // "duplicates" = fonts installed twice
    property string level: ""
    property var family: null   // {name, system} on the level "family"
    trail: level === "family" && family ? [family.name] : level === "groups" ? [i18n("Groups")]
         : level === "duplicates" ? [i18n("Fonts installed twice")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    Component.onCompleted: LookFonts.reload()

    // ---- data ---------------------------------------------------------
    readonly property var fonts: LookFonts.fonts
    property int groupRevision: 0
    readonly property var groups: { groupRevision; return LookFonts.groups(); }
    function saveGroups(list) { LookFonts.saveGroups(list); groupRevision++; }
    function inGroup(group, name) { return group.families.indexOf(name) >= 0; }

    // "all", "personal", "system", "disabled", "ungrouped" or "group:<name>"
    property string show: "all"
    property string query: ""
    readonly property var filtered: {
        const q = query.toLowerCase();
        const grp = show.startsWith("group:") ? groups.find(g => "group:" + g.name === show) : null;
        return fonts.filter(f => {
            if (q !== "" && f.name.toLowerCase().indexOf(q) < 0
                && !f.styles.some(s => s.foundry.toLowerCase().indexOf(q) >= 0)) return false;
            switch (show) {
            case "personal": return !f.system;
            case "system": return f.system;
            case "disabled": return f.enabled < 2;
            case "ungrouped": return !groups.some(g => page.inGroup(g, f.name));
            default: return grp ? page.inGroup(grp, f.name) : true;
            }
        });
    }
    property int shown: 60
    onFilteredChanged: shown = 60

    // the family on the level "family", fresh after every reload
    readonly property var current: family ? fonts.find(f => f.name === family.name && f.system === family.system) || null : null

    readonly property string previewText: {
        Sys.revision;
        return String(Sys.read("rebreezesettingsrc", "FontManagement", "PreviewText", "")) || i18n("The quick brown fox jumps over the lazy dog");
    }

    // the last answer of the font installer
    property string message: ""
    property bool messageError: false
    Connections {
        target: LookFonts
        function onFinished(status, text) {
            if (status !== 0) { page.message = text; page.messageError = true; }
        }
    }

    // the dialogs (popups are not children of the page; tests reach them here)
    readonly property var dialogs: ({ install: installDialog, remove: removeDialog, group: groupDialog, save: saveDialog })

    // ---- duplicates, export, sample sheet ------------------------------
    property var dupes: []
    property bool scanned: false
    function scan() { dupes = LookFonts.duplicates(); scanned = true; }
    function trashDuplicate(path) {
        if (LookFonts.trashFontFile(path)) {
            dupes = dupes.map(d => Object.assign({}, d, { files: d.files.filter(f => f.path !== path) }))
                         .filter(d => d.files.length > 1);
            page.message = i18n("The file was moved to the trash."); page.messageError = false;
        }
    }
    // the files and the sheet entries of some families
    function filesOf(list) { return list.reduce((a, f) => a.concat(f.styles.reduce((b, s) => b.concat(s.files), [])), []); }
    function sheetOf(list) { return list.map(f => ({ family: f.name, styles: f.styles.map(s => ({ name: s.name, weight: s.weight, italic: s.italic })) })); }
    // what = "export" or "sheet"; list = families
    function save(what, list, name) { saveDialog.what = what; saveDialog.list = list; saveDialog.selectedFile = Nav.fileUrl(Sys.homePath()) + "/" + name + (what === "export" ? ".tar.gz" : ".pdf"); saveDialog.open(); }
    function saveTo(what, list, file) {
        const err = what === "export" ? LookFonts.exportFonts(filesOf(list), file) : LookFonts.sampleSheet(sheetOf(list), page.previewText, file);
        page.messageError = err !== "";
        page.message = err !== "" ? err : what === "export" ? i18n("The fonts were exported.") : i18n("The sample sheet was saved; open it to print it.");
        return err;
    }

    // the sample sheet straight to a printer (the print dialog first)
    function printSheet(list) {
        const err = LookFonts.printSamples(sheetOf(list), page.previewText);
        if (err === "cancelled") return err;
        page.messageError = err !== "";
        page.message = err !== "" ? err : i18n("The sample sheet was sent to the printer.");
        return err;
    }

    function stateText(f) {
        const where = f.system ? i18n("System") : i18n("Personal");
        const n = i18np("%1 style", "%1 styles", f.styles.length);
        return f.enabled === 0 ? i18n("%1 · %2 · disabled", n, where)
             : f.enabled === 1 ? i18n("%1 · %2 · partly disabled", n, where)
             : i18n("%1 · %2", n, where);
    }
    // the family to draw a style with: the installed one, or (disabled
    // fonts are hidden from the system) its file loaded for the preview
    function drawFamily(f, style) {
        if (style.enabled) return f.name;
        const loaded = style.files.length > 0 ? LookFonts.previewFamily(style.files[0]) : "";
        return loaded !== "" ? loaded : f.name;
    }

    // ---- common ------------------------------------------------------------
    Notice {
        Layout.fillWidth: true
        visible: LookFonts.pending > 0
        text: i18n("Changing fonts …")
    }
    Notice {
        objectName: "message"
        Layout.fillWidth: true
        visible: page.message !== "" && LookFonts.pending === 0
        type: page.messageError ? "error" : "positive"
        text: page.message
        actionText: i18n("Close")
        onAction: page.message = ""
    }

    // ---- Level: the list ----------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            SearchField {
                objectName: "fontSearch"
                placeholderText: i18n("Search fonts")
                Layout.fillWidth: true
                onTextChanged: page.query = text
            }
            QQC2.ComboBox {
                objectName: "fontShow"
                wheelEnabled: false
                Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                textRole: "text"
                valueRole: "value"
                model: [
                    { value: "all", text: i18n("All fonts") },
                    { value: "personal", text: i18n("Personal fonts") },
                    { value: "system", text: i18n("System fonts") },
                    { value: "disabled", text: i18n("Disabled fonts") },
                    { value: "ungrouped", text: i18n("Not in a group") }
                ].concat(page.groups.map(g => ({ value: "group:" + g.name, text: g.name })))
                currentIndex: Math.max(0, model.findIndex(m => m.value === page.show))
                onActivated: index => page.show = model[index].value
                Accessible.name: i18n("Show")
            }
            AccentButton {
                text: i18n("Install…")
                icon.name: "list-add"
                onClicked: picker.open()
            }
        }
        TextCard {
            objectName: "previewText"
            iconName: "draw-text"
            title: i18n("Preview text")
            placeholder: i18n("The quick brown fox jumps over the lazy dog")
            text: String(Sys.read("rebreezesettingsrc", "FontManagement", "PreviewText", ""))
            onAccepted: t => {
                if (t === "") Sys.reset("rebreezesettingsrc", "FontManagement", "PreviewText");
                else Sys.write("rebreezesettingsrc", "FontManagement", "PreviewText", t);
            }
        }
        SettingCard {
            objectName: "groupsEntry"
            iconName: "folder"
            title: i18n("Groups")
            subtitle: page.groups.length === 0 ? i18n("Sort fonts into groups of your own")
                                               : i18np("%1 group", "%1 groups", page.groups.length)
            onClicked: page.level = "groups"
        }
        SettingCard {
            objectName: "duplicatesEntry"
            iconName: "edit-copy"
            title: i18n("Fonts installed twice")
            subtitle: i18n("Find fonts that are installed in more than one file")
            onClicked: { page.level = "duplicates"; page.scan(); }
        }
        LookGetNew {
            knsrc: "kfontinst.knsrc"
            title: i18n("Get new fonts")
            onFinished: LookFonts.reload()
        }

        SectionLabel {
            text: LookFonts.loading && page.fonts.length === 0 ? i18n("Loading fonts …")
                : i18np("%1 font family", "%1 font families", page.filtered.length)
        }
        Repeater {
            model: page.filtered.slice(0, page.shown)
            delegate: SettingCard {
                required property var modelData
                title: modelData.name
                subtitle: page.stateText(modelData)
                iconName: modelData.system ? "computer" : "user-identity"
                onClicked: { page.family = { name: modelData.name, system: modelData.system }; page.level = "family"; }
                QQC2.Label {
                    text: page.previewText
                    font.family: modelData.name
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                    elide: Text.ElideRight
                    width: Kirigami.Units.gridUnit * 16
                    opacity: modelData.enabled > 0 ? 1 : 0.5
                }
            }
        }
        QQC2.Button {
            visible: page.filtered.length > page.shown
            text: i18n("Show more (%1 left)", page.filtered.length - page.shown)
            Layout.alignment: Qt.AlignHCenter
            onClicked: page.shown += 100
        }
    }

    // ---- Level: one family --------------------------------------------------
    ColumnLayout {
        visible: page.level === "family" && page.current !== null
        spacing: 4
        Layout.fillWidth: true

        // sizes from small to big, in the first enabled style
        Card {
            Layout.fillWidth: true
            Repeater {
                model: page.level === "family" && page.current ? [10, 12, 16, 24, 36] : []
                delegate: QQC2.Label {
                    required property int modelData
                    readonly property var style: page.current.styles.find(s => s.enabled) || page.current.styles[0]
                    text: page.previewText
                    font.family: page.drawFamily(page.current, style)
                    font.weight: style.weight
                    font.italic: style.italic
                    font.pointSize: modelData
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        SectionLabel { text: i18n("Styles") }
        Repeater {
            model: page.level === "family" && page.current ? page.current.styles : []
            delegate: ExpanderCard {
                id: styleCard
                required property var modelData
                title: modelData.name
                subtitle: modelData.enabled ? (modelData.foundry.toLowerCase() !== "ukwn" ? modelData.foundry : "") : i18n("Disabled")
                switchable: true
                isOn: modelData.enabled
                onSwitched: on => { if (!page.current) return; LookFonts.setEnabled(page.current.name, modelData.value, page.current.system, on); }
                control: QQC2.Label {
                    text: page.previewText
                    font.family: page.drawFamily(page.current, styleCard.modelData)
                    font.weight: styleCard.modelData.weight
                    font.italic: styleCard.modelData.italic
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                    elide: Text.ElideRight
                    width: Kirigami.Units.gridUnit * 13
                }
                Repeater {
                    model: styleCard.modelData.files
                    delegate: InfoRow {
                        required property string modelData
                        label: i18n("File")
                        value: modelData
                    }
                }
                SettingCard {
                    title: i18n("Remove this style")
                    chevron: false
                    QQC2.Button {
                        text: i18n("Remove")
                        icon.name: "edit-delete"
                        onClicked: if (page.current) removeDialog.ask(page.current.name, styleCard.modelData.value, styleCard.modelData.name, page.current.system)
                    }
                }
            }
        }

        SectionLabel { text: i18n("Family") }
        SwitchCard {
            iconName: "font-enable"
            title: i18n("Enabled")
            subtitle: i18n("Disabled fonts stay on the disk but apps do not see them")
            isOn: page.current ? page.current.enabled > 0 : false
            onSwitched: on => { if (page.current) LookFonts.setEnabled(page.current.name, -1, page.current.system, on); }
        }
        SettingCard {
            iconName: page.current && page.current.system ? "user-identity" : "computer"
            title: page.current && page.current.system ? i18n("Move to your personal fonts") : i18n("Move to the system fonts")
            subtitle: page.current && page.current.system ? i18n("Only you can use it then; needs the administrator password")
                                                          : i18n("Every user of this PC can use it then; needs the administrator password")
            onClicked: { if (!page.current) return; LookFonts.move(page.current.name, -1, !page.current.system); page.level = ""; }
        }
        SettingCard {
            objectName: "exportFamily"
            iconName: "document-export"
            title: i18n("Export…")
            subtitle: i18n("The font files as an archive, e.g. for another PC")
            onClicked: if (page.current) page.save("export", [page.current], page.current.name)
        }
        SettingCard {
            objectName: "sheetFamily"
            iconName: "document-print"
            title: i18n("Sample sheet…")
            subtitle: i18n("Every style in several sizes as a PDF, to print")
            onClicked: if (page.current) page.save("sheet", [page.current], page.current.name)
        }
        SettingCard {
            objectName: "printFamily"
            iconName: "document-print-direct"
            title: i18n("Print…")
            subtitle: i18n("The sample sheet straight to a printer")
            onClicked: page.printSheet([page.current])
        }
        SettingCard {
            iconName: "edit-delete"
            title: i18n("Remove family")
            subtitle: page.current && page.current.system ? i18n("Deletes every style of it; needs the administrator password")
                                                          : i18n("Deletes every style of it")
            onClicked: if (page.current) removeDialog.ask(page.current.name, -1, "", page.current.system)
        }

        SectionLabel { visible: page.groups.length > 0; text: i18n("In groups") }
        Repeater {
            model: page.level === "family" ? page.groups : []
            delegate: SwitchCard {
                required property var modelData
                required property int index
                iconName: "folder"
                title: modelData.name
                isOn: page.current ? page.inGroup(modelData, page.current.name) : false
                onSwitched: on => {
                    if (!page.current) return;
                    const list = page.groups;
                    const fam = list[index].families.filter(n => n !== page.current.name);
                    if (on) fam.push(page.current.name);
                    list[index].families = fam;
                    page.saveGroups(list);
                }
            }
        }
    }

    // ---- Level: groups --------------------------------------------------------
    ColumnLayout {
        visible: page.level === "groups"
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Groups of your own, to find fonts faster and to enable or disable many at once.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.level === "groups" ? page.groups : []
            delegate: ExpanderCard {
                id: groupCard
                required property var modelData
                required property int index
                iconName: "folder"
                title: modelData.name
                subtitle: i18np("%1 family", "%1 families", modelData.families.length)
                SettingCard {
                    title: i18n("Show its fonts")
                    onClicked: { page.show = "group:" + groupCard.modelData.name; page.level = ""; }
                }
                SettingCard {
                    title: i18n("All fonts of the group")
                    chevron: false
                    RowLayout {
                        QQC2.Button {
                            text: i18n("Enable")
                            onClicked: page.fonts.filter(f => page.inGroup(groupCard.modelData, f.name) && f.enabled < 2)
                                .forEach(f => LookFonts.setEnabled(f.name, -1, f.system, true))
                        }
                        QQC2.Button {
                            text: i18n("Disable")
                            onClicked: page.fonts.filter(f => page.inGroup(groupCard.modelData, f.name) && f.enabled > 0)
                                .forEach(f => LookFonts.setEnabled(f.name, -1, f.system, false))
                        }
                    }
                }
                SettingCard {
                    title: i18n("Save the fonts of the group")
                    chevron: false
                    RowLayout {
                        QQC2.Button {
                            text: i18n("Export…")
                            icon.name: "document-export"
                            onClicked: page.save("export", page.fonts.filter(f => page.inGroup(groupCard.modelData, f.name)), groupCard.modelData.name)
                        }
                        QQC2.Button {
                            text: i18n("Sample sheet…")
                            icon.name: "document-print"
                            onClicked: page.save("sheet", page.fonts.filter(f => page.inGroup(groupCard.modelData, f.name)), groupCard.modelData.name)
                        }
                        QQC2.Button {
                            text: i18n("Print…")
                            icon.name: "document-print-direct"
                            onClicked: page.printSheet(page.fonts.filter(f => page.inGroup(groupCard.modelData, f.name)))
                        }
                    }
                }
                SettingCard {
                    title: i18n("The group itself")
                    chevron: false
                    RowLayout {
                        QQC2.Button {
                            text: i18n("Rename…")
                            icon.name: "edit-rename"
                            onClicked: groupDialog.ask(groupCard.index)
                        }
                        QQC2.Button {
                            text: i18n("Delete")
                            icon.name: "edit-delete"
                            onClicked: page.ask(i18n("Delete this group?"), i18n("The fonts in it stay installed."), () => {
                                const list = page.groups;
                                list.splice(groupCard.index, 1);
                                page.saveGroups(list);
                            })
                        }
                    }
                }
            }
        }
        SettingCard {
            objectName: "newGroup"
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            iconName: "list-add"
            title: i18n("New group")
            onClicked: groupDialog.ask(-1)
        }
    }

    // ---- Level: fonts installed twice ------------------------------------------
    ColumnLayout {
        visible: page.level === "duplicates"
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("These fonts come in more than one file. Apps then pick one of them by chance. Your own copies can be moved to the trash; system files stay.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Notice {
            objectName: "noDuplicates"
            Layout.fillWidth: true
            visible: page.scanned && page.dupes.length === 0
            type: "positive"
            text: i18n("No font is installed twice.")
        }
        Repeater {
            model: page.level === "duplicates" ? page.dupes : []
            delegate: ExpanderCard {
                id: dupeCard
                required property var modelData
                iconName: "font"
                title: modelData.family + " " + modelData.style
                subtitle: i18np("%1 file", "%1 files", modelData.files.length)
                Repeater {
                    model: dupeCard.modelData.files
                    delegate: SettingCard {
                        required property var modelData
                        title: modelData.path.replace(/^.*\//, "")
                        subtitle: modelData.path
                        iconName: modelData.personal ? "user-identity" : "computer"
                        chevron: false
                        QQC2.Button {
                            visible: modelData.personal
                            text: i18n("Move to the trash")
                            icon.name: "user-trash"
                            onClicked: page.trashDuplicate(modelData.path)
                        }
                        QQC2.Label {
                            visible: !modelData.personal
                            text: i18n("System")
                            color: Style.subText
                        }
                    }
                }
            }
        }
        SettingCard {
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            iconName: "view-refresh"
            title: i18n("Search again")
            onClicked: page.scan()
        }
    }

    // ---- dialogs ------------------------------------------------------------
    FileDialog {
        id: saveDialog
        property string what: "export"
        property var list: []
        title: what === "export" ? i18n("Export fonts") : i18n("Save the sample sheet")
        fileMode: FileDialog.SaveFile
        nameFilters: what === "export" ? [i18n("Archives (*.tar.gz)")] : [i18n("PDF files (*.pdf)")]
        onAccepted: page.saveTo(what, list, String(selectedFile))
    }
    FileDialog {
        id: picker
        title: i18n("Install fonts")
        fileMode: FileDialog.OpenFiles
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Fonts (*.ttf *.otf *.ttc *.otc *.pfa *.pfb *.pcf *.pcf.gz *.bdf *.bdf.gz *.woff *.woff2)"), i18n("All files (*)")]
        onAccepted: installDialog.ask(selectedFiles.map(u => String(u)))
    }
    FormDialog {
        id: installDialog
        objectName: "installDialog"
        title: i18np("Install %1 font", "Install %1 fonts", files.length)
        acceptText: i18n("Install")
        acceptIcon: "list-add"
        property var files: []
        property bool system: false
        function ask(list) { files = list; system = false; open(); }
        onAccepted: { LookFonts.install(files, system); page.message = ""; }
        Repeater {
            model: installDialog.files
            delegate: ColumnLayout {
                required property string modelData
                readonly property string fam: LookFonts.previewFamily(modelData)
                spacing: 0
                Layout.fillWidth: true
                QQC2.Label {
                    textFormat: Text.PlainText
                    text: parent.fam !== "" ? parent.fam : decodeURIComponent(modelData.replace(/^.*\//, ""))
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: parent.fam !== "" ? page.previewText : i18n("No preview for this file")
                    font.family: parent.fam
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                    color: parent.fam !== "" ? Style.text : Style.subText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
        QQC2.RadioButton {
            text: i18n("Only for me")
            checked: !installDialog.system
            onToggled: installDialog.system = !checked
        }
        QQC2.RadioButton {
            text: i18n("For everyone on this PC (needs the administrator password)")
            checked: installDialog.system
            onToggled: installDialog.system = checked
        }
    }
    FormDialog {
        id: removeDialog
        objectName: "removeDialog"
        destructive: true
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        property string fam
        property int style: -1
        property bool system: false
        title: style < 0 ? i18n("Remove “%1”?", fam) : i18n("Remove “%1 %2”?", fam, styleName)
        property string styleName
        function ask(f, s, name, sys) { fam = f; style = s; styleName = name; system = sys; open(); }
        onAccepted: { LookFonts.remove(fam, style, system); if (style < 0) page.level = ""; }
        QQC2.Label {
            text: removeDialog.system ? i18n("The font files are deleted for every user. This needs the administrator password and cannot be undone.")
                                      : i18n("The font files are deleted. This cannot be undone.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
    FormDialog {
        id: groupDialog
        objectName: "groupDialog"
        property int index: -1
        title: index < 0 ? i18n("New group") : i18n("Rename group")
        acceptText: index < 0 ? i18n("Create") : i18n("Rename")
        acceptEnabled: nameField.text.trim() !== "" && !page.groups.some((g, i) => i !== index && g.name === nameField.text.trim())
        function ask(i) { index = i; nameField.text = i < 0 ? "" : page.groups[i].name; open(); nameField.forceActiveFocus(); }
        onAccepted: {
            const list = page.groups;
            if (index < 0) list.push({ name: nameField.text.trim(), families: [] });
            else list[index].name = nameField.text.trim();
            page.saveGroups(list);
        }
        QQC2.TextField {
            id: nameField
            placeholderText: i18n("Name")
            Layout.fillWidth: true
            onAccepted: if (groupDialog.acceptEnabled) groupDialog.accept()
        }
    }

    // asks before something is removed
    function ask(title, text, action) {
        sure.title = title;
        sure.text = text;
        sure.action = action;
        sure.open();
    }
    ConfirmDialog {
        id: sure
        property var action: null
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (action) action()
    }
}
