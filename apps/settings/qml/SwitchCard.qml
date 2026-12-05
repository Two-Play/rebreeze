/*
    A card with a switch; a click anywhere on the card toggles it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2

SettingCard {
    id: card
    property bool isOn
    signal switched(bool on)
    chevron: false
    onClicked: card.switched(!card.isOn)
    QQC2.Switch {
        checked: card.isOn
        onToggled: card.switched(checked)
        Accessible.name: card.title
    }
}
