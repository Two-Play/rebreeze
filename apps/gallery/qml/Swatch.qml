/*
    One colour token of Style: a sample of the colour (on the page colour,
    so see-through tokens look as they do in an app), its name and value.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

RowLayout {
    id: swatch

    property string name
    property color color
    // a colour for text: shown as "Aa" on the card instead of a filled box
    property bool isText: false

    spacing: Kirigami.Units.largeSpacing
    Layout.fillWidth: true

    Rectangle {
        implicitWidth: Kirigami.Units.gridUnit * 2.6
        implicitHeight: Kirigami.Units.gridUnit * 1.8
        radius: Style.radiusSmall
        color: swatch.isText ? Style.card : swatch.color
        border.color: Style.chipBorder
        QQC2.Label {
            visible: swatch.isText
            anchors.centerIn: parent
            text: "Aa"
            color: swatch.color
            font.weight: Font.DemiBold
        }
    }
    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        QQC2.Label {
            text: "Style." + swatch.name
            font: Kirigami.Theme.fixedWidthFont
            color: Style.text
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Label {
            // #rrggbb and the opacity, when it has one
            text: {
                const c = swatch.color;
                const hex = v => ("0" + Math.round(v * 255).toString(16)).slice(-2);
                return "#" + hex(c.r) + hex(c.g) + hex(c.b) + (c.a < 1 ? "  ·  " + Math.round(c.a * 100) + " %" : "");
            }
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Layout.fillWidth: true
        }
    }
}
