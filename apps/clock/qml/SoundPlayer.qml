/*
    Plays a sound file, in a loop or once. Loaded only when a sound plays
    (Ringer), so the clock works without QtMultimedia, just quietly.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtMultimedia

Item {
    id: snd
    property alias source: media.source
    property bool loop: true
    // the file cannot be played: the owner may take another
    signal failed()

    MediaPlayer {
        id: media
        audioOutput: AudioOutput {}
        loops: snd.loop ? MediaPlayer.Infinite : 1
        onErrorOccurred: snd.failed()
        onSourceChanged: if (source.toString() !== "") play()
    }
}
