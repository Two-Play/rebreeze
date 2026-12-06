/*
    One action on the page "Keyboard shortcuts": its name and all its
    keys. Every key can be changed (click it and press the new keys) or
    removed, more keys can be added, and a changed action goes back to
    its default. The page checks for keys used elsewhere (keysChosen).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import ReBreeze.Settings
import ReBreeze.Ui

SettingCard {
    id: row

    // {component, action, name, keys, defaults}
    property var shortcut
    // the name of the app or part, shown in search results
    property string context: ""
    readonly property bool common: shortcut.component.startsWith("@common/")
    readonly property bool changed: shortcut.keys.join("\n") !== shortcut.defaults.join("\n")
    // the complete new list of keys
    signal keysChosen(var keys)

    property bool adding: false

    iconName: "input-keyboard"
    title: shortcut.name
    subtitle: {
        const parts = [];
        if (context !== "") parts.push(context);
        if (changed) parts.push(shortcut.defaults.length > 0 ? i18n("Default: %1", shortcut.defaults.map(k => Sys.keyText(k)).join(", ")) : i18n("Default: none"));
        else if (shortcut.keys.length === 0) parts.push(i18n("No keys"));
        return parts.join(" · ");
    }
    chevron: false

    component KeyField: KQuickControls.KeySequenceItem {
        showCancelButton: true
        modifierlessAllowed: row.common
        multiKeyShortcutsAllowed: row.common
        // the page asks itself, so it can name the action that has the keys
        checkForConflictsAgainst: KQuickControls.ShortcutType.None
    }

    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: row.shortcut.keys
            delegate: KeyField {
                required property string modelData
                required property int index
                keySequence: modelData
                onKeySequenceModified: {
                    const key = Sys.keyPortable(keySequence);
                    const keys = row.shortcut.keys.slice();
                    if (key === "") keys.splice(index, 1);
                    else keys[index] = key;
                    row.keysChosen(keys.filter((k, i) => keys.indexOf(k) === i));
                }
            }
        }
        KeyField {
            id: newKey
            visible: row.adding || row.shortcut.keys.length === 0
            onKeySequenceModified: {
                const key = Sys.keyPortable(keySequence);
                row.adding = false;
                if (key !== "" && row.shortcut.keys.indexOf(key) < 0)
                    row.keysChosen(row.shortcut.keys.concat([key]));
            }
            onCaptureFinished: row.adding = false
        }
        QQC2.ToolButton {
            visible: !newKey.visible
            icon.name: "list-add"
            onClicked: { row.adding = true; newKey.startCapturing(); }
            QQC2.ToolTip.text: i18n("Add more keys")
            QQC2.ToolTip.visible: hovered
            Accessible.name: QQC2.ToolTip.text
        }
        QQC2.ToolButton {
            enabled: row.changed
            opacity: row.changed ? 1 : 0
            icon.name: "edit-undo"
            onClicked: row.keysChosen(row.shortcut.defaults)
            QQC2.ToolTip.text: i18n("Back to default")
            QQC2.ToolTip.visible: hovered
            Accessible.name: QQC2.ToolTip.text
        }
    }
}
