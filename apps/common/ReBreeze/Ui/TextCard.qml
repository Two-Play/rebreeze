/*
    A card with a text field. accepted(text) when the user is done
    (Enter or leaving the field) and the text changed.

    TextCard { title: i18n("Name"); text: x; placeholder: "…"; onAccepted: t => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

SettingCard {
    id: card
    // text: the inherited AbstractButton.text (FINAL in Qt 6.11, so not declared again)
    property string placeholder
    property bool password: false
    property real fieldWidth: Kirigami.Units.gridUnit * 14
    signal accepted(string text)
    chevron: false

    QQC2.TextField {
        id: field
        width: card.fieldWidth
        text: card.text
        placeholderText: card.placeholder
        echoMode: card.password ? TextInput.Password : TextInput.Normal
        onEditingFinished: if (text !== card.text) card.accepted(text)
        Accessible.name: card.title
    }
}
