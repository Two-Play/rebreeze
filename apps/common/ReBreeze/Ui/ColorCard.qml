/*
    A card with a colour swatch; a click opens the colour picker.
    picked(color) with the new colour.

    ColorCard { title: i18n("Highlight"); color: x; onPicked: c => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami

SettingCard {
    id: card
    property color color: "transparent"
    property bool showAlpha: false
    signal picked(color color)
    chevron: false
    activeFocusOnTab: false   // the control inside is the tab stop
    onClicked: openDialog()
    // the dialog starts with the colour shown now (its own selectedColor
    // would otherwise keep the first choice, not follow the card)
    function openDialog() {
        dialog.selectedColor = card.color;
        dialog.open();
    }

    QQC2.Button {
        implicitWidth: Kirigami.Units.gridUnit * 3
        implicitHeight: Kirigami.Units.gridUnit * 1.6
        onClicked: card.openDialog()
        Accessible.name: card.title
        contentItem: Rectangle {
            radius: Style.radiusSmall
            color: card.color
            border.color: Style.chipBorder
        }
    }
    ColorDialog {
        id: dialog
        title: card.title
        options: card.showAlpha ? ColorDialog.ShowAlphaChannel : 0
        onAccepted: card.picked(selectedColor)
    }
}
