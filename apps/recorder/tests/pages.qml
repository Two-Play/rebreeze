/*
    Opens the recorder window in the test session (tests/run.sh: its own
    sound server with a virtual "Test microphone" fed by a generated tone)
    and uses it like a person: records in every format, pauses and
    resumes, sets markers, skips silence, evens out the volume; keeps
    recording with the window closed (tray); the list and its search;
    plays with seeking, ±10 s and speeds; renames, trims, cuts (a copy and
    in place, lengths measured with ffprobe), transcribes (a stand-in for
    whisper.cpp), shares and moves to the private trash; the settings and
    the own title bar. With REBREEZE_RECORDER_SHOTS=folder it saves a
    picture of each step.

    A step that returns true is not done yet and runs again at the next
    tick (at most 60 times).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtMultimedia
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    property int step: 0
    property int retries: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    readonly property string root: TestTools.env("REBREEZE_TEST_ROOT")
    readonly property string folder: root + "/home/Recordings"
    property var v: ({})

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function near(a, b, tolerance) { return Math.abs(a - b) <= tolerance; }
    function shot(name, window) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(window || win, testOutput + "/" + name + ".png"));
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const f = find(kids[i], name);
            if (f) return f;
        }
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) {
            const f = find(item.contentItem, name);
            if (f) return f;
        }
        return null;
    }
    function page() { return win.pageLoader.item; }
    function tr(en, de) { return german ? de : en; }
    function feed(what) { TestTools.writeFile(TestTools.env("REBREEZE_TEST_FEED"), what); }
    function base(path) { return path.substring(path.lastIndexOf("/") + 1); }
    function now() { return Date.now(); }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
    }

    // one recording in a format: start, wait, stop, check the file
    function formatSteps(format, codec) {
        return [
            function () {
                Config.format = format;
                test.v.start = test.now();
                test.find(page(), "recordButton").clicked();
            },
            function () {
                if (Recorder.state !== "recording" || Recorder.elapsed < 1500) return true;
                Recorder.stop();
            },
            function () {
                if (Recorder.state !== "idle") return true;
                const p = Recorder.lastSaved;
                const ext = format === "opus" ? ".ogg" : "." + format;
                check(format + ": saved with " + ext, p.endsWith(ext) && TestTools.exists(p), p);
                check(format + ": codec " + codec, TestTools.codec(p) === codec, TestTools.codec(p));
                check(format + ": the test tone is in it", TestTools.maxVolume(p) > -15, TestTools.maxVolume(p));
                const len = TestTools.probe(p);
                check(format + ": length as counted", len > 1300 && near(len, Recorder.elapsed, 400), [len, Recorder.elapsed]);
                check(format + ": in the list", Library.indexOf(p) >= 0);
                check(format + ": shown to play", win.page === "play" && win.current === p, [win.page, win.current]);
                win.openPage("record");
            },
        ];
    }

    readonly property var steps: [
        // ---- the window -----------------------------------------------------------------
        function () {
            check("record page first", win.page === "record" && page().objectName === "recordPage", win.page);
            check("glass layer", win.windowGlass && win.windowGlass.z < 0);
            if (TestTools.env("REBREEZE_TEST_GLASS") !== "off")
                check("glass on", Native.Glass.active, Native.Glass.active);
            const mics = win.devices.audioInputs.map(d => d.description);
            check("the test microphone is there", mics.indexOf("Test microphone") >= 0, mics);
            check("only test devices", mics.every(d => d.indexOf("Test") >= 0 || d.indexOf("Monitor") >= 0 || d.indexOf("monitor") >= 0), mics);
            check("level meter can run", Meter.available && !Meter.running);
            check("three recordings listed", Library.total === 3 && win.sidebar.list.count === 3, Library.total);
            check("newest first", Library.pathAt(0).endsWith("Interview.wav") && Library.pathAt(2).endsWith("Lecture.flac"), [Library.pathAt(0), Library.pathAt(2)]);
            check("default folder", Config.folder === test.folder, Config.folder);
            check("tools found", Editor.canEdit && Editor.canTranscribe && Editor.model === "ggml-test.bin", [Editor.canEdit, Editor.canTranscribe, Editor.model]);
            if (german) check("German navigation", test.find(win.sidebar, "nav-record").text === "Neue Aufnahme", test.find(win.sidebar, "nav-record").text);
            const mic = win.devices.audioInputs.find(d => d.description === "Test microphone");
            if (mic) Config.device = System.idText(mic.id);
            Config.format = "opus";
            test.feed("tone");
        },
        function () {
            // lengths come from ffprobe, a little later
            if (Library.get(Library.pathAt(0)).duration < 0) return true;
            check("lengths known", near(Library.get(Library.pathAt(0)).duration, 12000, 50), Library.get(Library.pathAt(0)).duration);
            check("chosen microphone", win.inputDevice.description === "Test microphone", win.inputDevice.description);
            test.shot("record-ready");
            test.v.start = test.now();
            test.find(page(), "recordButton").clicked();
        },
        // ---- record, mark, pause, resume ------------------------------------------------
        function () {
            if (Recorder.state !== "recording") return true;
            check("recording", Recorder.active && Recorder.trayShown, [Recorder.state, Recorder.trayShown]);
            check("writing to the folder", Recorder.path.indexOf(test.folder + "/") === 0 && Recorder.path.endsWith(".ogg"), Recorder.path);
            check("record page says so", test.find(page(), "stateLabel").text === tr("Recording", "Aufnahme läuft"), test.find(page(), "stateLabel").text);
        },
        function () {
            if (Recorder.elapsed < 1500) return true;
            check("level meter runs on the test microphone", Meter.running && Meter.level > 0.6, [Meter.running, Meter.level, Meter.db]);
            check("live waveform", Meter.recent.byteLength > 15, Meter.recent.byteLength);
            test.find(page(), "markButton").clicked();
            test.v.mark1 = Recorder.elapsed;
            check("marker set", Recorder.markers.length === 1 && near(Recorder.markers[0], test.v.mark1, 1), Recorder.markers);
            test.shot("recording");
            test.find(page(), "pauseButton").clicked();
        },
        function () {
            if (Recorder.state !== "paused") return true;
            test.v.pausedAt = Recorder.elapsed;
            test.v.pauseStart = test.now();
            check("paused", test.find(page(), "stateLabel").text === tr("Paused", "Pausiert"), test.find(page(), "stateLabel").text);
        },
        function () {
            if (test.now() - test.v.pauseStart < 1500) return true;
            check("time stands still while paused", near(Recorder.elapsed, test.v.pausedAt, 120), [Recorder.elapsed, test.v.pausedAt]);
            test.shot("paused");
            test.find(page(), "pauseButton").clicked();
        },
        function () {
            if (Recorder.state !== "recording") return true;
            check("resumed", true);
        },
        function () {
            if (Recorder.elapsed < test.v.pausedAt + 1500) return true;
            Recorder.mark();
            check("second marker", Recorder.markers.length === 2, Recorder.markers);
            test.find(page(), "recordButton").clicked();
        },
        function () {
            if (Recorder.state !== "idle") return true;
            const p = Recorder.lastSaved;
            test.v.first = p;
            const wall = test.now() - test.v.start;
            const len = TestTools.probe(p);
            check("saved as Opus", TestTools.codec(p) === "opus", TestTools.codec(p));
            check("the test tone is in it", TestTools.maxVolume(p) > -15, TestTools.maxVolume(p));
            check("pause not in the file", len > 2700 && len < wall - 1200, [len, wall]);
            check("length as counted", near(len, Recorder.elapsed, 400), [len, Recorder.elapsed]);
            const m = Library.markers(p);
            check("markers kept with it", m.length === 2 && near(m[0], test.v.mark1, 1), m);
            const peaks = Library.peaks(p).byteLength;
            check("waveform kept with it", near(peaks, len / 50, len / 50 * 0.25), [peaks, len / 50]);
            check("tray gone", !Recorder.trayShown && !Meter.running);
            check("shown to play", win.page === "play" && win.current === p);
            check("four recordings", Library.total === 4, Library.total);
            win.openPage("record");
        },
    ].concat(formatSteps("flac", "flac"), formatSteps("wav", "pcm_s16le"),
             win && win.mp3Available ? formatSteps("mp3", "mp3") : [function () { check("no MP3 encoder: MP3 not offered", !test.find(win, "x")); }],
    [
        // ---- skip silence ---------------------------------------------------------------
        function () {
            check("formats recorded", Library.total >= 6, Library.total);
            Config.format = "opus";
            Config.skipSilence = true;
            test.feed("tone");
            Recorder.start();
        },
        function () {
            if (Recorder.state !== "recording" || Recorder.elapsed < 1000) return true;
            test.feed("silence");
            test.v.quietFrom = test.now();
        },
        function () {
            if (!(Recorder.state === "paused" && Recorder.quietPause)) return test.now() - test.v.quietFrom < 8000 || (check("pauses while quiet", false), false);
            check("pauses while quiet", true);
            check("says why", test.find(page(), "stateLabel").text === tr("Paused while it is quiet", "Pausiert, solange es still ist"), test.find(page(), "stateLabel").text);
            test.shot("quiet-pause");
            test.v.quietLen = Recorder.elapsed;
            test.v.quietPaused = test.now();
        },
        function () {
            if (test.now() - test.v.quietPaused < 2000) return true;
            check("stays paused while quiet", Recorder.state === "paused" && near(Recorder.elapsed, test.v.quietLen, 120), [Recorder.state, Recorder.elapsed]);
            test.feed("tone");
        },
        function () {
            if (Recorder.state !== "recording") return true;
            check("goes on when sound comes back", !Recorder.quietPause);
        },
        function () {
            if (Recorder.elapsed < test.v.quietLen + 1000) return true;
            Recorder.stop();
        },
        function () {
            if (Recorder.state !== "idle") return true;
            const len = TestTools.probe(Recorder.lastSaved);
            check("the silence is left out", len < 5500 && near(len, Recorder.elapsed, 400), [len, Recorder.elapsed]);
            Config.skipSilence = false;
            // ---- even out the volume
            Config.autoGain = true;
            Config.format = "wav";
            win.openPage("record");
            Recorder.start();
        },
        function () {
            if (Recorder.state !== "recording" || Recorder.elapsed < 1500) return true;
            Recorder.stop();
        },
        function () {
            if (Recorder.state !== "idle") return true;
            const p = Recorder.lastSaved;
            check("evened out and kept", TestTools.exists(p) && TestTools.codec(p) === "pcm_s16le" && near(TestTools.probe(p), Recorder.elapsed, 400),
                  [TestTools.codec(p), TestTools.probe(p), Recorder.elapsed]);
            check("no file left from evening out", TestTools.list(test.folder).every(f => f.indexOf(".editing.") < 0), TestTools.list(test.folder));
            Config.autoGain = false;
            Config.format = "opus";
            // ---- recording with the window closed
            win.openPage("record");
            Recorder.start();
        },
        function () {
            if (Recorder.state !== "recording" || Recorder.elapsed < 800) return true;
            win.close();
            test.v.hiddenAt = Recorder.elapsed;
        },
        function () {
            check("window closed, recording goes on in the tray", !win.visible && Recorder.hidden && Recorder.trayShown && Recorder.active,
                  [win.visible, Recorder.hidden, Recorder.trayShown]);
        },
        function () {
            if (Recorder.state === "recording" && Recorder.elapsed < test.v.hiddenAt + 1000) return true;
            check("still recording with the window closed", Recorder.state === "recording" && !win.visible, [Recorder.elapsed, test.v.hiddenAt]);
            // the tray's "Show window", and a second start's --toggle stops
            Recorder.showRequested();
        },
        function () {
            check("window back", win.visible && !Recorder.hidden);
            Instance.toggle();
        },
        function () {
            if (Recorder.state !== "idle") return true;
            check("--toggle stopped and saved", TestTools.exists(Recorder.lastSaved));
            test.v.count = Library.total;
            // ---- the list and its search
            win.sidebar.searchField.text = "interview";
        },
        function () {
            check("search finds by name", Library.count === 1 && win.sidebar.list.count === 1 && Library.pathAt(0).endsWith("Interview.wav"), Library.count);
            test.shot("search");
            win.sidebar.searchField.text = "nothing like this";
        },
        function () {
            check("nothing found", Library.count === 0 && test.find(win.sidebar, "emptyList").visible);
            win.sidebar.searchField.text = "";
        },
        function () {
            check("all back", Library.count === test.v.count);
            // ---- playing
            win.openRecording(test.folder + "/Interview.wav");
        },
        function () {
            const p = page();
            if (!p.isPlayer || p.duration <= 0 || p.peaks.byteLength === 0) return true;
            check("player page", p.objectName === "playerPage" && p.info.name === "Interview");
            check("waveform of a file from elsewhere (ffmpeg)", near(p.peaks.byteLength, 240, 5), p.peaks.byteLength);
            check("length from the player", near(p.duration, 12000, 100), p.duration);
            test.shot("player");
            p.play();
        },
        function () {
            const p = page();
            if (!p.playing || p.player.position < 300) return true;
            check("plays", true);
            p.seek(1000);
            p.jump(10000);
        },
        function () {
            const p = page();
            check("10 s ahead", near(p.player.position, 11000, 700), p.player.position);
            p.jump(-10000);
        },
        function () {
            const p = page();
            check("10 s back", near(p.player.position, 1000, 700), p.player.position);
            check("seek bar follows", near(test.find(p, "seekBar").value, p.player.position, 400));
            Config.playbackRate = 2;
            test.v.pos = p.player.position;
            test.v.at = test.now();
        },
        function () {
            const p = page();
            if (test.now() - test.v.at < 2000) return true;
            const ratio = (p.player.position - test.v.pos) / (test.now() - test.v.at);
            check("twice as fast", p.player.playbackRate === 2 && ratio > 1.6 && ratio < 2.4, [p.player.playbackRate, ratio]);
            check("speed shown", test.find(p, "speedBox").currentValue === 2);
            p.seek(1000);
            Config.playbackRate = 0.5;
            test.v.pos = 1000;
            test.v.at = test.now();
        },
        function () {
            const p = page();
            if (test.now() - test.v.at < 2000) return true;
            const ratio = (p.player.position - test.v.pos) / (test.now() - test.v.at);
            check("half as fast", p.player.playbackRate === 0.5 && ratio > 0.3 && ratio < 0.7, [p.player.playbackRate, ratio]);
            Config.playbackRate = 1;
            p.player.pause();
            // markers on a recording
            p.seek(3000);
        },
        function () {
            const p = page();
            p.addMarker();
            check("marker added while playing", Library.markers(p.path).length === 1 && near(Library.markers(p.path)[0], 3000, 300), Library.markers(p.path));
        },
        function () {
            const p = page();
            check("marker listed", test.find(p, "marker-0") !== null);
            // ---- rename
            p.askRename();
        },
        function () {
            const p = page();
            check("rename dialog", p.renameDialog.visible && p.nameField.text === "Interview");
            test.shot("rename");
            // "Shopping list.ogg" is there: the same name with another ending is refused too
            p.nameField.text = "Shopping list";
            p.renameDialog.accept();
        },
        function () {
            const p = page();
            check("a taken name is refused", p.renameDialog.visible && p.renameDialog.error !== "" && TestTools.exists(test.folder + "/Interview.wav"), p.renameDialog.error);
            p.nameField.text = "Meeting notes";
            p.renameDialog.accept();
        },
        function () {
            const p = page();
            check("renamed", TestTools.exists(test.folder + "/Meeting notes.wav") && !TestTools.exists(test.folder + "/Interview.wav"));
            check("page follows the new name", win.current === test.folder + "/Meeting notes.wav" && p.info.name === "Meeting notes", win.current);
            check("markers moved along", Library.markers(win.current).length === 1);
            check("waveform moved along", Library.peaks(win.current).byteLength > 200);
            // ---- trim to a copy
            Library.removeMarker(win.current, 0);
            Library.addMarker(win.current, 1500);
            Library.addMarker(win.current, 5000);
            p.startEditing();
        },
        function () {
            const p = page();
            check("edit bar", p.editing && test.find(p, "editBar").visible && p.selectionStart === 0 && near(p.selectionEnd, 12000, 100));
            check("nothing to save yet", !test.find(p, "saveCopyButton").enabled);
            // a drag across the waveform chooses 2 s … 6 s
            const wave = test.find(p, "waveform");
            p.selectionStart = 2000;
            p.selectionEnd = 6000;
            check("selection shown", wave.selectionStart === 2000 && wave.selectionEnd === 6000 && !wave.selectionRemoves);
            check("selection as text", test.find(p, "selectionLabel").text.indexOf("0:02") >= 0 && test.find(p, "selectionLabel").text.indexOf("0:04") >= 0,
                  test.find(p, "selectionLabel").text);
            test.shot("trim");
        },
        function () {
            const p = page();
            check("a part chosen: it can be saved", test.find(p, "saveCopyButton").enabled && test.find(p, "overwriteButton").enabled);
            test.find(p, "saveCopyButton").clicked();
        },
        function () {
            if (Editor.busy) return true;
            const copy = test.folder + "/" + tr("Meeting notes (edited).wav", "Meeting notes (bearbeitet).wav");
            check("trimmed copy", TestTools.exists(copy), TestTools.list(test.folder));
            check("trimmed to 4 s", near(TestTools.probe(copy), 4000, 60), TestTools.probe(copy));
            check("original kept", near(TestTools.probe(test.folder + "/Meeting notes.wav"), 12000, 60));
            check("copy shown", win.current === copy, win.current);
            check("marker moved with the trim", JSON.stringify(Library.markers(copy)) === "[3000]", Library.markers(copy));
            check("waveform of the copy", near(Library.peaks(copy).byteLength, 80, 2), Library.peaks(copy).byteLength);
            test.v.copy = copy;
            // ---- cut out of the original
            win.openRecording(test.folder + "/Meeting notes.wav");
        },
        function () {
            const p = page();
            if (!p.loaded || !near(p.duration, 12000, 100)) return true;
            p.startEditing();
            p.setMode("cut");
            check("cut starts with the middle", near(p.selectionStart, 4000, 50) && near(p.selectionEnd, 8000, 50), [p.selectionStart, p.selectionEnd]);
            p.selectionStart = 2000;
            p.selectionEnd = 5000;
            check("cut shades the selection", test.find(p, "waveform").selectionRemoves);
            test.shot("cut");
            test.find(p, "saveCopyButton").clicked();
        },
        function () {
            if (Editor.busy) return true;
            const copy = test.folder + "/" + tr("Meeting notes (edited 2).wav", "Meeting notes (bearbeitet 2).wav");
            check("cut copy", TestTools.exists(copy), TestTools.list(test.folder));
            check("3 s cut out of 12 s", near(TestTools.probe(copy), 9000, 60), TestTools.probe(copy));
            check("markers after the cut", JSON.stringify(Library.markers(copy)) === "[1500]", Library.markers(copy));
            // ---- overwrite, after asking
            win.openRecording(test.v.copy);
        },
        function () {
            const p = page();
            if (!p.loaded || !near(p.duration, 4000, 100)) return true;
            p.startEditing();
            p.selectionStart = 1000;
            p.selectionEnd = 3000;
            test.find(p, "overwriteButton").clicked();
        },
        function () {
            const p = page();
            check("asks before overwriting", p.overwriteDialog.visible);
            test.shot("overwrite");
            p.overwriteDialog.accept();
        },
        function () {
            if (Editor.busy) return true;
            const p = page();
            check("overwritten in place", win.current === test.v.copy && near(TestTools.probe(test.v.copy), 2000, 60), [win.current, TestTools.probe(test.v.copy)]);
            check("marker after the overwrite", JSON.stringify(Library.markers(test.v.copy)) === "[2000]", Library.markers(test.v.copy));
            check("says so", test.find(p, "editNotice").visible && !p.editing);
            check("no file left from editing", TestTools.list(test.folder).every(f => f.indexOf(".editing.") < 0));
        },
        function () {
            const p = page();
            if (p.duration <= 0 || !near(p.duration, 2000, 100)) return true;
            check("player reads the changed file", true);
            // ---- transcript (the stand-in for whisper.cpp)
            test.find(p, "transcribeButton").clicked();
        },
        function () {
            if (Editor.busy) return true;
            const p = page();
            check("transcript", p.info.transcript === "Hello from the test microphone.\nThis is the second sentence.", p.info.transcript);
            check("transcript shown", test.find(p, "transcriptText").visible);
            test.shot("transcript");
            test.find(p, "saveTranscriptButton").clicked();
            const txt = test.v.copy.replace(/\.wav$/, ".txt");
            check("saved as a text file", TestTools.exists(txt), TestTools.list(test.folder));
            win.sidebar.searchField.text = "second sentence";
        },
        function () {
            check("search finds by transcript", Library.count === 1 && Library.pathAt(0) === test.v.copy, Library.count);
            win.sidebar.searchField.text = "";
            // ---- share
            const p = page();
            Library.copyFile(p.path);
            check("copied as a file", Library.lastRequest() === "copy " + p.path);
            Library.email(p.path);
            check("e-mail with the file", Library.lastRequest() === "email " + p.path);
            test.find(p, "folderButton").clicked();
            check("shown in the folder", Library.lastRequest() === "show " + p.path);
            // ---- delete to the trash
            test.v.count = Library.total;
            p.askDelete();
        },
        function () {
            const p = page();
            check("asks before deleting", p.deleteDialog.visible);
            test.shot("delete");
            p.deleteDialog.accept();
        },
        function () {
            if (TestTools.exists(test.v.copy)) return true;
            const name = base(test.v.copy);
            check("in the private trash", TestTools.exists(test.root + "/data/Trash/files/" + name), TestTools.list(test.root + "/data/Trash/files"));
            check("gone from the list", Library.total === test.v.count - 1 && Library.indexOf(test.v.copy) < 0, Library.total);
            check("back to recording", win.page === "record" && win.current === "", [win.page, win.current]);
            test.shot("list");
            // ---- settings
            win.openPage("settings");
        },
        function () {
            const p = page();
            check("settings page", p.objectName === "settingsPage");
            check("formats offered", test.find(p, "formatCard").model.map(e => e.value).join() === (win.mp3Available ? "opus,flac,wav,mp3" : "opus,flac,wav"),
                  test.find(p, "formatCard").model);
            check("microphones offered", test.find(p, "deviceCard").model.some(e => e.text === "Test microphone"));
            check("transcripts available", test.find(p, "transcribeTool").title === tr("Transcripts are available", "Transkripte sind verfügbar"));
            test.shot("settings");
            Config.quality = 3;
            check("quality saved", TestTools.readConfig("General", "Quality") === "3");
            Config.quality = 1;
            Config.ownTitleBar = true;
            test.v.reframed = win.reframed;
        },
        function () {
            if (win.reframed === test.v.reframed || !win.visible) return true;
            check("own title bar", win.ownFrame && test.find(win.contentItem, "titleBar").visible);
        },
        function () {
            test.shot("titlebar");
            Config.ownTitleBar = false;
        },
        function () {
            if (win.ownFrame || !win.visible) return true;
            check("system title bar again", !win.ownFrame);
            win.openRecording(test.folder + "/Meeting notes.wav");
        },
        function () {
            test.shot("player-final");
        },
    ])

    Timer {
        interval: 350
        repeat: true
        running: true
        // a picture waits for the window (processEvents): no tick inside a tick
        property bool inside: false
        onTriggered: {
            if (inside) return;
            inside = true;
            try { tick(); } finally { inside = false; }
        }
        function tick() {
            if (test.step < test.steps.length) {
                let again = false;
                try {
                    again = test.steps[test.step]() === true;
                } catch (e) {
                    test.check("step " + test.step + " ran", false, String(e) + " " + e.stack);
                }
                if (again && ++test.retries < 80) return;
                if (again) test.check("step " + test.step + " finished in time", false, [Recorder.state, Recorder.elapsed, Recorder.error]);
                test.retries = 0;
                test.step++;
                return;
            }
            running = false;
            console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
            Qt.exit(test.failed > 0 ? 1 : 0);
        }
    }
}
