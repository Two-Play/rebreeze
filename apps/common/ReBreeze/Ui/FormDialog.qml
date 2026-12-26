/*
    A dialog in the ReBreeze look for small forms (a name, a few fields):
    title, the content in a column, and buttons. accepted() on the main
    button; acceptEnabled turns it off while the form is not valid.

    FormDialog {
        id: dlg; title: i18n("New activity"); acceptText: i18n("Create")
        onAccepted: …
        QQC2.TextField { … }
    }
    dlg.open()

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.Dialog {
    id: dialog
    default property alias content: column.data
    property string acceptText: i18n("OK")
    property string acceptIcon: "dialog-ok"
    property bool acceptEnabled: true
    // a red main button (removing, deleting)
    property bool destructive: false
    // a third button between the main one and Cancel ("Discard"): other()
    property string otherText: ""
    property string otherIcon: ""
    // without Cancel (a message that only needs OK)
    property bool cancelVisible: true
    signal other()
    // Popup.contentWidth (FINAL in Qt 6.11, so only given a value here)
    contentWidth: Kirigami.Units.gridUnit * 22

    parent: QQC2.Overlay.overlay
    anchors.centerIn: parent
    modal: true
    focus: true
    padding: Kirigami.Units.gridUnit
    topPadding: Kirigami.Units.largeSpacing

    background: Rectangle {
        radius: Style.radiusLarge
        color: Style.window
        border.color: Style.cardBorder
    }
    header: QQC2.Label {
        textFormat: Text.PlainText
        text: dialog.title
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
        font.weight: Font.DemiBold
        color: Style.text
        elide: Text.ElideRight
        padding: Kirigami.Units.gridUnit
        bottomPadding: 0
    }
    contentItem: ColumnLayout {
        id: column
        implicitWidth: dialog.contentWidth
        spacing: Kirigami.Units.largeSpacing
    }
    footer: QQC2.DialogButtonBox {
        id: buttons
        padding: Kirigami.Units.gridUnit
        topPadding: 0
        background: null
        QQC2.Button {
            id: acceptButton
            text: dialog.acceptText
            icon.name: dialog.acceptIcon
            enabled: dialog.acceptEnabled
            highlighted: !dialog.destructive
            palette.buttonText: dialog.destructive ? Style.negative : undefined
            QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole
        }
        QQC2.Button {
            id: otherButton
            text: dialog.otherText
            icon.name: dialog.otherIcon
            QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.DestructiveRole
            onClicked: {
                dialog.other();
                dialog.close();
            }
        }
        QQC2.Button {
            id: cancelButton
            text: i18n("Cancel")
            icon.name: "dialog-cancel"
            QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
        }
    }
    // Enter confirms (when it may), Escape cancels (Dialog does that)
    Keys.onReturnPressed: event => confirm(event)
    Keys.onEnterPressed: event => confirm(event)
    function confirm(event) {
        if (!acceptEnabled || destructive) return;   // a destructive step needs a deliberate click
        event.accepted = true;
        acceptButton.clicked();   // the button box then accepts the dialog
    }
    // first focus: Cancel for a destructive dialog, else the main button,
    // unless the content already took the focus (a text field)
    onOpened: {
        const win = column.Window.window;
        const item = win ? win.activeFocusItem : null;
        for (let p = item; p; p = p.parent)
            if (p === column) return;
        if (destructive && cancelVisible) cancelButton.forceActiveFocus();
        else acceptButton.forceActiveFocus();
    }
    // the button box shows every child, also invisible ones: take out the
    // buttons this dialog does not use
    Component.onCompleted: {
        if (otherText === "") buttons.removeItem(otherButton);
        if (!cancelVisible) buttons.removeItem(cancelButton);
    }
}
