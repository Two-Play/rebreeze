/*
    A card with a slider. value is the current value; moved(value) while
    dragging (for a live preview), changed(value) when the user lets go
    (or uses the keys). valueText shows the value next to the slider.

    SliderCard { title: i18n("Speed"); from: 0; to: 10; value: x; onChanged: v => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingCard {
    id: card
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property real value
    // shown left of the slider ("50 %"); "" hides it
    property string valueText: ""
    // words at both ends ("Slow", "Fast"); "" hides them
    property string fromText: ""
    property string toText: ""
    property real sliderWidth: Kirigami.Units.gridUnit * 11
    signal moved(real value)
    signal changed(real value)
    chevron: false
    activeFocusOnTab: false   // the control inside is the tab stop

    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.Label {
            textFormat: Text.PlainText
            visible: card.valueText !== ""
            text: card.valueText
            color: Style.subText
            horizontalAlignment: Text.AlignRight
            Layout.minimumWidth: Kirigami.Units.gridUnit * 3
        }
        QQC2.Label { textFormat: Text.PlainText; visible: card.fromText !== ""; text: card.fromText; color: Style.subText; font: Kirigami.Theme.smallFont }
        QQC2.Slider {
            WheelGuard {}
            id: slider
            Layout.preferredWidth: card.sliderWidth
            from: card.from
            to: card.to
            stepSize: card.stepSize
            snapMode: QQC2.Slider.SnapAlways
            value: card.value
            onMoved: {
                card.moved(value);
                if (!pressed) card.changed(value);
            }
            onPressedChanged: if (!pressed) card.changed(value)
            Accessible.name: card.title
        }
        QQC2.Label { textFormat: Text.PlainText; visible: card.toText !== ""; text: card.toText; color: Style.subText; font: Kirigami.Theme.smallFont }
    }
}
