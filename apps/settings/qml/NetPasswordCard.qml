/*
    A card with a password field that can show what was typed (the eye
    button of Kirigami's PasswordField); accepted(text) like TextCard (value: the current
    password).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

SettingCard {
    id: card
    property string value
    property string placeholder
    property real fieldWidth: Kirigami.Units.gridUnit * 14
    signal accepted(string text)
    chevron: false

    Kirigami.PasswordField {
        width: card.fieldWidth
        text: card.value
        placeholderText: card.placeholder
        onEditingFinished: {
            if (text === card.value) return;
            card.accepted(text);
            // a refused text must not stay in the field: show the stored value again
            text = Qt.binding(() => card.value);
        }
        Accessible.name: card.title
    }
}
