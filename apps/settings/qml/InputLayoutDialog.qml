/*
    Dialog of the Keyboard page to add a keyboard layout or change one:
    the layout (with a search), its variant and the short label shown in
    the panel. chosen(layout, variant, label) when confirmed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

FormDialog {
    id: dialog

    // [{value, text}] of all layouts; {layout: [{value, text}]} of variants
    property var layouts: []
    property var variants: ({})
    // the model, for the preview
    property string model: "pc104"
    // editing an existing entry (layout cannot change then)
    property bool editing: false
    signal chosen(string layout, string variant, string label)

    acceptText: editing ? i18n("Save") : i18n("Add")
    acceptEnabled: layoutBox.currentIndex >= 0
    contentWidth: Kirigami.Units.gridUnit * 26

    function openFor(layout, variant, label) {
        search.text = "";
        layoutBox.currentIndex = Math.max(0, filtered.findIndex(l => l.value === layout));
        variantBox.currentIndex = Math.max(0, variantList.findIndex(v => v.value === variant));
        labelField.text = label || "";
        open();
    }

    readonly property var filtered: {
        const q = search.text.trim().toLowerCase();
        return q === "" ? layouts : layouts.filter(l => l.text.toLowerCase().indexOf(q) >= 0 || l.value.indexOf(q) === 0);
    }
    readonly property string layout: layoutBox.currentIndex >= 0 && layoutBox.currentIndex < filtered.length ? filtered[layoutBox.currentIndex].value : ""
    readonly property var variantList: [{ value: "", text: i18n("Default") }].concat(variants[layout] || [])

    onAccepted: chosen(layout, variantList[Math.max(0, variantBox.currentIndex)].value, labelField.text.trim())

    QQC2.TextField {
        id: search
        visible: !dialog.editing
        Layout.fillWidth: true
        placeholderText: i18n("Search layouts")
        onTextChanged: layoutBox.currentIndex = 0
        Accessible.name: placeholderText
    }
    QQC2.ComboBox {
        id: layoutBox
        enabled: !dialog.editing
        Layout.fillWidth: true
        model: dialog.filtered.map(l => l.text + "  (" + l.value + ")")
        onActivated: variantBox.currentIndex = 0
        Accessible.name: i18n("Layout")
    }
    QQC2.Label { text: i18n("Variant") }
    QQC2.ComboBox {
        id: variantBox
        Layout.fillWidth: true
        model: dialog.variantList.map(v => v.text)
        Accessible.name: i18n("Variant")
    }
    QQC2.Label { text: i18n("Short label in the panel") }
    RowLayout {
        Layout.fillWidth: true
        QQC2.TextField {
            id: labelField
            Layout.fillWidth: true
            maximumLength: 3
            placeholderText: dialog.layout
            Accessible.name: i18n("Short label in the panel")
        }
        QQC2.Button {
            text: i18n("Preview")
            icon.name: "view-preview"
            visible: Sys.hasProgram("tastenbrett")
            onClicked: Sys.start("tastenbrett", ["--model", dialog.model, "--layout", dialog.layout,
                                                 "--variant", dialog.variantList[Math.max(0, variantBox.currentIndex)].value])
        }
    }
}
