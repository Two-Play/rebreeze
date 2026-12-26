/*
    Messages and dialogs: notices on a page, forms and questions in
    dialogs.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ScrollPage {
    id: page

    property string result: ""
    property bool fixed: false

    PageTitle {
        title: i18n("Messages and dialogs")
        subtitle: i18n("Telling what happened, and asking before something happens")
    }

    Sample {
        title: "Notice"
        description: i18n("A short message inside a page on a tinted card: info, positive, warning or error. An optional bold title, and a button that acts on it.")
        code: `
            Notice { type: "warning"; text: i18n("…"); actionText: i18n("Fix"); onAction: … }
            Notice { type: "error"; title: i18n("Memory almost full"); text: i18n("Close apps …") }`
        Notice {
            type: "info"
            text: i18n("Updates are searched for once a day.")
        }
        Notice {
            type: "positive"
            title: i18n("Everything is up to date")
            text: i18n("Last checked a minute ago.")
        }
        Notice {
            objectName: "warningNotice"
            type: "warning"
            visible: !page.fixed
            text: i18n("Two file types still open with another app.")
            actionText: i18n("Fix")
            onAction: page.fixed = true
        }
        Notice {
            type: "error"
            title: i18n("Memory almost full")
            text: i18n("Close apps you do not need, or the system may become slow.")
            actionText: i18n("Show apps")
        }
    }

    Sample {
        title: "FormDialog"
        description: i18n("A dialog in the ReBreeze look for small forms: title, the fields in a column, buttons. acceptEnabled turns the main button off while the form is not valid.")
        code: `
            FormDialog {
                id: dlg; title: i18n("New activity"); acceptText: i18n("Create")
                acceptEnabled: nameField.text.trim() !== ""
                onAccepted: …
                TextField { id: nameField; placeholderText: i18n("Name") }
            }
            dlg.open()`
        row: true
        QQC2.Button {
            objectName: "openForm"
            text: i18n("New activity…")
            icon.name: "list-add"
            onClicked: form.open()
        }
        QQC2.Label { text: page.result; color: Style.subText }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "ConfirmDialog"
        description: i18n("Asks before something happens, or tells that something went wrong. destructive: a red main button. cancelVisible: false for a message with only OK; otherText for a third choice.")
        code: `
            ConfirmDialog {
                id: ask
                title: i18n("Remove %1?", name)
                text: i18n("The app is removed from this computer.")
                acceptText: i18n("Remove"); acceptIcon: "edit-delete"; destructive: true
                onAccepted: …
            }`
        row: true
        QQC2.Button {
            objectName: "openConfirm"
            text: i18n("Remove app…")
            icon.name: "edit-delete"
            onClicked: removeDialog.open()
        }
        QQC2.Button {
            text: i18n("Close document…")
            icon.name: "document-close"
            onClicked: saveDialog.open()
        }
        QQC2.Button {
            text: i18n("Show an error")
            icon.name: "dialog-error"
            onClicked: errorDialog.open()
        }
        Item { Layout.fillWidth: true }
    }

    // ---- the dialogs ------------------------------------------------------
    FormDialog {
        id: form
        objectName: "formDialog"
        title: i18n("New activity")
        acceptText: i18n("Create")
        acceptIcon: "list-add"
        acceptEnabled: nameField.text.trim() !== ""
        onAccepted: page.result = i18n("Created “%1”", nameField.text.trim())
        onOpened: nameField.forceActiveFocus()
        QQC2.Label { text: i18n("Name"); color: Style.text }
        QQC2.TextField {
            id: nameField
            placeholderText: i18n("For example: Work")
            Layout.fillWidth: true
        }
        QQC2.CheckBox { text: i18n("Switch to it now"); checked: true }
    }
    ConfirmDialog {
        id: removeDialog
        objectName: "confirmDialog"
        title: i18n("Remove Test App?")
        text: i18n("The app is removed from this computer. Its settings stay, so it is set up again when you install it later.")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: page.result = i18n("Removed")
        onRejected: page.result = i18n("Kept")
    }
    ConfirmDialog {
        id: saveDialog
        title: i18n("Save the changes?")
        text: i18n("“Notes.txt” has changes that are not saved yet.")
        acceptText: i18n("Save")
        acceptIcon: "document-save"
        otherText: i18n("Discard")
        otherIcon: "edit-delete-remove"
        onAccepted: page.result = i18n("Saved")
        onOther: page.result = i18n("Discarded")
    }
    ConfirmDialog {
        id: errorDialog
        title: i18n("Could not connect")
        text: i18n("The server did not answer. Check the network and try again.")
        cancelVisible: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
