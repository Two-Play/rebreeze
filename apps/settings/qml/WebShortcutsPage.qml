/*
    Own page "Web search keywords" (replaces KDE's "Web Search Keywords"):
    type "wp:term" in the search or the address bar to search a site; the
    search engine for plain words; the preferred keywords (shown first)
    and whether only those are offered; adding, changing and deleting
    keywords with their address. kuriikwsfilterrc and the provider files
    like the KDE module, see AppsWeb.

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
        AppsWeb.notify();
    }
    readonly property var providers: { AppsWeb.revision; return AppsWeb.providers(); }
    readonly property bool enabled_: get("EnableWebShortcuts", true) === true
    readonly property string delimiter: String(get("KeywordDelimiter", ":"))
    property string query: ""
    property bool showAll: false
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        if (q !== "") return providers.filter(p => p.name.toLowerCase().indexOf(q) >= 0 || p.keys.some(k => k.toLowerCase().indexOf(q) >= 0));
        return showAll ? providers : providers.filter(p => preferred.indexOf(p.id) >= 0 || p.id === defaultEngine);
    }
    readonly property string defaultEngine: String(get("DefaultWebShortcut", "duckduckgo"))
    readonly property var preferred: {
        const v = get("PreferredWebShortcuts", "duckduckgo,wikipedia,google,youtube");
        return (Array.isArray(v) ? v : String(v).split(",")).filter(s => s);
    }

    SwitchCard {
        iconName: "internet-web-browser"
        title: i18n("Use web search keywords")
        subtitle: i18n("For example %1 searches Wikipedia", "wp" + page.delimiter + "Plasma")
        isOn: page.enabled_
        onSwitched: on => page.set("EnableWebShortcuts", on)
    }
    ComboCard {
        enabled: page.enabled_
        iconName: "search"
        title: i18n("Search engine for plain words")
        subtitle: i18n("Used when you type words without a keyword")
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
    SwitchCard {
        enabled: page.enabled_
        iconName: "starred-symbolic"
        title: i18n("Offer only the preferred keywords")
        subtitle: i18n("Where apps show a short list, for example for selected text")
        isOn: page.get("UsePreferredWebShortcutsOnly", false) === true
        onSwitched: on => page.set("UsePreferredWebShortcutsOnly", on)
    }

    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: i18n("Keywords"); Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Add keyword…")
            icon.name: "list-add"
            flat: true
            onClicked: editor.edit(null)
        }
    }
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
        delegate: SettingCard {
            id: row
            required property var modelData
            iconName: "globe"
            title: modelData.name + (modelData.id === page.defaultEngine ? "  ·  " + i18n("for plain words") : "")
            subtitle: modelData.keys.map(k => k + page.delimiter).join("  ")
            onClicked: editor.edit(modelData)
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.ToolButton {
                    icon.name: page.preferred.indexOf(row.modelData.id) >= 0 ? "starred-symbolic" : "non-starred-symbolic"
                    checkable: true
                    checked: page.preferred.indexOf(row.modelData.id) >= 0
                    onToggled: page.set("PreferredWebShortcuts", (checked ? page.preferred.concat([row.modelData.id]) : page.preferred.filter(p => p !== row.modelData.id)).join(","))
                    QQC2.ToolTip.text: checked ? i18n("Preferred: shown first") : i18n("Make preferred")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: i18n("Preferred")
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: { removeDialog.provider = row.modelData; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Delete")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: i18n("Delete %1", row.modelData.name)
                }
            }
        }
    }
    QQC2.Button {
        visible: page.query === ""
        text: page.showAll ? i18n("Show only preferred") : i18n("Show all %1 keywords", page.providers.length)
        flat: true
        onClicked: page.showAll = !page.showAll
    }

    AppsWebShortcutEditor {
        id: editor
        delimiter: page.delimiter
    }

    FormDialog {
        id: removeDialog
        property var provider: null
        title: i18n("Delete keyword")
        acceptText: i18n("Delete")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: {
            AppsWeb.remove(provider.id);
            if (page.preferred.indexOf(provider.id) >= 0) page.set("PreferredWebShortcuts", page.preferred.filter(p => p !== provider.id).join(","));
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.provider ? i18n("Delete the keywords of %1?", removeDialog.provider.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
