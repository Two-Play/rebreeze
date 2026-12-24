/*
    Opens the media player window with a file from the command line and
    the test library of tests/run.sh, and checks: the library (songs,
    albums with covers, videos, metadata), playback and the queue (next,
    shuffle, repeat), MPRIS on the private bus (state, metadata, cover,
    pause and next from the bus), a video in the playing view and full
    screen, files dropped on the window, the menus and the settings. With
    REBREEZE_MEDIAPLAYER_SHOTS=folder it saves a picture of every page.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int tries: 0
    readonly property string mpris: "org.mpris.MediaPlayer2.rebreeze_mediaplayer"
    readonly property string mprisPath: "/org/mpris/MediaPlayer2"
    readonly property string playerIface: "org.mpris.MediaPlayer2.Player"

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(win, testOutput + "/" + name + ".png"));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = find(item.children[i], name);
            if (f) return f;
        }
        return null;
    }
    function prop(name) { return TestTools.dbusProperty(mpris, mprisPath, playerIface, name); }
    function bus(method, args) { return TestTools.dbusCall(mpris, mprisPath, playerIface, method, args || []); }
    function titles(list) { return list.map(x => x.title); }
    function player() { return win.player; }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    // a cover image, loaded through the image provider
    Image { id: probe; asynchronous: false; cache: false; sourceSize.width: 64 }
    Image { id: thumbProbe; asynchronous: true; cache: false; sourceSize.width: 160 }

    // each step returns true when done, false to try again a moment later
    readonly property var steps: [
        // ---- glass: Mica once KWin has told where the window is ---------
        function () {
            // a stand-in for the screen saver service (M-04)
            check("screen saver stand-in on the bus", TestTools.fakeScreenSaver());
            const glass = win.windowGlass;
            if (!glass || !glass.mica) return ++test.tries > 8 ? (check("mica: the wallpaper under the window", false,
                glass ? [glass.mica, String(glass.wallpaper)] : null), true) : false;
            check("mica: the wallpaper under the window", String(glass.wallpaper).indexOf("wallpaper.png") > 0, String(glass.wallpaper));
            return true;
        },
        // ---- command line and the library -------------------------------
        function () {
            if (!Library.ready || !player().playing || player().position < 300) return false;
            const p = player();
            // the see-through layer of ReBreeze.Ui (draws Mica), not the bare
            // KWin request of ReBreeze.Ui.Native
            const glass = win.windowGlass;
            check("window glass layer under the window", glass && glass.parent !== undefined && glass.parent !== null
                  && glass.z < 0 && glass.wallpaper !== undefined, glass ? String(glass) : null);
            check("glass on", Native.Glass.active && Native.Glass.blurActive, [Native.Glass.active, Native.Glass.blurActive]);
            check("command line file plays", p.current && p.current.title === "Kommandozeile" && p.queue.length === 1, p.current);
            check("songs found", Library.songs.length === 3, titles(Library.songs));
            check("non-media files left out", !Library.songs.some(s => s.path.endsWith(".txt")));
            check("videos found", Library.videos.length === 2, titles(Library.videos));
            const morgen = Library.songs.find(s => s.title === "Morgen");
            check("metadata read", morgen && morgen.artist === "Testband" && morgen.album === "Erstes Album" && morgen.track === 1
                  && morgen.year === 2024 && Math.abs(morgen.duration - 4000) < 300, morgen);
            check("albums grouped", Library.albums.length === 2 && Library.albums.some(a => a.title === "Erstes Album" && a.count === 2),
                  Library.albums.map(a => a.title + ":" + a.count));
            const album = Library.albums.find(a => a.title === "Erstes Album");
            check("album has a cover", album && album.cover.indexOf("image://cover/") === 0, album);
            check("album songs by track", titles(Library.albumSongs(album.key)).join() === "Morgen,Mittag");
            const abend = Library.songs.find(s => s.title === "Abend");
            check("song without cover", abend && abend.cover === "", abend);
            probe.source = album.cover;
            check("cover image loads", probe.status === Image.Ready && probe.implicitWidth > 0, probe.status);
            thumbProbe.source = Library.videos[0].cover;
            check("time format", Library.formatTime(65000) === "1:05" && Library.formatTime(3723000) === "1:02:03");
            test.shot("home");
            win.show("music");
            return true;
        },
        // ---- MPRIS ------------------------------------------------------
        function () {
            test.shot("music-songs");
            check("mpris name on the bus", TestTools.dbusNames().indexOf(mpris) >= 0, TestTools.dbusNames().filter(n => n.indexOf("mpris") >= 0));
            check("mpris playing", prop("PlaybackStatus") === "Playing", prop("PlaybackStatus"));
            const md = TestTools.mprisMetadata(mpris);
            check("mpris metadata", md["xesam:title"] === "Kommandozeile" && md["xesam:artist"] && md["xesam:artist"][0] === "Testband"
                  && md["mpris:length"] > 25000000, md);
            check("mpris identity", TestTools.dbusProperty(mpris, mprisPath, "org.mpris.MediaPlayer2", "DesktopEntry") === "org.kde.rebreeze.mediaplayer");
            check("mpris position", prop("Position") > 0, prop("Position"));
            check("pause over the bus", bus("Pause"));
            return true;
        },
        function () {
            check("paused from the bus", player().paused && prop("PlaybackStatus") === "Paused", [player().paused, prop("PlaybackStatus")]);
            const album = Library.albums.find(a => a.title === "Erstes Album");
            player().playItems(Library.albumSongs(album.key), 0);
            win.pageItem.tab = "albums";
            return true;
        },
        function () {
            if (!player().playing) return false;
            const md = TestTools.mprisMetadata(mpris);
            // a new cover is written to the cache in a worker thread: MPRIS gets it a moment later
            if (!(md["mpris:artUrl"] || "") && test.tries < 8) return false;
            test.shot("music-albums");
            check("album plays", player().current.title === "Morgen" && player().queue.length === 2, titles(player().queue));
            const pruneDir = TestTools.makeCoverFiles(12);
            Mpris.pruneCovers(pruneDir, 5);
            check("cover cache is pruned to the newest", Mpris.pruneCovers(pruneDir, 100) === 5, Mpris.pruneCovers(pruneDir, 100));
            check("mpris cover as a file", (md["mpris:artUrl"] || "").indexOf("file://") === 0 && md["xesam:album"] === "Erstes Album", md);
            check("next over the bus", bus("Next"));
            return true;
        },
        function () {
            if (!player().current || player().current.title !== "Mittag") return false;
            check("next from the bus", player().current.title === "Mittag");
            check("last one: no next", !player().canNext && prop("CanGoNext") === false, [player().canNext, prop("CanGoNext")]);
            Config.shuffle = true;
            player().cycleRepeat();
            win.pageItem.tab = "artists";
            return true;
        },
        function () {
            check("shuffle and repeat to the bus", prop("Shuffle") === true && prop("LoopStatus") === "Playlist" && player().canNext,
                  [prop("Shuffle"), prop("LoopStatus")]);
            test.shot("music-artists");
            // loop status from the bus
            TestTools.dbusSetProperty(mpris, mprisPath, playerIface, "LoopStatus", "Track");
            Config.shuffle = false;
            win.pageItem.openAlbum = Library.albums.find(a => a.title === "Erstes Album");
            return true;
        },
        function () {
            check("repeat one from the bus", Config.repeat === "one", Config.repeat);
            Config.repeat = "off";
            const list = find(win.pageItem, "songList");
            check("album page lists its songs", list && list.count === 2, list ? list.count : null);
            test.shot("music-album");
            // the playing view of a song
            win.show("nowplaying");
            return true;
        },
        function () {
            check("playing view", win.page === "nowplaying" && find(win.nowPlaying, "bigTitle").text === "Mittag");
            test.shot("nowplaying-music");
            // search
            win.show("music");
            find(win.contentItem, "search").text = "abend";
            return true;
        },
        function () {
            const list = find(win.pageItem, "songList");
            check("search filters", list && list.count === 1, list ? list.count : null);
            test.shot("music-search");
            find(win.contentItem, "search").text = "";
            win.show("videos");
            return true;
        },
        // ---- video --------------------------------------------------------
        function () {
            check("video thumbnail", thumbProbe.status === Image.Ready || thumbProbe.status === Image.Error, thumbProbe.status);
            if (thumbProbe.status !== Image.Ready) console.warn("note: no video thumbnail (KIO previews)", thumbProbe.status);
            test.shot("videos");
            player().playItems(Library.videos, Library.videos.findIndex(v => v.title === "Testbild"));
            return true;
        },
        function () {
            if (!player().playing || player().position < 800) return false;
            check("video opens the playing view", win.page === "nowplaying" && player().hasVideo, [win.page, player().hasVideo]);
            check("the chosen video plays", player().current.title === "Testbild", player().current.title);
            check("video: screen saver inhibited", ScreenSaver.inhibit && TestTools.screenSaverInhibitors() === 1, [ScreenSaver.inhibit, TestTools.screenSaverInhibitors()]);
            const v = win.nowPlaying;
            const share = TestTools.brightShare(win, v.width * 0.3, v.height * 0.3, v.width * 0.4, v.height * 0.4);
            check("video frames shown", share > 0.3, share);
            test.shot("nowplaying-video");
            win.toggleFullScreen();
            return true;
        },
        function () {
            if (!win.fullScreen) return ++test.tries > 5 ? (check("full screen", false), true) : false;
            check("full screen", win.fullScreen && win.immersive);
            check("bar over the video", win.playerBar.overVideo);
            test.shot("fullscreen");
            return true;
        },
        function () {
            // the bar hides without movement
            if (win.barShown) return ++test.tries > 6 ? (check("bar hides in full screen", false), true) : false;
            check("bar hides in full screen", !win.barShown);
            check("pointer hidden with the bar", find(win.nowPlaying, "stageMouse").cursorShape === Qt.BlankCursor, find(win.nowPlaying, "stageMouse").cursorShape);
            test.shot("fullscreen-hidden");
            win.showNormal();
            return true;
        },
        // ---- drag and drop ---------------------------------------------
        function () {
            check("full screen left", !win.fullScreen);
            win.show("queue");
            const ok = TestTools.drop(win, Qt.point(win.width / 2, win.height / 2), ["file://" + testMedia + "/Dropped"]);
            check("drop accepted", ok);
            return true;
        },
        function () {
            if (!player().current || player().current.title !== "Fallengelassen") return ++test.tries > 5 ? (check("dropped folder plays", false, player().current), true) : false;
            check("dropped folder plays", player().queue.length === 1);
            check("music: screen saver free again", !ScreenSaver.inhibit && TestTools.screenSaverInhibitors() === 0, [ScreenSaver.inhibit, TestTools.screenSaverInhibitors()]);
            player().enqueue(Library.songs);
            return true;
        },
        function () {
            const list = find(win.pageItem, "queueList");
            check("queue page lists the queue", list && list.count === 4, list ? list.count : null);
            test.shot("queue");
            player().move(3, 1);
            check("move in the queue", player().queue[1].title === Library.songs[2].title && player().index === 0);
            player().removeAt(1);
            check("remove from the queue", player().queue.length === 3);
            // Clear can be taken back (M-07)
            const before = player().queue.map(x => x.title).join();
            find(win.pageItem, "clearQueue").clicked();
            check("clear empties the queue", player().queue.length === 0);
            const note = find(win.pageItem, "clearedNotice");
            check("clear offers Undo", note && note.visible && note.actionText !== "", note ? note.actionText : null);
            note.action();
            check("undo brings the queue back, not playing", player().queue.map(x => x.title).join() === before && !player().playing && player().index === 0,
                  [player().queue.length, player().playing, player().index]);
            // menus
            win.showItemMenu(win.pageItem, 40, 80, [Library.songs[0]]);
            return true;
        },
        function () {
            const menu = test.itemMenu();
            check("item menu", menu && ["play", "next", "enqueue", "folder"].every(id => menu.lastIds.indexOf(id) >= 0), menu ? menu.lastIds : null);
            if (menu) menu.close();
            const more = find(win.playerBar, "moreButton");
            more.clicked();
            return true;
        },
        function () {
            const menu = test.moreMenu();
            check("more menu", menu && ["openFiles", "openFolder", "settings"].every(id => menu.lastIds.indexOf(id) >= 0), menu ? menu.lastIds : null);
            if (menu) menu.close();
            win.show("settings");
            return true;
        },
        // ---- settings ---------------------------------------------------
        function () {
            test.shot("settings");
            check("settings cards", ["musicFolders", "videoFolders", "seekStep", "rememberQueue", "mprisCard"].every(n => find(win.pageItem, n) !== null));
            player().setVolume(0.5);
            Config.seekStep = 30;
            Config.musicFolders = Config.musicFolders.concat([testMedia + "/Dropped"]);
            return true;
        },
        function () {
            if (Library.scanning) return false;
            const rc = TestTools.configFile("rebreeze-mediaplayerrc");
            check("settings saved", rc.indexOf("Volume=0.5") >= 0 && rc.indexOf("SeekStep=30") >= 0 && rc.indexOf("MusicFolders") >= 0, rc);
            check("added folder scanned", Library.songs.length === 4, titles(Library.songs));
            check("queue saved", rc.indexOf("[Queue]") >= 0 && rc.indexOf("Fallengelassen") >= 0, rc);
            Config.musicFolders = [];
            Config.sidebarCollapsed = true;
            win.show("home");
            return true;
        },
        function () {
            const nav = find(win.contentItem, "nav-home");
            check("navigation collapses", nav !== null && nav.width < Kirigami.Units.gridUnit * 3, nav ? nav.width : null);
            test.shot("collapsed");
            Config.sidebarCollapsed = false;
            check("mpris stop", bus("Stop"));
            return true;
        },
        function () {
            check("stopped", !player().playing && prop("PlaybackStatus") === "Stopped", prop("PlaybackStatus"));
            console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
            Qt.exit(test.failed > 0 ? 1 : 0);
            return true;
        }
    ]

    function itemMenu() { return win.itemMenu; }
    function moreMenu() { return findMenu("moreMenu"); }
    // NativeMenu is no Item: look in the data of the window and the bar
    function findMenu(name) {
        const roots = [win, win.playerBar];
        for (const r of roots) {
            const list = r.data || [];
            for (let i = 0; i < list.length; ++i) if (list[i] && list[i].objectName === name) return list[i];
        }
        return null;
    }

    Timer {
        interval: 1200
        repeat: true
        running: test.win !== null
        onTriggered: {
            if (test.step >= test.steps.length) return;
            let done = false;
            try {
                done = test.steps[test.step]();
            } catch (e) {
                test.check("step " + test.step + " ran", false, String(e) + " " + e.stack);
                done = true;
            }
            if (done) { test.step++; test.tries = 0; }
            else if (++test.tries > 25) {
                test.check("step " + test.step + " finished in time", false, { playing: test.win.player.playing, position: test.win.player.position,
                    error: test.win.player.errorString, ready: Library.ready, current: test.win.player.current });
                test.step++;
                test.tries = 0;
            }
        }
    }
}
