/*
    A tile with an icon, a name and a detail line, like the places and
    drives on the start page of the file manager. usage (0 … 1) shows a
    UsageBar under the name.

    Tile { name: "Documents"; detail: "~/Documents"; iconName: "folder-documents" }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui.Native

QQC2.AbstractButton {
    id: tile

    property string name
    property string iconName
    property string detail
    property bool big: false
    property bool current: false
    // the single-colour symbol instead of the original colours
    property bool maskIcon: false
    // how full (0 … 1), hidden when below 0
    property real usage: -1

    implicitHeight: Math.round(Kirigami.Units.gridUnit * (big ? 4.2 : 3.4))
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: name
    Accessible.description: detail

    background: CardBackground { control: tile; current: tile.current }
    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: tile.maskIcon ? Icons.symbolic(tile.iconName) : tile.iconName
            isMask: tile.maskIcon && Icons.monochrome(source)
            color: Style.text
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.preferredWidth: tile.big ? Kirigami.Units.iconSizes.large : Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Layout.preferredWidth
            scale: tile.down ? 0.92 : tile.hovered ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutBack } }
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Layout.rightMargin: Kirigami.Units.largeSpacing
            QQC2.Label {
                textFormat: Text.PlainText
                text: tile.name
                color: tile.current ? Style.accent : Style.text
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            UsageBar {
                visible: tile.usage >= 0
                value: tile.usage
            }
            QQC2.Label {
                textFormat: Text.PlainText
                visible: text !== ""
                text: tile.detail
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }
        }
    }
}
