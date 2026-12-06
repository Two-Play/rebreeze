/*
    One property a window rule sets (keep above, size, opacity …): the
    value in the editor its type needs, how strongly the rule applies it
    (KWin's policies) and removing it from the rule.

    prop: {key, label, icon, type ("bool", "string", "option", "list",
    "percent", "point", "size", "shortcut"), policy ("set" or "force"),
    options: [{value, text}]}; value: the text in kwinrulesrc.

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
    id: card
    required property var prop
    property string value
    property int policy: 2
    signal edited(string value)
    signal policyEdited(int policy)
    signal removed()

    // KWin's rule policies: 1 do not affect, 2 force, 3 apply initially,
    // 4 remember, 5 apply now, 6 force temporarily
    readonly property var policies: prop.policy === "set" ? [
        { value: 1, text: i18n("Leave alone") },
        { value: 3, text: i18n("When it opens") },
        { value: 4, text: i18n("Remember last") },
        { value: 2, text: i18n("Always") },
        { value: 5, text: i18n("Now, once") },
        { value: 6, text: i18n("Until it closes") }
    ] : [
        { value: 1, text: i18n("Leave alone") },
        { value: 2, text: i18n("Always") },
        { value: 6, text: i18n("Until it closes") }
    ]
    readonly property var pair: value.split(",").map(n => parseInt(n) || 0)

    iconName: prop.icon || ""
    title: prop.label
    subtitle: ({
        1: i18n("The rule does not change it"),
        2: i18n("Always set, the app cannot change it"),
        3: i18n("Set when the window opens"),
        4: i18n("The last value is kept for the next time"),
        5: i18n("Set once on saving, then the rule removes it"),
        6: i18n("Set until the window is hidden, then the rule removes it")
    })[policy] || ""
    chevron: false

    RowLayout {
        spacing: Kirigami.Units.smallSpacing

        // ---- the value -------------------------------------------------
        QQC2.Switch {
            visible: card.prop.type === "bool"
            enabled: card.policy !== 1
            checked: card.value === "true"
            onToggled: card.edited(checked ? "true" : "false")
            Accessible.name: card.title
        }
        QQC2.TextField {
            visible: card.prop.type === "string"
            enabled: card.policy !== 1
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
            text: card.value
            onEditingFinished: if (text !== card.value) card.edited(text)
            Accessible.name: card.title
        }
        QQC2.ComboBox {
            visible: card.prop.type === "option"
            enabled: card.policy !== 1
            wheelEnabled: false
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
            model: card.prop.options || []
            textRole: "text"
            currentIndex: (card.prop.options || []).findIndex(o => String(o.value) === card.value)
            displayText: currentIndex >= 0 ? currentText : card.value
            onActivated: index => card.edited(String(card.prop.options[index].value))
            Accessible.name: card.title
        }
        QQC2.Button {
            id: listButton
            visible: card.prop.type === "list"
            enabled: card.policy !== 1
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
            // the first option stands for all of them (an empty list)
            readonly property var chosen: card.value.split(",").filter(v => v !== "")
            text: {
                const opts = card.prop.options || [];
                if (chosen.length === 0 || (opts.length > 0 && chosen.indexOf(String(opts[0].value)) >= 0 && opts[0].all)) return opts.length > 0 ? opts[0].text : "";
                return chosen.map(c => (opts.find(o => String(o.value) === c) || { text: c }).text).join(", ");
            }
            onClicked: listPopup.open()
            QQC2.Popup {
                id: listPopup
                y: listButton.height
                padding: Kirigami.Units.smallSpacing
                ColumnLayout {
                    spacing: 0
                    Repeater {
                        model: card.prop.type === "list" ? card.prop.options : []
                        delegate: QQC2.CheckBox {
                            required property var modelData
                            required property int index
                            text: modelData.text
                            checked: modelData.all ? listButton.chosen.length === 0 || listButton.chosen.indexOf(String(modelData.value)) >= 0
                                                   : listButton.chosen.indexOf(String(modelData.value)) >= 0
                            onToggled: {
                                if (modelData.all) {
                                    card.edited(modelData.value === "" ? "" : String(modelData.value));
                                    return;
                                }
                                const allValue = card.prop.options.filter(o => o.all).map(o => String(o.value));
                                let next = listButton.chosen.filter(c => allValue.indexOf(c) < 0 && c !== String(modelData.value));
                                if (checked) next.push(String(modelData.value));
                                card.edited(next.join(","));
                            }
                        }
                    }
                }
            }
        }
        QQC2.SpinBox {
            visible: card.prop.type === "percent"
            enabled: card.policy !== 1
            from: 0
            to: 100
            editable: true
            value: parseInt(card.value) || 0
            textFromValue: v => v + " %"
            valueFromText: t => parseInt(t) || 0
            onValueModified: card.edited(String(value))
            Accessible.name: card.title
            WheelGuard {}
        }
        Repeater {
            // x and y, or width and height
            model: card.prop.type === "point" || card.prop.type === "size" ? 2 : 0
            delegate: QQC2.SpinBox {
                required property int index
                enabled: card.policy !== 1
                from: card.prop.type === "point" ? -10000 : 0
                to: 20000
                editable: true
                value: card.pair[index] || 0
                Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                onValueModified: {
                    const p = [card.pair[0] || 0, card.pair[1] || 0];
                    p[index] = value;
                    card.edited(p.join(","));
                }
                Accessible.name: card.prop.type === "point" ? (index === 0 ? i18n("Horizontal position") : i18n("Vertical position"))
                                                            : (index === 0 ? i18n("Width") : i18n("Height"))
                WheelGuard {}
            }
        }
        KQuickControls.KeySequenceItem {
            visible: card.prop.type === "shortcut"
            enabled: card.policy !== 1
            keySequence: card.value
            showCancelButton: true
            modifierlessAllowed: false
            onKeySequenceModified: card.edited(Sys.keyPortable(keySequence))
        }

        // ---- how it applies --------------------------------------------
        QQC2.ComboBox {
            wheelEnabled: false
            Layout.preferredWidth: Kirigami.Units.gridUnit * 8
            model: card.policies
            textRole: "text"
            currentIndex: card.policies.findIndex(p => p.value === card.policy)
            onActivated: index => card.policyEdited(card.policies[index].value)
            Accessible.name: i18n("When %1 applies", card.title)
        }
        QQC2.ToolButton {
            icon.name: "edit-delete-remove"
            onClicked: card.removed()
            QQC2.ToolTip.text: i18n("Remove from the rule")
            QQC2.ToolTip.visible: hovered
            Accessible.name: QQC2.ToolTip.text
        }
    }
}
