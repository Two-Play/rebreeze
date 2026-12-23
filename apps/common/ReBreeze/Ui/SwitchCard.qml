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
    // the switch inside is the tab stop and the accessible control
    activeFocusOnTab: false
    onClicked: card.switched(!card.isOn)
    QQC2.Switch {
        id: sw
        checked: card.isOn
        // the owner decides: when it keeps isOn (failed, cancelled), the
        // switch goes back; the binding is renewed after every toggle
        onToggled: {
            card.switched(checked);
            checked = Qt.binding(() => card.isOn);
        }
        Accessible.name: card.title
    }
}
