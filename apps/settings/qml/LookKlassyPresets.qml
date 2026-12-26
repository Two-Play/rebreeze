/*
    Presets of the Klassy window frame, like in klassy-settings: use one
    (all frame options, border size and button places at once), save the
    current look as a preset, remove, import and export preset files
    (.klpw). The work is done by LookKlassy.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    objectName: "klassyPresetList"

    spacing: 4
    Layout.fillWidth: true

    readonly property var presets: { LookKlassy.revision; Sys.revision; return LookKlassy.presets(); }
    // tells Klassy and KWin, which read the files again
    function notify() {
        Sys.emitSignal("/KlassyDecoration", "org.kde.Klassy.Style", "reparseConfiguration");
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
        Sys.touch();
    }
    function apply(name) {
        const err = LookKlassy.applyPreset(name);
        message.type = err === "" ? "positive" : "error";
        message.text = err === "" ? i18n("“%1” is used now.", name) : err;
        if (err === "") notify();
    }

    QQC2.Label {
        text: i18n("A preset holds every setting of the Klassy frame, with the border size and the places of the buttons.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    ConfirmDialog {
        id: useDialog
        property string preset: ""
        title: i18n("Use the preset “%1”?", preset)
        text: i18n("All the frame options are replaced by those of the preset. Export your current options first if you want to keep them.")
        acceptText: i18n("Use")
        acceptIcon: "dialog-ok"
        onAccepted: root.apply(preset)
    }
    Notice { id: message; visible: text !== ""; text: "" }
    Repeater {
        model: root.presets
        delegate: SettingCard {
            required property var modelData
            objectName: "klassyPreset_" + modelData.name
            iconName: "bookmarks"
            title: modelData.name
            subtitle: modelData.bundled ? i18n("Comes with Klassy") : i18n("Your own preset")
            onClicked: { useDialog.preset = modelData.name; useDialog.open(); }
            RowLayout {
                spacing: 0
                QQC2.ToolButton {
                    visible: modelData.saved
                    icon.name: "document-export"
                    onClicked: { exportDialog.preset = modelData.name; exportDialog.selectedFile = Nav.fileUrl(Sys.homePath()) + "/" + modelData.name.replace(/[^A-Za-z0-9_-]+/g, "_") + ".klpw"; exportDialog.open(); }
                    QQC2.ToolTip.text: i18n("Export to a file")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
                QQC2.ToolButton {
                    visible: modelData.saved
                    icon.name: "edit-delete"
                    onClicked: { removeDialog.preset = modelData.name; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        objectName: "klassySavePreset"
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "document-save"
        title: i18n("Save the current look as a preset")
        onClicked: { nameField.text = ""; saveDialog.open(); }
    }
    SettingCard {
        iconName: "document-import"
        title: i18n("Import a preset")
        subtitle: i18n("A Klassy preset file (.klpw)")
        onClicked: importDialog.open()
    }

    FormDialog {
        id: saveDialog
        title: i18n("Save the current look as a preset")
        acceptText: i18n("Save")
        acceptEnabled: nameField.text.trim() !== ""
        onAccepted: {
            const err = LookKlassy.savePreset(nameField.text.trim());
            message.type = err === "" ? "positive" : "error";
            message.text = err === "" ? i18n("The preset was saved.") : err;
        }
        QQC2.TextField {
            id: nameField
            placeholderText: i18n("Name of the preset")
            Layout.fillWidth: true
            Accessible.name: placeholderText
        }
        QQC2.Label {
            visible: root.presets.some(p => p.saved && p.name === nameField.text.trim())
            text: i18n("A preset with this name is replaced.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
    FormDialog {
        id: removeDialog
        property string preset
        title: i18n("Remove preset")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: LookKlassy.removePreset(preset)
        QQC2.Label {
            text: i18n("“%1” is removed. Presets that come with Klassy are back the next time Klassy is updated.", removeDialog.preset)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
    FileDialog {
        id: importDialog
        title: i18n("Import a preset")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Klassy presets (*.klpw)")]
        onAccepted: {
            const r = LookKlassy.importPreset(String(selectedFile));
            message.type = r.error ? "error" : (r.warning ? "warning" : "positive");
            message.text = r.error ? r.error : (r.warning ? i18n("“%1” was imported. %2", r.name, r.warning) : i18n("“%1” was imported.", r.name));
        }
    }
    FileDialog {
        id: exportDialog
        property string preset
        title: i18n("Export a preset")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "klpw"
        nameFilters: [i18n("Klassy presets (*.klpw)")]
        onAccepted: {
            const err = LookKlassy.exportPreset(preset, String(selectedFile));
            message.type = err === "" ? "positive" : "error";
            message.text = err === "" ? i18n("The preset was exported.") : err;
        }
    }
}
