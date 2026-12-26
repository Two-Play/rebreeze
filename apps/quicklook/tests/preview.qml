/*
    Opens the quick preview on the test files of every kind (made by
    tests/make-files.sh) and goes through them with the arrow keys like a
    person: the right previewer for each, zoom, pages, the media loaded,
    the colours of code, an archive's list, a font, a folder counted, the
    fallback for the unknown and for a file that is gone; the header's
    buttons, full screen, the window's size and place, Space and Esc, and
    a second start that reuses the window. With
    REBREEZE_QUICKLOOK_SHOTS=folder it saves a picture of each step.
    Run it with tests/run.sh (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.QuickLook
import ReBreeze.Ui.Native as Native

Item {
    id: test
    property var win: null
    property int failed: 0
    property int passed: 0
    readonly property bool german: TestTools.env("LANGUAGE") === "de"
    readonly property string dir: "file://" + testDir + "/"
    // the files in the order the arrow keys go through them
    readonly property var names: ["photo.png", "anim.gif", "anim.webp", "drawing.svg", "doc.pdf", "clip.mp4", "song.mp3", "code.py",
        "main.cpp", "README.md", "archive.zip", "bundle.tar.gz", "font.ttf", "cube.obj", "Folder", "data.bin", "gone.txt"]
    readonly property var urls: names.map(n => dir + n)

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function note(text) { console.warn("NOTE", text) }
    function shot(name) {
        if (testOutput === "") return;
        console.warn("SHOT", name, TestTools.grab(win, testOutput + "/" + name + ".png"));
    }
    function key(k, mods, text) { TestTools.key(win, k, mods || 0, text || "") }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const f = find(kids[i], name);
            if (f) return f;
        }
        if (item.contentItem && item.contentItem !== item && kids.indexOf(item.contentItem) < 0) return find(item.contentItem, name);
        return null;
    }
    function item() { return win.viewer.item }
    function tr(en, de) { return german ? de : en }
    function at(name) { return Preview.current.name === name }
    // the previewer of the shown file has loaded
    function loaded(previewer) {
        return win.viewer.status === 1 && item() !== null && win.previewer === previewer && item().info.url === Preview.current.url;
    }
    // the window is in the middle of the screen (KWin's script)
    function centred() {
        const g = win.windowGlass;
        if (!g.mica) return false;
        return Math.abs(g.offset.x - (1280 - win.width) / 2) <= 2 && Math.abs(g.offset.y - (800 - win.height) / 2) <= 2;
    }
    function exists(name) { return Preview.describe(dir + name).exists === true }

    Component.onCompleted: {
        const c = Qt.createComponent("qrc:/qml/Main.qml");
        win = c.createObject(null);
        check("window created", win !== null, c.errorString());
        if (!win) Qt.exit(1);
    }

    // ---- the steps: [what is done, what to wait for (optional)] ------------------------------
    property int step: 0
    property int waited: 0
    property var waiting: null
    readonly property int timeout: 100     // ticks of 100 ms
    // the window has its size and the previewer has faded in (for the pictures)
    property string lastSize
    property int stable: 0
    function settled() { return stable >= 3 && win.viewer.opacity === 1 }
    Timer {
        interval: 100
        repeat: true
        running: test.win !== null
        onTriggered: {
            const size = test.win.width + "x" + test.win.height;
            if (size === test.lastSize) test.stable++;
            else {
                test.stable = 0;
                test.lastSize = size;
            }
            if (test.waiting) {
                if (!(test.waiting.until() && test.settled()) && ++test.waited < test.timeout) return;
                if (test.waited >= test.timeout) test.check("in time: " + test.waiting.name, false);
                test.waiting = null;
            }
            if (test.step >= test.steps.length) {
                running = false;
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                return;
            }
            const s = test.steps[test.step++];
            const until = s();
            if (typeof until === "function") {
                test.waited = 0;
                test.waiting = { name: "step " + test.step, until: until };
            }
        }
    }

    readonly property var steps: [
        function () {
            check("the files are there", exists("photo.png") && exists("Folder") && !exists("gone.txt"));
            check("no window yet", !win.visible && !Preview.shown);
            Preview.show(urls, 0, "");
            // the window grows to the picture once it is read
            return () => win.visible && loaded("ImagePreview") && item().ready && win.width > win.minimumWidth;
        },
        // ---- pictures ---------------------------------------------------------------------
        function () {
            check("shown", Preview.shown && win.visible);
            check("picture: the image previewer", Preview.current.kind === "image" && win.previewer === "ImagePreview", Preview.current.kind);
            check("its size in the header", win.titleBar.detail === "1600 × 1000", win.titleBar.detail);
            check("count in the header", win.titleBar.facts.indexOf(tr("1 of 17", "1 von 17")) >= 0, win.titleBar.facts);
            check("name in the header", find(win.titleBar, "fileName").text === "photo.png");
            check("open with an app", win.titleBar.openButton.visible && win.titleBar.openButton.text.indexOf(tr("Open with", "Öffnen mit")) === 0, win.titleBar.openButton.text);
            // a large picture: most of the screen, not more
            check("window as large as the picture allows", win.width <= Math.ceil(1280 * 0.85) && win.width >= 1280 * 0.85 - 2 && win.height <= Math.ceil(800 * 0.85),
                  [win.width, win.height]);
            check("fitted", item().fitted && item().zoom < 1, item().zoom);
            check("glass", win.windowGlass.z < 0);
            return () => centred();
        },
        function () {
            check("in the middle of the screen", centred(), [win.windowGlass.offset, win.width, win.height]);
            test.shot("image");
            key(Qt.Key_Plus, 0, "+");
            const fit = item().fitScale;
            check("zoom in", !item().fitted && Math.abs(item().zoom - fit * 1.25) < 0.01, [item().zoom, fit]);
            key(Qt.Key_Minus, 0, "-");
            check("zoom out", Math.abs(item().zoom - fit) < 0.01, item().zoom);
            item().zoomReal();
            check("real size", item().percent === 100 && test.find(item(), "zoomLevel").text === tr("100 %", "100 %"));
            test.shot("image-zoomed");
            key(Qt.Key_0, 0, "0");
            check("fit again", item().fitted);
            key(Qt.Key_Right);
            return () => at("anim.gif") && loaded("ImagePreview") && item().ready;
        },
        function () {
            check("GIF: animated", item().animated && item().picture.frameCount === 3 && item().picture.playing, [item().animated, item().picture.frameCount]);
            check("a small picture: a small window", win.width === win.minimumWidth, win.width);
            check("arrow key: next file", Preview.index === 1);
            key(Qt.Key_Right);
            return () => at("anim.webp") && loaded("ImagePreview") && item().ready;
        },
        function () {
            check("WebP: animated", item().animated && item().picture.frameCount === 2, [item().animated, item().picture ? item().picture.frameCount : -1]);
            key(Qt.Key_Down);
            return () => at("drawing.svg") && loaded("ImagePreview") && item().ready;
        },
        function () {
            check("SVG: drawn", item().vector && item().natural.width === 400 && item().natural.height === 300, item().natural);
            check("SVG: sharp", item().picture.sourceSize.width >= item().picture.width, [item().picture.sourceSize, item().picture.width]);
            test.shot("svg");
            key(Qt.Key_Right);
            return () => at("doc.pdf") && loaded("PdfPreview") && item().ready;
        },
        // ---- PDF ------------------------------------------------------------------------------
        function () {
            check("PDF: pages", item().pages === 2 && win.titleBar.detail === tr("2 pages", "2 Seiten"), [item().pages, win.titleBar.detail]);
            check("PDF: the window takes the page's shape", win.height > win.width, [win.width, win.height]);
            return () => centred();
        },
        function () {
            check("PDF: centred after the size changed", centred(), [win.windowGlass.offset, win.width, win.height]);
            test.shot("pdf");
            key(Qt.Key_PageDown);
            return () => item().currentPage === 1;
        },
        function () {
            check("PDF: next page", item().currentPage === 1 && test.find(item(), "pageChip").visible);
            key(Qt.Key_Right);
            if (!exists("clip.mp4")) {
                note("no video and music (no ffmpeg) – not tested");
                Preview.index = 7;
                return () => at("code.py") && loaded("TextPreview");
            }
            return () => at("clip.mp4") && loaded("MediaPreview") && item().loaded && item().frame.width > 0;
        },
        // ---- video and music -------------------------------------------------------------------
        function () {
            if (at("clip.mp4")) {
                check("video: the media previewer", item().video && win.previewer === "MediaPreview");
                check("video: its size", item().frame.width === 320 && item().frame.height === 240, item().frame);
                check("video: length in the header", win.titleBar.detail.indexOf("0:02") === 0, win.titleBar.detail);
                check("video: plays at once", item().player.playbackState === 1, item().player.playbackState);
                test.shot("video");
                key(Qt.Key_Right);
                return () => at("song.mp3") && loaded("MediaPreview") && item().loaded;
            }
        },
        function () {
            if (at("song.mp3")) {
                check("music: the media previewer", !item().video && win.previewer === "MediaPreview");
                check("music: title and artist", item().title === "Test Tone" && item().artist === "Test Artist", [item().title, item().artist]);
                test.find(item(), "playButton").clicked();
                check("music: pause", item().player.playbackState !== 1, item().player.playbackState);
                test.shot("audio");
                key(Qt.Key_Right);
                return () => at("code.py") && loaded("TextPreview") && item().language !== "";
            }
        },
        // ---- text and code ---------------------------------------------------------------------
        function () {
            check("code: the text previewer", win.previewer === "TextPreview" && item().text.indexOf("def greet") >= 0);
            check("code: Python colours", item().language === "Python", item().language);
            check("code: lines", item().lines === 11 && win.titleBar.detail.indexOf(tr("11 lines", "11 Zeilen")) === 0, [item().lines, win.titleBar.detail]);
            check("code: keys stay with the window", !test.find(item(), "textEdit").activeFocus && win.keys.activeFocus);
            test.shot("code");
            key(Qt.Key_Right);
            return () => at("main.cpp") && loaded("TextPreview") && item().language !== "";
        },
        function () {
            check("C++ colours", item().language === "C++", item().language);
            key(Qt.Key_Right);
            return () => at("README.md") && loaded("MarkdownPreview");
        },
        function () {
            const md = item().document;
            const plain = md.getText(0, md.length);
            check("Markdown: rendered", md.textFormat === TextEdit.MarkdownText && plain.indexOf("Test notes") === 0 && plain.indexOf("#") < 0 && plain.indexOf("**") < 0,
                  plain.substring(0, 40));
            check("Markdown: a picture is not loaded, its text stays", plain.indexOf("remote picture") >= 0 && plain.indexOf("\ufffc") < 0, plain.slice(-90));
            test.shot("markdown");
            key(Qt.Key_Right);
            return () => at("archive.zip") && loaded("ArchivePreview") && !item().loading && item().summary.count !== undefined;
        },
        // ---- archives --------------------------------------------------------------------------
        function () {
            const s = item().summary;
            check("zip: listed", s.files === 3 && s.folders === 1 && Preview.entries.length === 4, [s, Preview.entries.length]);
            check("zip: folders and files", Preview.entries.some(e => e.path === "pictures/two.txt" && e.depth === 1 && e.sizeText !== ""), Preview.entries.map(e => e.path));
            check("zip: summary in the header", win.titleBar.detail.indexOf(tr("3 files, 1 folder", "3 Dateien, 1 Ordner")) === 0, win.titleBar.detail);
            test.shot("archive");
            key(Qt.Key_Right);
            return () => at("bundle.tar.gz") && loaded("ArchivePreview") && !item().loading && item().summary.count !== undefined;
        },
        function () {
            check("tar.gz: listed", Preview.entries.some(e => e.path === "project/docs/notes.md") && item().summary.files === 2, Preview.entries.map(e => e.path));
            key(Qt.Key_Right);
            if (!exists("font.ttf")) {
                note("no TrueType font on the system – fonts not tested");
                Preview.index = 13;
                return () => at("cube.obj");
            }
            return () => at("font.ttf") && loaded("FontPreview") && item().family !== "";
        },
        // ---- font, 3D model --------------------------------------------------------------------
        function () {
            if (at("font.ttf")) {
                check("font: its name", test.find(item(), "fontFamily").text === item().family && win.titleBar.detail === item().family);
                check("font: sample", item().sample === tr("The quick brown fox jumps over the lazy dog.", "Zwölf Boxkämpfer jagen Viktor quer über den großen Sylter Deich."), item().sample);
                test.shot("font");
                key(Qt.Key_Right);
            }
            return () => at("cube.obj") && win.viewer.status === 1 && item() !== null && (win.previewer === "InfoPreview" || (item().measured && item().yaw !== 30 && item().children[0].opacity === 1));
        },
        function () {
            check("3D model: kind", Preview.current.kind === "model", Preview.current.kind);
            if (win.previewer === "ModelPreview") check("3D model: loaded", item().ready && Math.abs(item().radius - Math.sqrt(3)) < 0.01, item().radius);
            else note("3D model could not be shown here – the facts instead");
            test.shot("model");
            key(Qt.Key_Right);
            return () => at("Folder") && loaded("InfoPreview") && Preview.folder.counting === false;
        },
        // ---- folder, unknown, gone -------------------------------------------------------------
        function () {
            check("folder: counted", Preview.folder.items === 3 && Preview.folder.files === 3 && Preview.folder.folders === 1, Preview.folder);
            check("folder: shown", test.find(item(), "contentsRow").value === tr("3 files, 1 folder", "3 Dateien, 1 Ordner"), test.find(item(), "contentsRow").value);
            check("folder: items in the header", win.titleBar.detail === tr("3 items", "3 Elemente"), win.titleBar.detail);
            test.shot("folder");
            key(Qt.Key_Right);
            return () => at("data.bin") && loaded("InfoPreview");
        },
        function () {
            check("unknown: the facts", Preview.current.kind === "other" && test.find(item(), "infoName").text === "data.bin");
            check("unknown: its size", test.find(item(), "sizeRow").value === tr("4.0 KiB", "4,0 KiB"), test.find(item(), "sizeRow").value);
            check("unknown: a big icon", test.find(item(), "bigIcon").visible);
            test.shot("other");
            key(Qt.Key_Right);
            return () => at("gone.txt") && loaded("InfoPreview");
        },
        function () {
            check("gone: said so", Preview.current.kind === "missing" && !win.titleBar.openButton.visible);
            key(Qt.Key_Right);
            check("last file: stays", Preview.index === 16);
            key(Qt.Key_Left);
            return () => at("data.bin");
        },
        function () {
            check("arrow key: back", Preview.index === 15);
            Preview.index = 7;
            return () => at("code.py") && loaded("TextPreview");
        },
        // ---- the header's buttons and the keys -----------------------------------------------
        function () {
            test.find(win.titleBar, "copyButton").clicked();
            check("copy: the file on the clipboard", Preview.clipboardUrls().indexOf(dir + "code.py") >= 0, Preview.clipboardUrls());
            check("copy: said so", win.titleBar.copied);
            test.find(win.titleBar, "locationButton").clicked();
            check("location", Preview.current.located === true);
            key(Qt.Key_F, 0, "f");
            return () => win.fullScreen && win.width === 1280;
        },
        function () {
            check("full screen", win.fullScreen && win.height === 800 && win.corners === 0);
            test.shot("fullscreen");
            test.find(win.titleBar, "fullScreenButton").clicked();
            return () => !win.fullScreen && win.width < 1280;
        },
        function () {
            check("full screen left", !win.fullScreen);
            win.titleBar.openButton.clicked();
            return () => !Preview.shown && !win.visible;
        },
        function () {
            check("open: the app, and the preview closes", Preview.current.opened === true && !win.visible);
            Preview.show(urls, 1, "");
            return () => win.visible && at("anim.gif") && loaded("ImagePreview");
        },
        function () {
            check("shown again", win.visible && win.keys.activeFocus);
            key(Qt.Key_Space, 0, " ");
            check("Space closes", !Preview.shown);
            return () => !win.visible;
        },
        function () {
            Preview.toggle(urls, 3, "");
            check("toggle opens", Preview.shown && Preview.index === 3);
            Preview.update(urls, 4);
            check("update while open", Preview.index === 4);
            return () => win.visible && loaded("PdfPreview");
        },
        function () {
            key(Qt.Key_Escape);
            check("Esc closes", !Preview.shown);
            Preview.update(urls, 9);
            check("no update while closed", !Preview.shown && Preview.index === 4);
            // a second start of the program hands its file to this one
            TestTools.startAgain([testDir + "/main.cpp"]);
            return () => Preview.shown && at("main.cpp") && loaded("TextPreview");
        },
        function () {
            check("second start: reuses the window", Preview.count === 1 && win.visible);
            check("one file: no arrows", !test.find(win.titleBar, "nextButton").visible);
            TestTools.startAgain([testDir + "/code.py", "--list", testDir + "/README.md", testDir + "/code.py", testDir + "/main.cpp"]);
            return () => Preview.count === 3 && at("code.py");
        },
        function () {
            check("second start with a list", Preview.index === 1 && Preview.files[0] === dir + "README.md", Preview.files);
            check("arrows in the header", test.find(win.titleBar, "nextButton").visible && test.find(win.titleBar, "previousButton").enabled);
            test.shot("list");
        }
    ]
}
