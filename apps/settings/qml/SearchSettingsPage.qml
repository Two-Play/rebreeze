/*
    Own page "Search": where the search (KRunner) looks, where it opens
    and what it remembers. krunnerrc like in the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "workspace"
    title: i18n("Search")

    readonly property var plugins: Sys.searchPlugins()
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("krunnerrc", group, key, fallback);
    }
    function isOn(p) {
        return get("Plugins", p.id + "Enabled", p.byDefault) === true;
    }

    SectionLabel { first: true; text: i18n("Search window") }
    ComboCard {
        iconName: "window"
        title: i18n("Position")
        model: [
            { value: false, text: i18n("Top of the screen") },
            { value: true, text: i18n("Middle of the screen") }
        ]
        value: page.get("General", "FreeFloating", false) === true
        onActivated: v => Sys.write("krunnerrc", "General", "FreeFloating", v)
    }
    ComboCard {
        iconName: "view-history"
        title: i18n("History")
        model: [
            { value: "CompletionSuggestion", text: i18n("Suggest earlier searches") },
            { value: "ImmediateCompletion", text: i18n("Complete them right away") },
            { value: "Disabled", text: i18n("Do not remember") }
        ]
        value: String(page.get("General", "historyBehavior", "CompletionSuggestion"))
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => Sys.write("krunnerrc", "General", "historyBehavior", v)
    }
    SwitchCard {
        iconName: "input-keyboard"
        title: i18n("Search when typing on the desktop")
        isOn: page.get("General", "ActivateWhenTypingOnDesktop", true) === true
        onSwitched: on => Sys.write("krunnerrc", "General", "ActivateWhenTypingOnDesktop", on)
    }
    SettingCard {
        iconName: "edit-find"
        title: i18n("File search")
        subtitle: i18n("Which files can be found")
        onClicked: page.moduleClicked("@filesearch")
    }

    SectionLabel { text: i18n("What the search finds") }
    Repeater {
        model: page.plugins
        delegate: SwitchCard {
            required property var modelData
            iconName: "search"
            title: modelData.name
            subtitle: modelData.description
            isOn: page.isOn(modelData)
            onSwitched: on => Sys.write("krunnerrc", "Plugins", modelData.id + "Enabled", on)
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Order of the results and the options of single plugins")
        onClicked: page.moduleClicked("kcm_plasmasearch")
    }
}
