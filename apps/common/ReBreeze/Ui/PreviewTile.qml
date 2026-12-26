/*
    A tile with a picture on top and the name below, for choosing one of
    several looks (themes, splash screens). The children are the picture.

    PreviewTile { name: "Breeze"; current: …; Image { anchors.fill: parent; … } }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.AbstractButton {
    id: tile

    property string name
    property bool current: false
    default property alias preview: previewHost.data

    hoverEnabled: true
    activeFocusOnTab: true
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: Kirigami.Units.gridUnit * 6.2
    Accessible.name: name

    background: CardBackground { control: tile; current: tile.current }
    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Item {
            id: previewHost
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: Kirigami.Units.smallSpacing * 2
            Layout.bottomMargin: 0
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: tile.name
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            color: tile.current ? Style.accent : Style.text
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
        }
    }
}
