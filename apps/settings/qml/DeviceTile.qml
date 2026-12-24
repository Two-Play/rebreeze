/*
    Selectable tile for a device (output, input, mouse/touchpad …):
    icon, name, a second line; the current one has an accent border.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

QQC2.AbstractButton {
    id: tile

    property string iconName
    property string title
    property string subtitle
    property bool current: false

    Layout.fillWidth: true
    hoverEnabled: true
    activeFocusOnTab: true
    implicitHeight: row.implicitHeight + Kirigami.Units.largeSpacing * 2
    implicitWidth: Kirigami.Units.gridUnit * 12
    Accessible.name: title
    Accessible.description: subtitle

    background: Rectangle {
        radius: Style.radius
        color: tile.down ? Style.cardPressed : (tile.hovered && !tile.current ? Style.cardHover : Style.card)
        border.width: tile.current || tile.visualFocus ? 2 : 1
        border.color: tile.current || tile.visualFocus ? Style.accent : Style.cardBorder
        Behavior on border.color { ColorAnimation { duration: Style.animDuration / 2 } }
        Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
    }
    contentItem: RowLayout {
        id: row
        spacing: Kirigami.Units.largeSpacing
        opacity: tile.enabled ? 1 : 0.55
        Kirigami.Icon {
            // the single-colour form (the symbol of a coloured tile)
            source: Icons.symbolic(tile.iconName)
            // tinted only when single-coloured (a colourful one would be a square)
            isMask: Icons.monochrome(source)
            color: tile.current ? Style.accent : Style.text
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        }
        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            Layout.rightMargin: Kirigami.Units.largeSpacing
            QQC2.Label {
                textFormat: Text.PlainText
                text: tile.title
                color: Style.text
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: tile.subtitle
                visible: text !== ""
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
