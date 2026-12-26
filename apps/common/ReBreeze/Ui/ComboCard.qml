/*
    A card with a drop-down list. model: [{text, value, icon}], value: the
    current value; activated(value) when the user picks another. icon
    (optional): a theme icon's name or a picture file, shown in the list
    and in the box.

    ComboCard {
        title: i18n("Web browser")
        model: [{ text: "Firefox", value: "firefox", icon: "firefox" }, …]
        value: x; onActivated: v => …
    }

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
    activeFocusOnTab: false   // the control inside is the tab stop
    readonly property int valueIndex: {
        for (let i = 0; i < card.model.length; ++i)
            if (card.model[i].value === card.value) return i;
        return -1;
    }
    // a Binding, not a plain currentIndex: choosing from the list sets
    // currentIndex from JS, which would break a plain binding for good
    Binding {
        target: combo
        property: "currentIndex"
        value: card.valueIndex
    }
    QQC2.ComboBox {
        id: combo
        wheelEnabled: false
        width: card.comboWidth
        model: card.model
        textRole: "text"
        valueRole: "value"
        // icons in the list (ReBreeze.Style; other styles have no iconRole)
        Component.onCompleted: if (combo.iconRole !== undefined) combo.iconRole = "icon"
        displayText: currentIndex >= 0 ? currentText : ""
        onActivated: index => card.activated(card.model[index].value)
        Accessible.name: card.title
    }
}
