/*
    The options of one search plugin (a level of the page "Search"):
    trigger words and sorting of the plugins that have options, stored
    in krunnerrc [Runners][<plugin>] like their KDE settings dialogs.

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
    property string plugin
    property bool isOn
    property string description
    // another own page ("@region")
    signal openPage(string id)
    spacing: 4
    Layout.fillWidth: true

    readonly property string group: "Runners/" + plugin
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("krunnerrc", group, key, fallback);
    }
    function set(key, value) { Sys.write("krunnerrc", group, key, value); }

    QQC2.Label {
        visible: root.description !== ""
        textFormat: Text.PlainText
        text: root.description
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    SwitchCard {
        iconName: "search"
        title: i18n("Use this plugin")
        isOn: root.isOn
        onSwitched: on => Sys.write("krunnerrc", "Plugins", root.plugin + "Enabled", on)
    }

    // ---- Dictionary --------------------------------------------------------
    TextCard {
        visible: root.plugin === "krunner_dictionary"
        iconName: "accessories-dictionary-symbolic"
        title: i18n("Trigger word")
        subtitle: i18n("Type it before the word to look up")
        text: String(root.get("triggerWord", i18nc("trigger word of the dictionary search", "define")))
        onAccepted: t => root.set("triggerWord", t.trim())
    }

    // ---- Spell check ---------------------------------------------------------
    ExpanderCard {
        visible: root.plugin === "krunner_spellcheck"
        iconName: "tools-check-spelling"
        title: i18n("Only with a trigger word")
        subtitle: i18n("Otherwise every search is checked")
        switchable: true
        expanded: isOn
        isOn: root.get("requireTriggerWord", true) === true
        onSwitched: on => root.set("requireTriggerWord", on)
        TextCard {
            title: i18n("Trigger word")
            enabled: root.get("requireTriggerWord", true) === true
            text: String(root.get("trigger", i18nc("trigger word of the spell check search", "spell")))
            onAccepted: t => root.set("trigger", t.trim())
        }
    }
    SettingCard {
        visible: root.plugin === "krunner_spellcheck"
        iconName: "preferences-desktop-locale"
        title: i18n("Dictionaries")
        subtitle: i18n("Spell check languages")
        onClicked: root.openPage("@region")
    }

    // ---- Terminate apps --------------------------------------------------------
    ExpanderCard {
        visible: root.plugin === "krunner_kill"
        iconName: "application-exit"
        title: i18n("Only with a trigger word")
        switchable: true
        expanded: isOn
        isOn: root.get("useTriggerWord", true) === true
        onSwitched: on => root.set("useTriggerWord", on)
        TextCard {
            title: i18n("Trigger word")
            enabled: root.get("useTriggerWord", true) === true
            text: String(root.get("triggerWord", i18nc("trigger word of the search that ends apps", "kill")))
            onAccepted: t => root.set("triggerWord", t.trim())
        }
    }
    ComboCard {
        visible: root.plugin === "krunner_kill"
        iconName: "view-sort"
        title: i18n("Order of the results")
        // values of the plugin: nothing 0, CPU usage 1, inverted 2
        model: [
            { value: 1, text: i18n("Highest CPU use first") },
            { value: 2, text: i18n("Lowest CPU use first") },
            { value: 0, text: i18n("No order") }
        ]
        value: Number(root.get("sorting", 0))
        onActivated: v => root.set("sorting", v)
    }

    // ---- Contacts (Akonadi) ---------------------------------------------------
    // its settings dialog stores this under the plugin's old name
    SwitchCard {
        visible: root.plugin === "krunner_pimcontacts"
        iconName: "view-pim-contacts"
        title: i18n("Also search contacts from sent and received emails")
        isOn: { Sys.revision; return Sys.read("krunnerrc", "Runners/PIM Contacts Search Runner", "queryAutocompleter", true) === true; }
        onSwitched: on => Sys.write("krunnerrc", "Runners/PIM Contacts Search Runner", "queryAutocompleter", on)
    }

    // ---- Special characters ------------------------------------------------------
    TextCard {
        visible: root.plugin === "krunner_charrunner"
        iconName: "accessories-character-map"
        title: i18n("Trigger word")
        subtitle: i18n("Type it before a short name")
        text: String(root.get("triggerWord", "#"))
        onAccepted: t => root.set("triggerWord", t.trim())
    }
    ColumnLayout {
        id: chars
        visible: root.plugin === "krunner_charrunner"
        spacing: 4
        Layout.fillWidth: true
        // two lists of the same length: short names and character codes
        readonly property var aliases: { Sys.revision; return listOf(root.get("aliases", "")); }
        readonly property var codes: { Sys.revision; return listOf(root.get("codes", "")); }
        function listOf(v) { return Array.isArray(v) ? v : String(v).split(",").filter(s => s !== ""); }
        function save(a, c) {
            root.set("aliases", a.join(","));
            root.set("codes", c.join(","));
        }

        SectionLabel { text: i18n("Short names") }
        QQC2.Label {
            text: i18n("For example “#euro” for €: the short name and the hexadecimal code of the character.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: chars.aliases
            delegate: SettingCard {
                id: crow
                required property string modelData
                required property int index
                readonly property string code: chars.codes[index] || ""
                iconName: "accessories-character-map"
                title: modelData
                subtitle: {
                    const n = parseInt(code, 16);
                    return isNaN(n) ? code : String.fromCodePoint(n) + "  (" + code + ")";
                }
                chevron: false
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: {
                        const a = chars.aliases.slice(), c = chars.codes.slice();
                        a.splice(crow.index, 1);
                        c.splice(crow.index, 1);
                        chars.save(a, c);
                    }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a short name")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    id: aliasField
                    placeholderText: i18n("Short name")
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                    Accessible.name: placeholderText
                }
                QQC2.TextField {
                    id: codeField
                    placeholderText: i18n("Code, e.g. 20AC")
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                    validator: RegularExpressionValidator { regularExpression: /[0-9a-fA-F]{1,6}/ }
                    Accessible.name: placeholderText
                }
                QQC2.Button {
                    text: i18n("Add")
                    enabled: aliasField.text.trim() !== "" && codeField.acceptableInput && chars.aliases.indexOf(aliasField.text.trim()) < 0
                    onClicked: {
                        chars.save(chars.aliases.concat([aliasField.text.trim()]), chars.codes.concat([codeField.text.toUpperCase()]));
                        aliasField.text = "";
                        codeField.text = "";
                    }
                }
            }
        }
    }
}
