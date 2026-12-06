/*
    Spell checking on the "Language & region" page, all settings of KDE's
    "Spell Check" module: the default dictionary, detecting the language,
    checking while typing, on by default, skipping words in capitals and
    run-together words, the preferred languages and the ignored words of
    the default language. Kept by Sonnet (KDE/Sonnet.conf), see AppsLocale.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property string region
    property string language
    spacing: 4
    Layout.fillWidth: true

    readonly property var dictionaries: Sys.dictionaries()
    function spell(key, fallback) {
        AppsLocale.revision;
        return AppsLocale.spell(key, fallback);
    }
    readonly property string defaultLanguage: {
        const set = String(spell("defaultLanguage", ""));
        if (set !== "") return set;
        // Sonnet's own choice: the region, else the language
        const r = region.split(".")[0];
        const d = dictionaries.find(d => d.value === r) || dictionaries.find(d => d.value.split("_")[0] === language.split("_")[0]);
        return d ? d.value : "";
    }
    readonly property var preferred: {
        const v = spell("preferredLanguages", []);
        return Array.isArray(v) ? v : String(v).split(",").map(s => s.trim()).filter(s => s !== "");
    }
    readonly property var ignored: { AppsLocale.revision; return defaultLanguage !== "" ? AppsLocale.ignored(defaultLanguage) : []; }

    Notice {
        visible: root.dictionaries.length === 0
        type: "warning"
        text: i18n("No dictionary is installed. Install a Hunspell dictionary for your language.")
    }
    ComboCard {
        iconName: "tools-check-spelling"
        title: i18n("Default dictionary")
        subtitle: i18n("Used when the language is not detected")
        enabled: root.dictionaries.length > 0
        model: root.dictionaries
        value: root.defaultLanguage
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => AppsLocale.setSpell("defaultLanguage", v)
    }
    SwitchCard {
        iconName: "globe"
        title: i18n("Detect the language")
        subtitle: i18n("Choose the dictionary by the text you type")
        isOn: root.spell("autodetectLanguage", true) === true
        onSwitched: on => AppsLocale.setSpell("autodetectLanguage", on)
    }
    SwitchCard {
        iconName: "document-edit"
        title: i18n("Check spelling while typing")
        subtitle: i18n("Underline unknown words in apps that can do it")
        isOn: root.spell("backgroundCheckerEnabled", true) === true
        onSwitched: on => AppsLocale.setSpell("backgroundCheckerEnabled", on)
    }
    SwitchCard {
        iconName: "tools-check-spelling"
        title: i18n("Check spelling in new text fields")
        subtitle: i18n("Text fields start with checking switched on")
        isOn: root.spell("checkerEnabledByDefault", false) === true
        onSwitched: on => AppsLocale.setSpell("checkerEnabledByDefault", on)
    }
    SwitchCard {
        iconName: "format-text-uppercase"
        title: i18n("Skip words in capitals")
        subtitle: i18n("For example NASA")
        isOn: root.spell("skipUppercase", true) === true
        onSwitched: on => AppsLocale.setSpell("skipUppercase", on)
    }
    SwitchCard {
        iconName: "format-text-bold"
        title: i18n("Skip run-together words")
        subtitle: i18n("For example ThisIsOneWord")
        isOn: root.spell("skipRunTogether", true) === true
        onSwitched: on => AppsLocale.setSpell("skipRunTogether", on)
    }

    SectionLabel { text: i18n("Preferred languages") }
    ExpanderCard {
        iconName: "globe"
        title: i18n("Languages offered first")
        subtitle: root.preferred.length === 0 ? i18n("None chosen") : root.preferred.join(", ")
        Repeater {
            model: root.dictionaries
            delegate: SwitchCard {
                required property var modelData
                title: modelData.text
                subtitle: modelData.value
                isOn: root.preferred.indexOf(modelData.value) >= 0
                onSwitched: on => AppsLocale.setSpell("preferredLanguages", on ? root.preferred.concat([modelData.value]) : root.preferred.filter(p => p !== modelData.value))
            }
        }
    }

    SectionLabel { text: i18n("Ignored words") }
    Card {
        spacing: Kirigami.Units.smallSpacing
        QQC2.Label {
            text: root.defaultLanguage !== "" ? i18n("Words never marked as wrong in %1", root.defaultLanguage) : i18n("Choose a dictionary first")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: root.ignored
                delegate: QQC2.Button {
                    required property string modelData
                    text: modelData
                    icon.name: "edit-delete-remove"
                    onClicked: AppsLocale.setIgnored(root.defaultLanguage, root.ignored.filter(w => w !== modelData))
                    QQC2.ToolTip.text: i18n("Remove %1", modelData)
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            enabled: root.defaultLanguage !== ""
            QQC2.TextField {
                id: wordField
                Layout.fillWidth: true
                placeholderText: i18n("Word to ignore")
                onAccepted: addWord.clicked()
                Accessible.name: placeholderText
            }
            QQC2.Button {
                id: addWord
                text: i18n("Add")
                icon.name: "list-add"
                enabled: wordField.text.trim() !== ""
                onClicked: {
                    const w = wordField.text.trim();
                    if (w !== "" && root.ignored.indexOf(w) < 0) AppsLocale.setIgnored(root.defaultLanguage, root.ignored.concat([w]));
                    wordField.text = "";
                }
            }
        }
    }
}
