/*
    A list option of an effect (a KConfig string list, kept as
    "a,b,c" with "\," for commas inside an entry): the entries with a
    remove button, a field to add one, and, where the effect can tell,
    a menu of the windows that are open right now (its window class or
    title is taken over).

    LookFxList { title: …; entries: […]; windows: () => [{cls, caption}]; onChange: list => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

ColumnLayout {
    id: root

    property string title
    property string subtitle
    property var entries: []
    // a function that gives the open windows [{cls, caption}], or null
    property var windows: null
    signal change(var list)

    spacing: 4
    Layout.fillWidth: true

    // "a\,b,c" → ["a,b", "c"]
    function parse(text) {
        const out = [];
        let cur = "";
        const s = String(text);
        for (let i = 0; i < s.length; ++i) {
            if (s[i] === "\\" && i + 1 < s.length) { cur += s[++i]; continue; }
            if (s[i] === ",") { out.push(cur); cur = ""; continue; }
            cur += s[i];
        }
        if (s !== "") out.push(cur);
        return out.filter(e => e !== "");
    }
    function add(text) {
        const t = String(text).trim();
        if (t === "" || root.entries.indexOf(t) >= 0) return;
        root.change(root.entries.concat([t]));
    }

    SettingCard {
        title: root.title
        subtitle: root.entries.length === 0 ? root.subtitle : root.entries.join(" · ")
        chevron: false
        Layout.fillWidth: true
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.TextField {
                id: field
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                placeholderText: i18n("Window class or title")
                onAccepted: { root.add(text); text = ""; }
                Accessible.name: root.title
            }
            QQC2.Button {
                icon.name: "list-add"
                enabled: field.text.trim() !== ""
                onClicked: { root.add(field.text); field.text = ""; }
                QQC2.ToolTip.text: i18n("Add")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
            QQC2.Button {
                visible: root.windows !== null
                icon.name: "window"
                onClicked: {
                    const list = root.windows ? root.windows() : [];
                    openMenu.popup(this, 0, height, list.length === 0
                        ? [{ id: "", text: i18n("No open windows found"), enabled: false }]
                        : list.map(w => ({ id: w.cls, text: w.caption !== "" ? w.caption + " (" + w.cls + ")" : w.cls })));
                }
                QQC2.ToolTip.text: i18n("Choose an open window")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
    }
    Repeater {
        model: root.entries
        delegate: SettingCard {
            required property string modelData
            required property int index
            Layout.leftMargin: Kirigami.Units.gridUnit * 2
            iconName: "window"
            title: modelData
            chevron: false
            QQC2.ToolButton {
                icon.name: "edit-delete"
                onClicked: { const l = root.entries.slice(); l.splice(index, 1); root.change(l); }
                QQC2.ToolTip.text: i18n("Remove")
                QQC2.ToolTip.visible: hovered
                Accessible.name: i18n("Remove %1", modelData)
            }
        }
    }
    NativeMenu {
        id: openMenu
        onTriggered: id => root.add(id)
    }
}
