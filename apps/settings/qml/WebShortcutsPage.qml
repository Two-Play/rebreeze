/*
    Own page "Web search keywords": type "dd:term" in the search or the
    address bar to search a site; the default search engine for plain
    words. kuriikwsfilterrc like the KDE module.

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
    area: "apps"
    title: i18n("Web search keywords")

    readonly property string rc: "kuriikwsfilterrc"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, "General", key, fallback);
    }
    function set(key, value) {
        Sys.write(rc, "General", key, value);
        Sys.emitSignal("/", "org.kde.KUriFilterPlugin", "configure");
    }
    readonly property var providers: Sys.searchProviders().sort((a, b) => a.name.localeCompare(b.name))
    readonly property bool enabled_: get("EnableWebShortcuts", true) === true
    readonly property string delimiter: String(get("KeywordDelimiter", ":"))
    property string query: ""
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        return q === "" ? providers.filter(p => preferred.indexOf(p.id) >= 0 || p.id === defaultEngine)
                        : providers.filter(p => p.name.toLowerCase().indexOf(q) >= 0 || p.keys.some(k => k.toLowerCase().indexOf(q) >= 0));
    }
    readonly property string defaultEngine: String(get("DefaultWebShortcut", "duckduckgo"))
    readonly property var preferred: String(get("PreferredWebShortcuts", "duckduckgo,wikipedia,google,youtube")).split(",").filter(s => s)

    SwitchCard {
        iconName: "edit-web-search"
        title: i18n("Use web search keywords")
        subtitle: i18n("For example %1 searches Wikipedia", "wp" + page.delimiter + "Plasma")
        isOn: page.enabled_
        onSwitched: on => page.set("EnableWebShortcuts", on)
    }
    ComboCard {
        enabled: page.enabled_
        iconName: "search"
        title: i18n("Search engine for plain words")
        model: [{ value: "", text: i18n("None") }].concat(page.providers.map(p => ({ value: p.id, text: p.name })))
        value: page.defaultEngine
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => page.set("DefaultWebShortcut", v)
    }
    ComboCard {
        enabled: page.enabled_
        iconName: "format-text-symbol"
        title: i18n("Character after the keyword")
        model: [{ value: ":", text: i18n("Colon (wp:term)") }, { value: " ", text: i18n("Space (wp term)") }]
        value: page.delimiter
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => page.set("KeywordDelimiter", v)
    }

    SectionLabel { text: i18n("Keywords") }
    QQC2.TextField {
        Layout.fillWidth: true
        placeholderText: i18n("Search for a site or a keyword")
        leftPadding: Kirigami.Units.gridUnit * 1.8
        onTextChanged: page.query = text
        Kirigami.Icon {
            anchors.left: parent.left
            anchors.leftMargin: Kirigami.Units.smallSpacing * 2
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.iconSizes.small
            height: width
            source: "search"
            isMask: true
            color: Style.subText
        }
        Accessible.name: placeholderText
    }
    Repeater {
        model: page.shown
        delegate: SwitchCard {
            required property var modelData
            iconName: "globe"
            title: modelData.name
            subtitle: modelData.keys.map(k => k + page.delimiter).join("  ")
            isOn: page.preferred.indexOf(modelData.id) >= 0
            onSwitched: on => page.set("PreferredWebShortcuts", (on ? page.preferred.concat([modelData.id]) : page.preferred.filter(p => p !== modelData.id)).join(","))
        }
    }
    QQC2.Label {
        text: page.query === "" ? i18n("Switched on: shown first in the search. Search to see all %1 sites.", page.providers.length) : ""
        visible: text !== ""
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Own keywords, changing addresses and the complete KDE module")
        onClicked: page.moduleClicked("kcm_webshortcuts")
    }
}
