/*
    A card with a drop-down list. model: [{text, value}], value: the
    current value; activated(value) when the user picks another.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

SettingCard {
    id: card
    property var model: []
    property var value
    property real comboWidth: Kirigami.Units.gridUnit * 11
    signal activated(var value)
    chevron: false
    QQC2.ComboBox {
        wheelEnabled: false
        width: card.comboWidth
        model: card.model
        textRole: "text"
        valueRole: "value"
        currentIndex: {
            for (let i = 0; i < card.model.length; ++i)
                if (card.model[i].value === card.value) return i;
            return -1;
        }
        displayText: currentIndex >= 0 ? currentText : ""
        onActivated: index => card.activated(card.model[index].value)
        Accessible.name: card.title
    }
}
