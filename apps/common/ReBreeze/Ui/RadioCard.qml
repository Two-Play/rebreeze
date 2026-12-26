/*
    A choice between a few options shown at once, as a card with one row
    per option and a round mark (better than a list when the options need
    a line of explanation). model: [{value, text, subtitle}].

    RadioCard { title: i18n("Focus"); model: […]; value: x; onActivated: v => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: card
    property string iconName
    property string title
    property string subtitle
    property var model: []
    property var value
    signal activated(var value)

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    radius: Style.radius
    color: Style.card
    border.color: Style.cardBorder

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 0
        SettingCard {
            visible: card.title !== ""
            flat: true
            chevron: false
            enabled: false
            iconName: card.iconName
            title: card.title
            subtitle: card.subtitle
            opacity: 1
        }
        Repeater {
            model: card.model
            SettingCard {
                id: option
                required property var modelData
                nested: card.title !== ""
                flat: card.title === ""
                chevron: false
                // the radio button inside is the tab stop and the accessible control
                activeFocusOnTab: false
                Accessible.ignored: true
                title: modelData.text
                subtitle: modelData.subtitle || ""
                onClicked: if (card.value !== modelData.value) card.activated(modelData.value)
                QQC2.RadioButton {
                    checked: card.value === option.modelData.value
                    onClicked: if (card.value !== option.modelData.value) card.activated(option.modelData.value)
                    Accessible.name: option.title
                }
            }
        }
    }
}
