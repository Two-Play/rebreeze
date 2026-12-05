/*
    Own page "Keyboard shortcuts": the global shortcuts of the system and
    the apps, grouped by app, with a search over all of them. Click the
    key field and press the new keys; a changed shortcut can be put back
    to its default. Talks to kglobalaccel like the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import ReBreeze.Settings

OwnPage {
    id: page
    area: "workspace"
    title: i18n("Keyboard shortcuts")

    property int tick: 0
    readonly property var all: { page.tick; return Sys.shortcuts().sort((a, b) => a.componentName.localeCompare(b.componentName) || a.name.localeCompare(b.name)); }
    // [{component, name, count}] sorted by name
    readonly property var components: {
        const map = {};
        for (const s of all) {
            if (!map[s.component]) map[s.component] = { component: s.component, name: s.componentName, count: 0, changed: 0 };
            map[s.component].count++;
            if (s.keys.join() !== s.defaults.join()) map[s.component].changed++;
        }
        return Object.values(map).sort((a, b) => a.name.localeCompare(b.name));
    }
    property string component: ""
    property string query: ""
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        if (q !== "")
            return all.filter(s => s.name.toLowerCase().indexOf(q) >= 0 || s.componentName.toLowerCase().indexOf(q) >= 0
                               || s.keys.some(k => k.toLowerCase().indexOf(q) >= 0)).slice(0, 80);
        return component === "" ? [] : all.filter(s => s.component === component);
    }
    function set(s, keys) {
        Sys.setShortcut(s.component, s.action, keys);
        page.tick++;
    }

    QQC2.TextField {
        id: search
        Layout.fillWidth: true
        placeholderText: i18n("Search for an action or keys")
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

    // ---- Apps (no search, nothing chosen) ------------------------------
    SectionLabel {
        visible: page.query === "" && page.component === ""
        text: i18n("Apps and system parts")
    }
    Repeater {
        model: page.query === "" && page.component === "" ? page.components : []
        delegate: SettingCard {
            required property var modelData
            iconName: "input-keyboard"
            title: modelData.name
            subtitle: modelData.changed > 0 ? i18np("1 shortcut", "%1 shortcuts", modelData.count) + " · " + i18np("1 changed", "%1 changed", modelData.changed)
                                             : i18np("1 shortcut", "%1 shortcuts", modelData.count)
            onClicked: page.component = modelData.component
        }
    }

    // ---- One app or the search result ----------------------------------
    RowLayout {
        visible: page.query === "" && page.component !== ""
        Layout.topMargin: Kirigami.Units.largeSpacing
        QQC2.ToolButton {
            icon.name: "go-previous"
            onClicked: page.component = ""
            Accessible.name: i18n("Back to all apps")
        }
        Kirigami.Heading {
            level: 3
            text: { const c = page.components.find(c => c.component === page.component); return c ? c.name : ""; }
            Layout.fillWidth: true
        }
    }
    QQC2.Label {
        visible: page.query !== "" && page.shown.length === 0
        text: i18n("No shortcut found.")
        color: Style.subText
    }
    Repeater {
        model: page.shown
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property bool changed: modelData.keys.join() !== modelData.defaults.join()
            iconName: "input-keyboard"
            maskIcon: true
            title: modelData.name
            subtitle: {
                const parts = [];
                if (page.query !== "") parts.push(modelData.componentName);
                if (modelData.keys.length > 1) parts.push(i18n("Also: %1", modelData.keys.slice(1).map(k => Sys.keyText(k)).join(", ")));
                if (changed) parts.push(modelData.defaults.length > 0 ? i18n("Default: %1", modelData.defaults.map(k => Sys.keyText(k)).join(", ")) : i18n("Default: none"));
                return parts.join(" · ");
            }
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                KQuickControls.KeySequenceItem {
                    keySequence: row.modelData.keys.length > 0 ? row.modelData.keys[0] : ""
                    showCancelButton: true
                    modifierlessAllowed: false
                    checkForConflictsAgainst: KQuickControls.ShortcutType.GlobalShortcuts | KQuickControls.ShortcutType.StandardShortcuts
                    // only the first keys change here; further ones stay
                    onKeySequenceModified: page.set(row.modelData, [Sys.keyPortable(keySequence)].concat(row.modelData.keys.slice(1)).filter(k => k !== ""))
                }
                QQC2.ToolButton {
                    visible: row.changed
                    icon.name: "edit-undo"
                    onClicked: page.set(row.modelData, row.modelData.defaults)
                    QQC2.ToolTip.text: i18n("Back to default")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Shortcuts of single apps, several keys per action, import and export")
        onClicked: page.moduleClicked("kcm_keys")
    }
}
