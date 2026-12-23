/*
    Own page "Search" (replaces kcm_plasmasearch and kcm_krunnersettings):
    where the search window (KRunner) opens, what it remembers, which
    plugins search (also in the start menu and the overview), which of
    them are favourites and in what order, and the options of single
    plugins on a level of their own. All in krunnerrc like the KDE
    modules; the history is in the state file krunnerstaterc.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

OwnPage {
    id: page
    area: "workspace"
    title: i18n("Search")

    // read again after new plugins were downloaded (back in the window)
    property int pluginsTick: 0
    readonly property var plugins: { pluginsTick; return Sys.searchPlugins(); }
    property bool downloading: false
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (page.downloading && Qt.application.state === Qt.ApplicationActive) { page.downloading = false; page.pluginsTick++; }
        }
    }
    function getNew() {
        // KDE's download dialog is an app of its own, not a settings module
        downloading = true;
        Sys.start("knewstuff-dialog6", ["krunner.knsrc"]);
    }
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("krunnerrc", group, key, fallback);
    }
    function isOn(p) {
        return get("Plugins", p.id + "Enabled", p.byDefault) === true;
    }

    // favourites come first in the results, in this order
    readonly property var defaultFavorites: ["krunner_sessions", "krunner_powerdevil", "krunner_services", "krunner_systemsettings"]
    readonly property var favorites: {
        // a missing entry means the defaults; an empty one is an empty list
        const v = get("Plugins/Favorites", "plugins", "\u0001unset");
        const list = v === "\u0001unset" ? defaultFavorites : String(v).split(",").filter(s => s !== "");
        return list.filter(id => plugins.some(p => p.id === id));
    }
    function setFavorites(list) {
        Sys.write("krunnerrc", "Plugins/Favorites", "plugins", list.join(","));
    }
    function move(id, by) {
        const list = favorites.slice();
        const i = list.indexOf(id);
        const j = i + by;
        if (i < 0 || j < 0 || j >= list.length) return;
        list.splice(i, 1);
        list.splice(j, 0, id);
        setFavorites(list);
    }

    // plugins with options of their own that this page knows
    readonly property var configurable: ["krunner_dictionary", "krunner_kill", "krunner_spellcheck", "krunner_charrunner", "krunner_webshortcuts", "krunner_pimcontacts"]
    property string plugin: ""
    readonly property var chosen: plugins.find(p => p.id === plugin) || null
    trail: chosen ? [chosen.name] : []
    function goToLevel(index) { if (index === 0) plugin = ""; }
    onPluginChanged: contentItem.contentY = 0
    function openPlugin(id) {
        if (id === "krunner_webshortcuts") page.moduleClicked("@webshortcuts");
        else plugin = id;
    }

    property int historyTick: 0
    readonly property var historyKeys: { historyTick; Sys.revision; return DeskTools.searchHistoryKeys(); }
    function activityName(id) {
        const n = Sys.call("session", "org.kde.ActivityManager", "/ActivityManager/Activities", "org.kde.ActivityManager.Activities", "ActivityName", [id]);
        return n ? String(n) : id;
    }

    // ---- Main level ------------------------------------------------------------
    ColumnLayout {
        visible: page.chosen === null
        spacing: 4
        Layout.fillWidth: true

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
        SwitchCard {
            iconName: "edit-find"
            title: i18n("Show the last search again")
            subtitle: i18n("When the search window opens")
            isOn: page.get("General", "RetainPriorSearch", true) === true
            onSwitched: on => Sys.write("krunnerrc", "General", "RetainPriorSearch", on)
        }

        SectionLabel { text: i18n("Search history") }
        ComboCard {
            iconName: "view-history"
            title: i18n("History")
            model: [
                { value: "CompletionSuggestion", text: i18n("Suggest them") },
                { value: "ImmediateCompletion", text: i18n("Complete them right away") },
                { value: "Disabled", text: i18n("Do not remember") }
            ]
            value: String(page.get("General", "historyBehavior", "CompletionSuggestion"))
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => Sys.write("krunnerrc", "General", "historyBehavior", v)
        }
        SettingCard {
            id: clearCard
            iconName: "edit-clear-history"
            title: i18n("Clear the history")
            subtitle: page.historyKeys.length > 0 ? i18n("Forget earlier searches") : i18n("Nothing remembered")
            enabled: page.historyKeys.length > 0
            onClicked: clearMenu.popup(clearCard, clearCard.width, clearCard.height,
                [{ id: "", text: i18n("For all activities") }].concat(page.historyKeys.length > 1
                    ? page.historyKeys.map(k => ({ id: k, text: i18n("For the activity “%1”", page.activityName(k)) }))
                    : []))
            NativeMenu {
                id: clearMenu
                rightAligned: true
                onTriggered: id => {
                    DeskTools.clearSearchHistory(id);
                    page.historyTick++;
                }
            }
        }

        SectionLabel { text: i18n("Favourites") }
        QQC2.Label {
            text: i18n("Results of favourite plugins come first, in this order. The search window, the start menu and the overview use them.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.favorites
            delegate: SettingCard {
                id: fav
                required property string modelData
                required property int index
                readonly property var info: page.plugins.find(p => p.id === modelData)
                iconName: info && info.icon ? info.icon : "search"
                maskIcon: false
                title: info ? info.name : modelData
                subtitle: info && !page.isOn(info) ? i18n("Turned off") : ""
                chevron: false
                RowLayout {
                    spacing: 0
                    QQC2.ToolButton {
                        icon.name: "arrow-up"
                        enabled: fav.index > 0
                        onClicked: page.move(fav.modelData, -1)
                        QQC2.ToolTip.text: i18n("Move up")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "arrow-down"
                        enabled: fav.index < page.favorites.length - 1
                        onClicked: page.move(fav.modelData, 1)
                        QQC2.ToolTip.text: i18n("Move down")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "starred-symbolic"
                        onClicked: page.setFavorites(page.favorites.filter(f => f !== fav.modelData))
                        QQC2.ToolTip.text: i18n("Remove from favourites")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }

        SectionLabel { text: i18n("What the search finds") }
        SearchField {
            id: pluginSearch
            Layout.fillWidth: true
            placeholderText: i18n("Search for a plugin")
        }
        Repeater {
            model: {
                const q = pluginSearch.text.trim().toLowerCase();
                return page.plugins.filter(p => q === "" || p.name.toLowerCase().indexOf(q) >= 0 || p.description.toLowerCase().indexOf(q) >= 0);
            }
            delegate: SettingCard {
                id: prow
                required property var modelData
                readonly property bool favorite: page.favorites.indexOf(modelData.id) >= 0
                readonly property bool hasConfig: page.configurable.indexOf(modelData.id) >= 0
                iconName: modelData.icon || "search"
                maskIcon: false
                title: modelData.name
                subtitle: modelData.description
                chevron: hasConfig
                onClicked: if (hasConfig) page.openPlugin(modelData.id)
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.ToolButton {
                        icon.name: prow.favorite ? "starred-symbolic" : "non-starred-symbolic"
                        onClicked: page.setFavorites(prow.favorite ? page.favorites.filter(f => f !== prow.modelData.id) : page.favorites.concat([prow.modelData.id]))
                        QQC2.ToolTip.text: prow.favorite ? i18n("Remove from favourites") : i18n("Add to favourites")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.Switch {
                        checked: page.isOn(prow.modelData)
                        onToggled: Sys.write("krunnerrc", "Plugins", prow.modelData.id + "Enabled", checked)
                        Accessible.name: prow.modelData.name
                    }
                }
            }
        }

        SettingCard {
            iconName: "get-hot-new-stuff"
            title: i18n("Get new plugins…")
            subtitle: i18n("Search plugins made by others")
            onClicked: page.getNew()
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "edit-find"
            title: i18n("File search")
            subtitle: i18n("Which files can be found")
            onClicked: page.moduleClicked("@filesearch")
        }
        SettingCard {
            iconName: "internet-web-browser"
            title: i18n("Web search keywords")
            subtitle: i18n("Search sites with keywords like wp:")
            onClicked: page.moduleClicked("@webshortcuts")
        }
    }

    // ---- One plugin ------------------------------------------------------------------
    DeskSearchPlugin {
        visible: page.chosen !== null
        plugin: page.plugin
        isOn: page.chosen ? page.isOn(page.chosen) : false
        description: page.chosen ? page.chosen.description : ""
        onOpenPage: id => page.moduleClicked(id)
    }
}
