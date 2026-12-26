/*
    A tile in a library grid: the cover (album, artist) or a frame of the
    video on top, name and detail below. Double click plays, a click
    opens (albums), a right click asks for the menu.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: tile

    property string cover
    property string name
    property string detail
    property bool video: false
    property bool round: false
    property bool current: false
    signal play()
    signal menu(real x, real y)

    hoverEnabled: true
    activeFocusOnTab: true
    padding: Kirigami.Units.smallSpacing * 2
    Accessible.name: name

    background: CardBackground { control: tile; current: tile.current }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => tile.menu(point.position.x, point.position.y)
    }
    onDoubleClicked: tile.play()

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: tile.video ? width * 9 / 16 : width
            CoverArt {
                anchors.fill: parent
                source: tile.cover
                video: tile.video
                round: tile.round
                fallbackIcon: tile.round ? "view-media-artist" : (tile.video ? "video-x-generic-symbolic" : "media-album-cover")
            }
            // a play button over the cover while hovered
            QQC2.RoundButton {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Kirigami.Units.smallSpacing * 2
                visible: tile.hovered
                icon.name: "media-playback-start"
                onClicked: tile.play()
                Accessible.name: i18n("Play")
                background: Rectangle {
                    radius: width / 2
                    color: parent.hovered ? Qt.lighter(Style.accent, 1.08) : Style.accent
                }
                icon.color: Style.accentText
            }
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: tile.name
            color: tile.current ? Style.accent : Style.text
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            horizontalAlignment: tile.round ? Text.AlignHCenter : Text.AlignLeft
            Layout.fillWidth: true
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: tile.detail
            visible: text !== ""
            color: Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            horizontalAlignment: tile.round ? Text.AlignHCenter : Text.AlignLeft
            Layout.fillWidth: true
        }
    }
}
