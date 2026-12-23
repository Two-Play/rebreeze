/*
    One song (or video) in a list: small cover, title, artist, album and
    length; the one that plays in the accent colour. Double click (or
    Enter) plays it, a right click asks for the menu.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui

QQC2.ItemDelegate {
    id: row

    required property var song
    property bool playing: false
    property bool selected: false
    // the number in front instead of the cover (album, queue)
    property int number: -1
    property bool showAlbum: true
    signal play()
    signal menu(real x, real y)

    hoverEnabled: true
    implicitHeight: Kirigami.Units.gridUnit * 2.6
    padding: Kirigami.Units.smallSpacing
    leftPadding: Kirigami.Units.largeSpacing
    rightPadding: Kirigami.Units.largeSpacing
    Accessible.name: song.title

    background: Rectangle {
        radius: Style.radius
        color: row.selected ? (row.hovered ? Style.selectedHover : Style.selected)
             : row.down ? Style.cardPressed : row.hovered ? Style.cardHover : "transparent"
        Behavior on color { ColorAnimation { duration: Style.fast } }
    }

    onDoubleClicked: row.play()
    Keys.onReturnPressed: row.play()
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => row.menu(point.position.x, point.position.y)
    }

    readonly property color tone: playing ? Style.accent : Style.text

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Item {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 2
            Layout.preferredHeight: Kirigami.Units.gridUnit * 2
            CoverArt {
                anchors.fill: parent
                visible: row.number < 0
                source: row.song.cover || ""
                video: row.song.video === true
                radius: Style.radiusSmall
            }
            QQC2.Label {
                anchors.centerIn: parent
                visible: row.number >= 0 && !row.playing
                text: row.number
                color: Style.subText
                font.features: { "tnum": 1 }
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                visible: row.playing
                width: Kirigami.Units.iconSizes.small
                height: width
                source: "media-playback-playing"
                fallback: "media-playback-start"
                isMask: true
                color: Style.accent
                // over the cover: on a small dark round ground
                Rectangle {
                    z: -1
                    anchors.centerIn: parent
                    width: parent.width * 1.8
                    height: width
                    radius: width / 2
                    color: Style.alpha(Style.window, 0.8)
                    visible: row.number < 0
                }
            }
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: row.song.title
            color: row.tone
            font.weight: row.playing ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.preferredWidth: 4
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: row.song.artist || (row.song.video ? "" : i18n("Unknown artist"))
            color: row.playing ? Style.accent : Style.subText
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.preferredWidth: 3
        }
        QQC2.Label {
            visible: row.showAlbum && row.width > Kirigami.Units.gridUnit * 30
            textFormat: Text.PlainText
            text: row.song.album || ""
            color: row.playing ? Style.accent : Style.subText
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.preferredWidth: 3
        }
        QQC2.Label {
            text: row.song.duration > 0 ? Library.formatTime(row.song.duration) : ""
            color: row.playing ? Style.accent : Style.subText
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignRight
            Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
        }
    }
}
