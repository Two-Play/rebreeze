/*
    A card with a number field and arrows. changed(value) on every
    change by the user; suffix is shown after the number (" ms", " px").

    SpinCard { title: i18n("Delay"); from: 100; to: 5000; value: x; suffix: " ms"; onChanged: v => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

SettingCard {
    id: card
    property int from: 0
    property int to: 100
    property int stepSize: 1
    property int value
    property string suffix: ""
    property real fieldWidth: Kirigami.Units.gridUnit * 7
    signal changed(int value)
    chevron: false
    activeFocusOnTab: false   // the control inside is the tab stop

    QQC2.SpinBox {
        WheelGuard {}
        width: card.fieldWidth
        from: card.from
        to: card.to
        stepSize: card.stepSize
        value: card.value
        editable: true
        textFromValue: (v, locale) => Number(v).toLocaleString(locale, "f", 0) + card.suffix
        valueFromText: (text, locale) => Number.fromLocaleString(locale, text.replace(card.suffix, "").trim())
        onValueModified: card.changed(value)
        Accessible.name: card.title
    }
}
