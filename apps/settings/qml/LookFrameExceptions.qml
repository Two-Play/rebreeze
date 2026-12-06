/*
    Breeze's settings for certain windows ("window-specific overrides"):
    a list of rules, each matching windows by class or title (a regular
    expression), that hide the title bar or give them their own border
    size. Kept as [Windeco Exception N] groups in breezerc, numbered in
    order, like the Breeze frame module does.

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

    spacing: 4
    Layout.fillWidth: true

    readonly property var borderSizes: ["BorderNone", "BorderNoSides", "BorderTiny", "BorderNormal", "BorderLarge", "BorderVeryLarge", "BorderHuge", "BorderVeryHuge", "BorderOversized"]
    readonly property var borderNames: [i18n("No borders"), i18n("No side borders"), i18n("Tiny"), i18n("Normal"), i18n("Large"), i18n("Very large"), i18n("Huge"), i18n("Very huge"), i18n("Oversized")]
    // [{type, pattern, hideTitleBar, border (index or -1), enabled}]
    readonly property var rules: {
        Sys.revision;
        const out = [];
        const names = Sys.groups("breezerc").filter(g => /^Windeco Exception \d+$/.test(g))
            .sort((a, b) => Number(a.split(" ").pop()) - Number(b.split(" ").pop()));
        for (const g of names) {
            const type = String(Sys.read("breezerc", g, "ExceptionType", "0"));
            const border = String(Sys.read("breezerc", g, "BorderSize", "0"));
            const mask = Number(Sys.read("breezerc", g, "Mask", 0));
            out.push({
                type: type === "1" || type === "ExceptionWindowTitle" ? 1 : 0,
                pattern: String(Sys.read("breezerc", g, "ExceptionPattern", "")),
                hideTitleBar: Sys.read("breezerc", g, "HideTitleBar", false) === true,
                border: (mask & 16) ? (/^\d+$/.test(border) ? Number(border) : Math.max(0, root.borderSizes.indexOf(border))) : -1,
                enabled: Sys.read("breezerc", g, "Enabled", true) === true
            });
        }
        return out;
    }
    // writes the whole list at once, numbered again from 0
    function save(list) {
        const groups = {};
        for (const g of Sys.groups("breezerc")) if (/^Windeco Exception \d+$/.test(g)) groups[g] = null;
        list.forEach((r, i) => {
            groups["Windeco Exception " + i] = {
                ExceptionType: r.type, ExceptionPattern: r.pattern, HideTitleBar: r.hideTitleBar,
                BorderSize: r.border < 0 ? 0 : r.border, Mask: r.border < 0 ? 0 : 16, Enabled: r.enabled
            };
        });
        Sys.writeAll("breezerc", groups);
        Sys.emitSignal("/BreezeDecoration", "org.kde.Breeze.Style", "reparseConfiguration");
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }
    function replace(index, rule) {
        const list = rules.slice();
        if (index < 0) list.push(rule); else list[index] = rule;
        save(list);
    }

    QQC2.Label {
        text: i18n("Windows that match a rule get its settings instead of the general ones. The pattern is a regular expression.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: root.rules
        delegate: SettingCard {
            required property var modelData
            required property int index
            iconName: modelData.type === 1 ? "window" : "application-x-executable"
            title: modelData.pattern || i18n("(no pattern)")
            subtitle: [modelData.type === 1 ? i18n("Window title") : i18n("Window class"),
                       modelData.hideTitleBar ? i18n("no title bar") : "",
                       modelData.border >= 0 ? root.borderNames[modelData.border] : ""].filter(s => s !== "").join(" · ")
            onClicked: editor.edit(index, modelData)
            RowLayout {
                spacing: 0
                QQC2.Switch {
                    checked: modelData.enabled
                    onToggled: { const r = Object.assign({}, modelData); r.enabled = checked; root.replace(index, r); }
                    Accessible.name: i18n("Use this rule")
                }
                QQC2.ToolButton {
                    icon.name: "arrow-up"
                    enabled: index > 0
                    onClicked: { const l = root.rules.slice(); l.splice(index - 1, 0, l.splice(index, 1)[0]); root.save(l); }
                    Accessible.name: i18n("Move up")
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: { const l = root.rules.slice(); l.splice(index, 1); root.save(l); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        objectName: "addException"
        iconName: "list-add"
        title: i18n("Add a rule")
        onClicked: editor.edit(-1, { type: 0, pattern: "", hideTitleBar: false, border: -1, enabled: true })
    }

    FormDialog {
        id: editor
        property int index: -1
        function edit(i, rule) {
            index = i;
            typeBox.currentIndex = rule.type;
            pattern.text = rule.pattern;
            hide.checked = rule.hideTitleBar;
            borderBox.currentIndex = rule.border + 1;
            open();
        }
        title: index < 0 ? i18n("New rule") : i18n("Edit rule")
        acceptText: i18n("Save")
        acceptEnabled: pattern.text.trim() !== ""
        onAccepted: root.replace(index, { type: typeBox.currentIndex, pattern: pattern.text.trim(), hideTitleBar: hide.checked,
                                          border: borderBox.currentIndex - 1, enabled: index < 0 ? true : root.rules[index].enabled })
        QQC2.ComboBox {
            id: typeBox
            model: [i18n("Window class (the app)"), i18n("Window title")]
            Layout.fillWidth: true
            Accessible.name: i18n("Match by")
        }
        QQC2.TextField {
            id: pattern
            placeholderText: i18n("Pattern, e.g. firefox")
            Layout.fillWidth: true
            Accessible.name: i18n("Pattern")
        }
        QQC2.CheckBox { id: hide; text: i18n("Hide the title bar") }
        QQC2.ComboBox {
            id: borderBox
            model: [i18n("Border size as usual")].concat(root.borderNames)
            Layout.fillWidth: true
            Accessible.name: i18n("Border size")
        }
    }
}
