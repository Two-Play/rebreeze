/*
    Asks which part of a repeating event a change or a deletion is for:
    only this one, this and the following ones, or all of them.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "scopeDialog"

    // "change" or "delete"
    property string kind: "change"
    property string scope: "one"
    // called with "one", "following" or "all"
    property var then: null

    function ask(what, callback) {
        kind = what;
        scope = "one";
        then = callback;
        open();
    }

    title: kind === "delete" ? i18n("Delete a repeating event") : i18n("Change a repeating event")
    acceptText: kind === "delete" ? i18n("Delete") : i18n("Change")
    acceptIcon: kind === "delete" ? "edit-delete" : "dialog-ok"
    contentWidth: Kirigami.Units.gridUnit * 20
    onAccepted: if (then) then(scope)
    onOpened: first.forceActiveFocus()

    Repeater {
        model: [{ value: "one", text: i18n("Only this event") },
                { value: "following", text: i18n("This and the following events") },
                { value: "all", text: i18n("All events of the series") }]
        QQC2.RadioButton {
            id: choice
            required property var modelData
            required property int index
            objectName: "scope-" + modelData.value
            text: modelData.text
            checked: dialog.scope === modelData.value
            onToggled: if (checked) dialog.scope = modelData.value
            Layout.fillWidth: true
            Component.onCompleted: if (index === 0) first.target = choice
        }
    }
    QtObject {
        id: first
        property Item target: null
        function forceActiveFocus() { if (target) target.forceActiveFocus(); }
    }
}
