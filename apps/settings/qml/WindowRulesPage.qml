/*
    Own page "Window rules": the rules KWin applies to certain windows,
    a simple way to add a common one (keep on top, open maximised, no
    title bar, not in the taskbar) and removing rules. Rules live in
    kwinrulesrc like in the KDE module, which stays for detailed editing.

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
    title: i18n("Window rules")

    readonly property string file: "kwinrulesrc"
    // KWin 6.8 keeps the list as "Order" (older: "rules" and "count")
    readonly property var ids: {
        Sys.revision;
        const order = String(Sys.read(file, "General", "Order", ""));
        return (order !== "" ? order : String(Sys.read(file, "General", "rules", ""))).split(",").filter(r => r !== "");
    }
    // what a rule can do in the simple form: [label, {key: value}]
    readonly property var actions: [
        [i18n("Keep above other windows"), { above: true, aboverule: 2 }],
        [i18n("Open maximised"), { maximizehoriz: true, maximizehorizrule: 3, maximizevert: true, maximizevertrule: 3 }],
        [i18n("No title bar and frame"), { decorationpolicy: "none", decorationpolicyrule: 2 }],
        [i18n("Not in the taskbar"), { skiptaskbar: true, skiptaskbarrule: 2 }]
    ]
    // the readable effects of a rule
    function effects(id) {
        const out = [];
        for (const a of actions) {
            const keys = Object.keys(a[1]).filter(k => !k.endsWith("rule"));
            if (keys.every(k => String(Sys.read(file, id, k, "")) === String(a[1][k]) && Number(Sys.read(file, id, k + "rule", 0)) > 1)) out.push(a[0]);
        }
        return out;
    }
    function matchText(id) {
        const cls = String(Sys.read(file, id, "wmclass", ""));
        const title = String(Sys.read(file, id, "title", ""));
        const parts = [];
        if (cls) parts.push(i18n("App: %1", cls));
        if (title) parts.push(i18n("Title: %1", title));
        return parts.join(" · ") || i18n("All windows");
    }
    function reload() {
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    function addRule(description, wmclass, chosen) {
        const id = "rebreeze-" + Date.now().toString(16);
        const rule = { Description: description || wmclass, wmclass: wmclass, wmclassmatch: 2 /* part of the class */, wmclasscomplete: false };
        for (const i of chosen)
            for (const k in actions[i][1]) rule[k] = actions[i][1][k];
        const list = ids.concat([id]);
        // one write: KWin rewrites this file when it notices a change
        const groups = { General: { Order: list.join(",") } };
        groups[id] = rule;
        Sys.writeAll(file, groups);
        reload();
        return id;
    }
    function removeRule(id) {
        const list = ids.filter(r => r !== id);
        const groups = { General: { Order: list.join(",") } };
        groups[id] = null;
        Sys.writeAll(file, groups);
        reload();
    }

    SettingCard {
        iconName: "list-add"
        title: i18n("Add a rule")
        subtitle: i18n("For example: always keep an app on top")
        onClicked: addDialog.open()
    }

    SectionLabel { text: i18n("Rules") }
    QQC2.Label {
        visible: page.ids.length === 0
        text: i18n("There are no window rules yet.")
        color: Style.subText
    }
    Repeater {
        model: page.ids
        delegate: SettingCard {
            id: card
            required property string modelData
            iconName: "window"
            title: { Sys.revision; return String(Sys.read(page.file, modelData, "Description", "")) || modelData; }
            subtitle: { Sys.revision; return [page.matchText(modelData)].concat(page.effects(modelData)).join(" · "); }
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    text: i18n("Edit")
                    onClicked: page.moduleClicked("kcm_kwinrules")
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: page.removeRule(card.modelData)
                    QQC2.ToolTip.text: i18n("Remove rule")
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
        subtitle: i18n("Every window property, detecting a window and the complete KDE module")
        onClicked: page.moduleClicked("kcm_kwinrules")
    }

    QQC2.Dialog {
        id: addDialog
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: i18n("Add a rule")
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onOpened: { appField.text = ""; nameField.text = ""; for (let i = 0; i < checks.count; ++i) checks.itemAt(i).checked = false; appField.forceActiveFocus(); }
        onAccepted: {
            const chosen = [];
            for (let i = 0; i < checks.count; ++i) if (checks.itemAt(i).checked) chosen.push(i);
            if (appField.text.trim() !== "" && chosen.length > 0) page.addRule(nameField.text.trim(), appField.text.trim(), chosen);
        }
        ColumnLayout {
            width: Kirigami.Units.gridUnit * 20
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label { text: i18n("App (part of the window class, e.g. firefox)") }
            QQC2.TextField { id: appField; Layout.fillWidth: true }
            QQC2.Label { text: i18n("Name of the rule (optional)") }
            QQC2.TextField { id: nameField; Layout.fillWidth: true }
            QQC2.Label { text: i18n("What should happen"); Layout.topMargin: Kirigami.Units.smallSpacing }
            Repeater {
                id: checks
                model: page.actions
                delegate: QQC2.CheckBox { required property var modelData; text: modelData[0] }
            }
        }
    }
}
