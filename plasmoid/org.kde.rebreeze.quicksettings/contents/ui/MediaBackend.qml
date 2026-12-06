/*
    The current media player (MPRIS), as Plasma's media controller picks it.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.private.mpris as Mpris

Item {
    readonly property var player: mpris.currentPlayer
    readonly property bool available: !!player && (player.track !== "" || player.identity !== "")
    readonly property int statusPlaying: Mpris.PlaybackStatus.Playing !== undefined ? Mpris.PlaybackStatus.Playing : 2
    readonly property bool playing: !!player && Number(player.playbackStatus) === statusPlaying

    Mpris.Mpris2Model { id: mpris }
}
