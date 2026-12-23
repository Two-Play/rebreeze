/*
    Asks before something happens, or tells that something went wrong: a
    title, a sentence and the buttons. Built on FormDialog, so it looks like
    every other dialog of the ReBreeze apps.

    ConfirmDialog {
        id: ask
        title: i18n("Remove %1?", name)
        text: i18n("The app is removed from this computer.")
        acceptText: i18n("Remove"); acceptIcon: "edit-delete"; destructive: true
        onAccepted: …
    }
    ask.open()

    A message with only OK: cancelVisible: false. A third choice
    ("Discard"): otherText, onOther.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

FormDialog {
    id: dialog
    property string text

    contentWidth: Kirigami.Units.gridUnit * 21

    QQC2.Label {
        textFormat: Text.PlainText
        text: dialog.text
        color: Style.text
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
