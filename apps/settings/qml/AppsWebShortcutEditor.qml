/*
    Dialog to add or change a web search keyword: name, the address with
    \{@} where the search goes, the keywords and the character set.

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
    property var provider: null
    property string delimiter: ":"
    readonly property var keys: keysField.text.split(",").map(k => k.trim()).filter(k => k !== "")
    readonly property string clash: {
        for (const k of keys) {
            const other = AppsWeb.keyUsedBy(k, provider ? provider.id : "");
            if (other !== "") return i18n("The keyword %1 is already used by %2.", k, other);
        }
        return "";
    }
    readonly property bool hasPlaceholder: /\\\{[^}]*\}/.test(queryField.text)

    function edit(p) {
        provider = p;
        open();
    }

    title: provider ? i18n("Change keyword") : i18n("Add keyword")
    acceptText: i18n("Save")
    acceptEnabled: nameField.text.trim() !== "" && queryField.text.trim() !== "" && keys.length > 0 && clash === ""
    contentWidth: Kirigami.Units.gridUnit * 26
    onAboutToShow: {
        nameField.text = provider ? provider.name : "";
        queryField.text = provider ? provider.query : "";
        keysField.text = provider ? provider.keys.join(", ") : "";
        const sets = [""].concat(AppsWeb.charsets());
        charsetBox.model = sets.map(s => s === "" ? i18n("Default") : s);
        charsetBox.currentIndex = Math.max(0, provider ? sets.indexOf(provider.charset || "") : 0);
        charsetBox.sets = sets;
        nameField.forceActiveFocus();
    }
    onAccepted: AppsWeb.save(provider ? provider.id : "", nameField.text.trim(), keys, queryField.text.trim(), charsetBox.sets[charsetBox.currentIndex] || "")

    QQC2.Label { text: i18n("Name of the site") }
    QQC2.TextField { id: nameField; Layout.fillWidth: true }
    QQC2.Label { text: i18n("Address of the search") }
    RowLayout {
        Layout.fillWidth: true
        QQC2.TextField {
            id: queryField
            Layout.fillWidth: true
            placeholderText: "https://example.com/search?q=\\{@}"
            Accessible.name: i18n("Address of the search")
        }
        QQC2.Button {
            text: "\\{@}"
            onClicked: { queryField.insert(queryField.cursorPosition, "\\{@}"); queryField.forceActiveFocus(); }
            QQC2.ToolTip.text: i18n("Insert the place for the search words")
            QQC2.ToolTip.visible: hovered
            Accessible.name: QQC2.ToolTip.text
        }
    }
    QQC2.Label {
        visible: queryField.text.trim() !== "" && !dialog.hasPlaceholder
        text: i18n("The address has no \\{@} for the search words.")
        color: Style.neutral
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    QQC2.Label { text: i18n("Keywords, separated by commas") }
    QQC2.TextField { id: keysField; Layout.fillWidth: true; placeholderText: "ex, example" }
    QQC2.Label {
        text: dialog.clash !== "" ? dialog.clash : (dialog.keys.length > 0 ? i18n("Type for example %1", dialog.keys[0] + dialog.delimiter + i18n("words")) : "")
        visible: text !== ""
        color: dialog.clash !== "" ? Style.negative : Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    QQC2.Label { text: i18n("Character set") }
    QQC2.ComboBox {
        id: charsetBox
        property var sets: []
        Layout.fillWidth: true
    }
}
