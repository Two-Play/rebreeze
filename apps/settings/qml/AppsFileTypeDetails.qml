/*
    One file type on the "File types" page: icon, description, file name
    patterns, the apps that open it (in order, the first is the default),
    the viewers that show it inside other apps (KParts, in order) and what
    a click in the file manager does. The same settings as KDE's "File
    Associations" module, kept by AppsMime.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

ColumnLayout {
    id: root
    property string name
    signal removed()
    spacing: 4
    Layout.fillWidth: true

    readonly property var info: { AppsMime.revision; return name !== "" ? AppsMime.details(name) : ({ patterns: [], own: false, changed: false, embed: 0, embedDefault: 2 }); }
    readonly property var apps: { AppsMime.revision; return name !== "" ? AppsMime.appsFor(name) : []; }
    readonly property var parts: { AppsMime.revision; return name !== "" ? AppsMime.partsFor(name) : []; }
    readonly property var allParts: visible ? AppsMime.allParts() : []

    // writes the definition with one field changed
    function define(comment, icon, patterns) {
        AppsMime.setDefinition(name, comment, icon, patterns);
    }

    // ---- Header ----------------------------------------------------------
    Card {
        RowLayout {
            spacing: Kirigami.Units.gridUnit
            Layout.fillWidth: true
            Kirigami.Icon {
                source: root.info.icon || root.info.genericIcon || "unknown"
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Kirigami.Heading {
                    text: root.info.comment || root.name
                    level: 3
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    textFormat: Text.PlainText
                    text: root.name + (root.info.own ? "  ·  " + i18n("Added by you") : root.info.changed ? "  ·  " + i18n("Changed by you") : "")
                    color: Style.subText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            QQC2.Button {
                text: i18n("Change icon…")
                onClicked: iconDialog.open()
            }
        }
    }

    TextCard {
        iconName: "edit-rename"
        title: i18n("Description")
        text: root.info.comment || ""
        placeholder: root.name
        onAccepted: t => root.define(t, root.info.icon, root.info.patterns)
    }

    // ---- Patterns --------------------------------------------------------
    SectionLabel { text: i18n("File names") }
    Card {
        spacing: Kirigami.Units.smallSpacing
        QQC2.Label {
            visible: root.info.patterns.length === 0
            text: i18n("No file name pattern: files are recognised by their content only.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: root.info.patterns
                delegate: QQC2.Button {
                    required property string modelData
                    text: modelData
                    icon.name: "edit-delete-remove"
                    onClicked: root.define(root.info.comment, root.info.icon, root.info.patterns.filter(p => p !== modelData))
                    QQC2.ToolTip.text: i18n("Remove %1", modelData)
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.TextField {
                id: patternField
                Layout.fillWidth: true
                placeholderText: i18n("New pattern, for example *.notes")
                onAccepted: addPattern.clicked()
                Accessible.name: placeholderText
            }
            QQC2.Button {
                id: addPattern
                text: i18n("Add")
                icon.name: "list-add"
                enabled: patternField.text.trim() !== ""
                onClicked: {
                    const p = patternField.text.trim();
                    if (p === "" || root.info.patterns.indexOf(p) >= 0) return;
                    root.define(root.info.comment, root.info.icon, root.info.patterns.concat([p]));
                    patternField.text = "";
                }
            }
        }
    }

    // ---- Apps ------------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: i18n("Apps that open it"); Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Add app…")
            icon.name: "list-add"
            flat: true
            onClicked: { picker.exclude = root.apps.map(a => a.id); picker.open(); }
        }
    }
    AppsOrderList {
        objectName: "typeApps"
        items: root.apps
        firstLabel: i18n("Opens it by default")
        emptyText: i18n("No app opens this type.")
        onChanged: ids => AppsMime.setApps(root.name, ids)
    }

    // ---- Embedding -------------------------------------------------------
    SectionLabel { text: i18n("In the file manager") }
    RadioCard {
        iconName: "system-file-manager"
        title: i18n("Clicking a file of this type")
        model: [
            { value: 0, text: i18n("Like the other %1 files", root.name.split("/")[0]),
              subtitle: root.info.embedDefault === 1 ? i18n("Currently: show it in the file manager") : i18n("Currently: open it in its app") },
            { value: 1, text: i18n("Show it in the file manager") },
            { value: 2, text: i18n("Open it in its app") }
        ]
        value: root.info.embed
        onActivated: v => AppsMime.setEmbedding(root.name, v)
    }
    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: i18n("Viewers inside other apps"); Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Add viewer…")
            icon.name: "list-add"
            flat: true
            enabled: partsMenu.choices.length > 0
            onClicked: partsMenu.popup(this, 0, height, partsMenu.choices.map(p => ({ id: p.id, text: p.name, icon: p.icon })))
            NativeMenu {
                id: partsMenu
                readonly property var choices: root.allParts.filter(p => !root.parts.some(q => q.id === p.id))
                onTriggered: id => AppsMime.setParts(root.name, root.parts.map(p => p.id).concat([id]))
            }
        }
    }
    AppsOrderList {
        items: root.parts
        firstLabel: i18n("Used first")
        emptyText: i18n("No viewer shows this type inside other apps.")
        onChanged: ids => AppsMime.setParts(root.name, ids)
    }

    // ---- Own types -------------------------------------------------------
    SectionLabel { visible: root.info.own || root.info.changed; text: i18n("Definition") }
    SettingCard {
        visible: root.info.own
        iconName: "edit-delete"
        title: i18n("Remove this file type")
        chevron: false
        subtitle: i18n("It was added by you")
        onClicked: root.ask(i18n("Remove this file type?"), i18n("The definition you added is deleted."), () => { AppsMime.removeDefinition(root.name); root.removed(); })
    }
    SettingCard {
        visible: root.info.changed
        iconName: "edit-reset"
        title: i18n("Back to the system's definition")
        subtitle: i18n("Description, icon and file names as they came with the system")
        onClicked: root.ask(i18n("Go back to the system's definition?"), i18n("Your changes to this file type are lost."), () => AppsMime.removeDefinition(root.name))
    }

    AppsAppPicker {
        id: picker
        onPicked: id => AppsMime.setApps(root.name, root.apps.map(a => a.id).concat([id]))
    }

    FormDialog {
        id: iconDialog
        title: i18n("Icon")
        acceptText: i18n("Use icon")
        onAboutToShow: iconField.text = root.info.icon || ""
        onAccepted: root.define(root.info.comment, iconField.text.trim(), root.info.patterns)
        RowLayout {
            Layout.fillWidth: true
            Kirigami.Icon {
                source: iconField.text.trim() || root.info.genericIcon || "unknown"
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
            }
            QQC2.TextField {
                id: iconField
                Layout.fillWidth: true
                placeholderText: i18n("Name of an icon, for example text-x-generic")
                onAccepted: iconDialog.accept()
                Accessible.name: placeholderText
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                // common icons for files, as a quick choice
                model: ["text-x-generic", "application-x-executable", "image-x-generic", "audio-x-generic", "video-x-generic",
                        "application-x-archive", "x-office-document", "x-office-spreadsheet", "x-office-presentation",
                        "text-x-script", "application-pdf", "text-html", "application-x-font-ttf", "package-x-generic", "unknown"]
                delegate: QQC2.ToolButton {
                    required property string modelData
                    icon.name: modelData
                    icon.width: Kirigami.Units.iconSizes.medium
                    icon.height: Kirigami.Units.iconSizes.medium
                    checked: iconField.text === modelData
                    onClicked: iconField.text = modelData
                    QQC2.ToolTip.text: modelData
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: modelData
                }
            }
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
