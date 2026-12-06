/*
    One window property a rule matches on (class, title, role, machine,
    tag): how it is compared (not at all, exactly, part of it, regular
    expression) and the text. A value detected from a window is offered
    with a button.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

SettingCard {
    id: card
    // match: 0 unimportant, 1 exact, 2 substring, 3 regular expression
    property int match: 0
    property string value
    // a detected value, offered when it differs from the text
    property string detected: ""
    signal edited(int match, string text)

    chevron: false
    subtitle: detected !== "" && detected !== value ? i18n("Detected: %1", detected) : ""

    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.Button {
            visible: card.detected !== "" && card.detected !== card.value
            text: i18n("Use")
            onClicked: card.edited(card.match === 0 ? 1 : card.match, card.detected)
        }
        QQC2.ComboBox {
            id: how
            wheelEnabled: false
            Layout.preferredWidth: Kirigami.Units.gridUnit * 9
            model: [i18n("Any"), i18n("Exactly"), i18n("Contains"), i18n("Regular expression")]
            currentIndex: card.match
            onActivated: index => card.edited(index, field.text)
            Accessible.name: i18n("How %1 is compared", card.title)
        }
        QQC2.TextField {
            id: field
            enabled: card.match > 0
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            text: card.value
            onEditingFinished: if (text !== card.value) card.edited(card.match, text)
            Accessible.name: card.title
        }
    }
}
