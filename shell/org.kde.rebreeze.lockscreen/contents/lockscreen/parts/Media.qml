/*
    What is playing, with previous / play or pause / next. Shown when
    Plasma's setting "media controls on the lock screen" is on.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.plasma.private.mpris as Mpris
import "../components"

Item {
    id: part

    property real ui: 1
    property color accent: "#60cdff"
    signal used()

    visible: players.count > 0
    implicitWidth: Math.min(420 * ui, 0.9 * (parent ? parent.width : 420))
    implicitHeight: 64 * Math.max(0.85, ui)

    Repeater {
        id: players
        model: Mpris.MultiplexerModel {}

        Rectangle {
            id: card
            required property var model
            anchors.fill: parent
            radius: 14
            color: "#b31c1d21"
            border.width: 1
            border.color: "#26ffffff"
            enabled: model.canControl

            Image {
                id: art
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - 20
                width: status === Image.Ready ? height : 0
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                source: card.model.artUrl
                sourceSize.height: height * 2
            }
            Column {
                anchors.left: art.right
                anchors.leftMargin: art.width > 0 ? 12 : 6
                anchors.right: buttons.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    // text of another program: plain text only
                    textFormat: Text.PlainText
                    text: card.model.track.length > 0 ? card.model.track
                        : (card.model.playbackStatus > Mpris.PlaybackStatus.Stopped
                           ? i18nd("rebreeze-lockscreen", "No title") : i18nd("rebreeze-lockscreen", "Nothing playing"))
                    color: "#ffffff"
                    font.pixelSize: Math.max(13, 14 * part.ui)
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    textFormat: Text.PlainText
                    text: card.model.artist || card.model.identity || ""
                    visible: text !== ""
                    color: "#d0d2d8"
                    font.pixelSize: Math.max(12, 12 * part.ui)
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
            Row {
                id: buttons
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                IconButton {
                    size: 36
                    accent: part.accent
                    icon: LayoutMirroring.enabled ? "next" : "previous"
                    label: i18nd("rebreeze-lockscreen", "Previous track")
                    visible: card.model.canGoPrevious || card.model.canGoNext
                    enabled: card.model.canGoPrevious
                    onClicked: { part.used(); card.model.container.Previous(); }
                }
                IconButton {
                    size: 40
                    accent: part.accent
                    icon: card.model.playbackStatus === Mpris.PlaybackStatus.Playing ? "pause" : "play"
                    label: card.model.playbackStatus === Mpris.PlaybackStatus.Playing
                           ? i18nd("rebreeze-lockscreen", "Pause") : i18nd("rebreeze-lockscreen", "Play")
                    onClicked: { part.used(); card.model.container.PlayPause(); }
                }
                IconButton {
                    size: 36
                    accent: part.accent
                    icon: LayoutMirroring.enabled ? "previous" : "next"
                    label: i18nd("rebreeze-lockscreen", "Next track")
                    visible: card.model.canGoPrevious || card.model.canGoNext
                    enabled: card.model.canGoNext
                    onClicked: { part.used(); card.model.container.Next(); }
                }
            }
        }
    }
}
