/*
    Title and artist, below them on its own line a connected, rounded block:
    Back · Play/Pause (in accent color) · Forward.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

ColumnLayout {
    id: controls
    property var player
    // PlaybackStatus.Status: Unknown, Stopped, Playing, Paused
    readonly property int statusPlaying: Mpris.PlaybackStatus.Playing !== undefined ? Mpris.PlaybackStatus.Playing : 2
    readonly property bool playing: !!player && Number(player.playbackStatus) === statusPlaying

    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents.Label {
        Layout.fillWidth: true
        text: controls.player ? controls.player.track : ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
    }
    PlasmaComponents.Label {
        Layout.fillWidth: true
        Layout.topMargin: -Kirigami.Units.smallSpacing
        text: controls.player ? controls.player.artist : ""
        textFormat: Text.PlainText
        visible: text !== ""
        elide: Text.ElideRight
        opacity: 0.7
        font.pointSize: Kirigami.Theme.smallFont.pointSize
        horizontalAlignment: Text.AlignHCenter
    }

    // Connected, rounded 3-segment block (like a pill with three fields)
    Rectangle {
        id: block
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: Kirigami.Units.smallSpacing
        readonly property real segment: Kirigami.Units.gridUnit * 2.6
        implicitWidth: segment * 3
        implicitHeight: Kirigami.Units.gridUnit * 2
        radius: height / 2
        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.07)
        border.width: 1
        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)

        Row {
            anchors.fill: parent
            Segment {
                iconName: "media-skip-backward"
                edge: -1
                enabled: !!controls.player && controls.player.canGoPrevious === true
                onActivated: controls.player.Previous()
            }
            Segment {
                iconName: controls.playing ? "media-playback-pause" : "media-playback-start"
                primary: true
                enabled: !!controls.player && (controls.playing ? controls.player.canPause : controls.player.canPlay) === true
                onActivated: controls.player.PlayPause()
            }
            Segment {
                iconName: "media-skip-forward"
                edge: 1
                enabled: !!controls.player && controls.player.canGoNext === true
                onActivated: controls.player.Next()
            }
        }
        // thin dividers between the fields
        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: block.segment * (index + 1)
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: parent.height * 0.5
                color: Kirigami.Theme.textColor
                opacity: 0.12
            }
        }
    }

    // One segment of the block. The hover area is rounded at the outer edges
    // (edge -1 = left, 1 = right), straight on the inside.
    component Segment: Item {
        id: seg
        property string iconName
        property bool primary: false
        property int edge: 0
        signal activated()

        width: block.segment
        height: block.height
        opacity: enabled ? 1 : 0.35

        Item {
            anchors.fill: parent
            anchors.margins: 2
            clip: true
            Rectangle {
                // extended inward past the edge, so no rounding is visible there
                x: seg.edge === 1 ? -radius : 0
                width: parent.width + (seg.edge === 0 ? 0 : radius)
                height: parent.height
                radius: seg.edge === 0 ? 0 : height / 2
                color: Kirigami.Theme.textColor
                opacity: mouse.pressed ? 0.16 : mouse.containsMouse ? 0.10 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
        }
        Kirigami.Icon {
            id: segIcon
            anchors.centerIn: parent
            width: Math.round(block.height * (seg.primary ? 0.55 : 0.45))
            height: width
            source: seg.iconName
            color: seg.primary ? Kirigami.Theme.focusColor : Kirigami.Theme.textColor
            isMask: true
            scale: mouse.pressed ? 0.85 : 1
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 3 } }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: seg.enabled
            onClicked: seg.activated()
        }
    }
}
