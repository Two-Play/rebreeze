/*
    What plays: the play queue, shuffle and repeat, the media player
    itself (QtMultimedia) and its link to MPRIS. No visible part; the
    video goes to the VideoOutput set as videoOutput.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtMultimedia
import ReBreeze.MediaPlayer

Item {
    id: player
    // another program asked (MPRIS OpenUri) to play this: the window reads and starts it
    signal openUri(var uri)

    // the items of the queue (see Library: url, title, artist, …)
    property var queue: []
    // the one that plays (index in queue), -1: none
    property int index: -1
    readonly property var current: index >= 0 && index < queue.length ? queue[index] : null
    // the order in which the queue plays (shuffled when shuffle is on)
    property var order: []

    property alias videoOutput: media.videoOutput
    readonly property alias media: media
    readonly property bool playing: media.playbackState === MediaPlayer.PlayingState
    readonly property bool paused: media.playbackState === MediaPlayer.PausedState
    readonly property bool hasVideo: media.hasVideo || (current !== null && current.video === true)
    readonly property int position: media.position
    readonly property int duration: media.duration > 0 ? media.duration : (current ? current.duration : 0)
    readonly property bool seekable: media.seekable
    readonly property string errorString: media.error !== MediaPlayer.NoError ? media.errorString : ""
    // titles in a row that could not be played
    property int failures: 0
    readonly property bool canNext: queue.length > 0 && (Config.repeat === "all" || order.indexOf(index) < order.length - 1)
    readonly property bool canPrevious: queue.length > 0

    // volume as the slider shows it (0 … 1, as heard)
    readonly property real volume: Config.volume
    function setVolume(v) {
        Config.volume = Math.max(0, Math.min(1, v));
        if (Config.muted && v > 0) Config.muted = false;
    }

    // ---- queue ------------------------------------------------------------
    // plays the items, from the one at start
    function playItems(items, start) {
        if (!items || items.length === 0) return;
        queue = items.slice();
        const first = start === undefined || start < 0 ? -1 : start;
        reorder(first);
        // shuffled: the chosen one first, then the random order
        playAt(first >= 0 ? first : order[0]);
    }
    // plays the items in a random order
    function shuffleItems(items) {
        Config.shuffle = true;
        playItems(items);
    }
    // adds to the end of the queue (starts playing if nothing did)
    function enqueue(items) {
        if (!items || items.length === 0) return;
        const wasEmpty = queue.length === 0 || index < 0;
        queue = queue.concat(items);
        reorder(index);
        if (wasEmpty) playAt(order[0]);
    }
    // after the one that plays
    function playNext(items) {
        if (!items || items.length === 0) return;
        if (index < 0) { enqueue(items); return; }
        const q = queue.slice();
        q.splice(index + 1, 0, ...items);
        queue = q;
        // the new ones come right after the current one, also when shuffled
        const o = order.map(i => i > index ? i + items.length : i);
        const at = o.indexOf(index);
        o.splice(at + 1, 0, ...items.map((_, k) => index + 1 + k));
        order = o;
    }
    function playAt(i) {
        if (i < 0 || i >= queue.length) return;
        index = i;
        media.source = queue[i].url;
        media.play();
        save();
    }
    function removeAt(i) {
        if (i < 0 || i >= queue.length) return;
        const q = queue.slice();
        q.splice(i, 1);
        const wasCurrent = i === index;
        queue = q;
        if (i < index) index--;
        order = order.filter(k => k !== i).map(k => k > i ? k - 1 : k);
        if (wasCurrent) {
            if (queue.length === 0) { clear(); return; }
            const next = Math.min(i, queue.length - 1);
            if (playing) playAt(next); else { index = next; media.source = queue[next].url; }
        }
        save();
    }
    function move(from, to) {
        if (from === to || from < 0 || to < 0 || from >= queue.length || to >= queue.length) return;
        const q = queue.slice();
        const [x] = q.splice(from, 1);
        q.splice(to, 0, x);
        const map = i => i === from ? to : (from < to ? (i > from && i <= to ? i - 1 : i) : (i >= to && i < from ? i + 1 : i));
        index = map(index);
        order = order.map(map);
        queue = q;
        if (!Config.shuffle) order = queue.map((_, k) => k);
        save();
    }
    function clear() {
        media.stop();
        media.source = "";
        queue = [];
        order = [];
        index = -1;
        save();
    }
    // a queue as it was, ready but not playing (after "Clear", and at the start)
    function restoreQueue(items, idx) {
        if (!items || items.length === 0) return;
        queue = items;
        reorder(-1);
        index = Math.max(0, Math.min(idx, items.length - 1));
        media.source = items[index].url;
    }
    // the playing order; first: the item that comes first (-1: any)
    function reorder(first) {
        const all = queue.map((_, k) => k);
        if (!Config.shuffle) { order = all; return; }
        for (let k = all.length - 1; k > 0; --k) {
            const j = Math.floor(Math.random() * (k + 1));
            [all[k], all[j]] = [all[j], all[k]];
        }
        if (first >= 0) { all.splice(all.indexOf(first), 1); all.unshift(first); }
        order = all;
    }
    Connections {
        target: Config
        function onChanged() {
            if (player.order.length === player.queue.length && (Config.shuffle !== player.orderShuffled)) {
                player.orderShuffled = Config.shuffle;
                player.reorder(player.index);
            }
        }
    }
    property bool orderShuffled: Config.shuffle

    // ---- transport --------------------------------------------------------
    function play() {
        if (index < 0 && queue.length > 0) { playAt(order[0]); return; }
        media.play();
    }
    function pause() { media.pause(); }
    function toggle() { playing ? pause() : play(); }
    function stop() { media.stop(); }
    function next(auto) {
        if (queue.length === 0) return;
        let at = order.indexOf(index) + 1;
        if (at >= order.length) {
            if (Config.repeat !== "all" && auto) { media.stop(); return; }
            // round again; a new random order when shuffled
            if (Config.shuffle) reorder(-1);
            at = 0;
        }
        playAt(order[at]);
    }
    function previous() {
        if (queue.length === 0) return;
        // a few seconds in: to the start of the same one first
        if (media.position > 3000) { seek(0); return; }
        let at = order.indexOf(index) - 1;
        if (at < 0) at = Config.repeat === "all" ? order.length - 1 : 0;
        playAt(order[at]);
    }
    function seek(ms) {
        media.position = Math.max(0, Math.min(ms, duration));
        Mpris.seeked(media.position);
    }
    function seekBy(ms) { seek(media.position + ms); }
    function cycleRepeat() {
        Config.repeat = Config.repeat === "off" ? "all" : Config.repeat === "all" ? "one" : "off";
    }

    // the queue for the next start
    function save() { saveTimer.restart(); }
    Timer {
        id: saveTimer
        interval: 500
        onTriggered: Config.saveQueue(player.queue.map(x => x.url), player.index)
    }

    MediaPlayer {
        id: media
        audioOutput: AudioOutput {
            id: audio
            // the slider is as heard; the output wants it linear
            volume: Math.pow(Config.volume, 3)
            muted: Config.muted
        }
        loops: Config.repeat === "one" ? MediaPlayer.Infinite : 1
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) player.failures = 0;
            if (mediaStatus === MediaPlayer.EndOfMedia && Config.repeat !== "one") player.next(true);
        }
        onErrorOccurred: (error, text) => {
            console.warn("media error:", text);
            // on to the next one, unless every one of the queue failed
            if (++player.failures < player.queue.length) player.next(true);
        }
    }

    // ---- MPRIS ------------------------------------------------------------
    Binding { target: Mpris; property: "playbackStatus"; value: player.playing ? "Playing" : player.paused ? "Paused" : "Stopped" }
    Binding { target: Mpris; property: "track"; value: player.current || ({}) }
    Binding { target: Mpris; property: "length"; value: media.duration }
    Binding { target: Mpris; property: "position"; value: media.position }
    Binding { target: Mpris; property: "volume"; value: Config.muted ? 0 : Config.volume }
    Binding { target: Mpris; property: "shuffle"; value: Config.shuffle }
    Binding { target: Mpris; property: "loopStatus"; value: Config.repeat === "one" ? "Track" : Config.repeat === "all" ? "Playlist" : "None" }
    Binding { target: Mpris; property: "canGoNext"; value: player.canNext }
    Binding { target: Mpris; property: "canGoPrevious"; value: player.canPrevious }
    Binding { target: Mpris; property: "canSeek"; value: media.seekable }
    Connections {
        target: Mpris
        function onPlayRequested() { player.play(); }
        function onPauseRequested() { player.pause(); }
        function onPlayPauseRequested() { player.toggle(); }
        function onStopRequested() { player.stop(); }
        function onNextRequested() { player.next(); }
        function onPreviousRequested() { player.previous(); }
        function onSeekRequested(offset) { player.seekBy(offset); }
        function onSetPositionRequested(ms) { player.seek(ms); }
        function onVolumeRequested(v) { player.setVolume(v); }
        function onShuffleRequested(on) { Config.shuffle = on; }
        function onLoopRequested(s) { Config.repeat = s === "Track" ? "one" : s === "Playlist" ? "all" : "off"; }
        function onOpenUriRequested(uri) { player.openUri(uri); }
    }
}
