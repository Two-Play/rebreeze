/*
    The recorder window: the recordings on the left (search, the list,
    the settings at the bottom), on the rounded surface beside them a new
    recording, the recording chosen in the list, or the settings.

    The sound is recorded here, with QtMultimedia: a CaptureSession with
    the chosen microphone (AudioInput) and a MediaRecorder in the chosen
    format. Recorder (C++) asks it to start, pause and stop and hears
    back. Closing the window while recording keeps it running in the tray.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import QtMultimedia
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 52
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 36
    minimumHeight: Kirigami.Units.gridUnit * 26
    visible: true
    title: i18n("Voice Recorder")

    // ---- frame ------------------------------------------------------------------------
    // with the own title bar the app draws the frame (client side)
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    Connections {
        target: Config
        function onChanged() {
            if (Config.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            const wasVisible = win.visible;
            win.visible = false;
            Qt.callLater(() => {
                Config.releaseWindow(win);
                win.ownFrame = Config.ownTitleBar;
                win.reframed++;
                if (!wasVisible) return;
                if (wasMaximized) win.showMaximized();
                else win.showNormal();
                win.requestActivate();
            });
        }
    }
    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    function toggleMaximized() {
        if (maximized) showNormal();
        else showMaximized();
    }
    readonly property int corners: ownFrame && !maximized ? Style.windowRadius : 0
    color: corners > 0 ? "transparent" : Style.windowBackground

    WindowGlass { id: glass; window: win; radius: win.corners }
    readonly property alias windowGlass: glass

    // closing while recording: the recording goes on in the tray
    onClosing: close => {
        if (Recorder.active) {
            close.accepted = false;
            win.hide();
            Recorder.hidden = true;
        } else {
            Qt.quit();
        }
    }
    function bringUp() {
        Recorder.hidden = false;
        System.activate(win);
    }
    Connections {
        target: Instance
        function onActivateRequested() { win.bringUp(); }
    }

    // ---- pages ------------------------------------------------------------------------
    // "record", "play" (the recording in current) or "settings"
    property string page: "record"
    property string current: ""
    readonly property alias pageLoader: pageLoader
    readonly property alias sidebar: sidebar

    function openRecording(path) {
        if (path === "") return;
        current = path;
        page = "play";
    }
    function openPage(p) {
        page = p;
    }

    // a recording that goes away (trash, rename) is followed
    Connections {
        target: Library
        function onRenamed(from, to) { if (win.current === from) win.current = to; }
        function onTrashed(path) {
            if (win.current !== path) return;
            win.current = "";
            if (win.page === "play") win.page = "record";
        }
    }

    // ---- recording: QtMultimedia ------------------------------------------------------
    MediaDevices { id: devices }
    readonly property alias devices: devices
    // the chosen microphone, or the default when it is not there
    readonly property var inputDevice: {
        const list = devices.audioInputs;
        for (let i = 0; i < list.length; ++i)
            if (Config.device !== "" && System.idText(list[i].id) === Config.device) return list[i];
        return devices.defaultAudioInput;
    }
    readonly property bool deviceMissing: devices.audioInputs.length === 0

    readonly property alias mediaRecorder: mediaRecorder
    CaptureSession {
        id: capture
        audioInput: AudioInput {
            id: mic
            device: win.inputDevice
        }
        recorder: MediaRecorder {
            id: mediaRecorder
            property bool started: false
            onDurationChanged: if (started) Recorder.elapsed = mediaRecorder.duration
            onRecorderStateChanged: {
                if (recorderState === MediaRecorder.RecordingState) {
                    if (!started) {
                        started = true;
                        Recorder.recordingStarted(System.localPath(actualLocation));
                    } else {
                        Recorder.recordingPaused(false);
                    }
                } else if (recorderState === MediaRecorder.PausedState) {
                    Recorder.recordingPaused(true);
                } else if (started) {
                    started = false;
                    Recorder.recordingFinished(System.localPath(actualLocation), duration);
                }
            }
            onErrorOccurred: (code, text) => {
                const wasStarted = started;
                started = false;
                if (wasStarted && recorderState !== MediaRecorder.StoppedState) stop();
                Recorder.recordingFailed(text !== "" ? text : i18n("The microphone could not be recorded."));
            }
        }
    }
    function applyFormat() {
        const f = Config.format;
        const fmt = mediaRecorder.mediaFormat;
        if (f === "flac") { fmt.fileFormat = MediaFormat.FLAC; fmt.audioCodec = MediaFormat.AudioCodec.FLAC; }
        else if (f === "wav") { fmt.fileFormat = MediaFormat.Wave; fmt.audioCodec = MediaFormat.AudioCodec.Wave; }
        else if (f === "mp3") { fmt.fileFormat = MediaFormat.MP3; fmt.audioCodec = MediaFormat.AudioCodec.MP3; }
        else { fmt.fileFormat = MediaFormat.Ogg; fmt.audioCodec = MediaFormat.AudioCodec.Opus; }
        mediaRecorder.mediaFormat = fmt;
        const rate = Config.bitRate(f, Config.quality);
        if (rate > 0) {
            mediaRecorder.encodingMode = MediaRecorder.AverageBitRateEncoding;
            mediaRecorder.audioBitRate = rate;
        } else {
            mediaRecorder.encodingMode = MediaRecorder.ConstantQualityEncoding;
            mediaRecorder.audioBitRate = -1;
        }
        mediaRecorder.quality = [MediaRecorder.LowQuality, MediaRecorder.NormalQuality, MediaRecorder.HighQuality, MediaRecorder.VeryHighQuality][Config.quality];
    }
    // what this computer can write: Opus, FLAC and WAV always, MP3 if there is an encoder
    readonly property bool mp3Available: {
        const codecs = mediaRecorder.mediaFormat.supportedAudioCodecs(MediaFormat.Encode);
        return codecs.indexOf(MediaFormat.AudioCodec.MP3) >= 0;
    }

    Connections {
        target: Recorder
        function onStartRequested(path) {
            win.applyFormat();
            mediaRecorder.outputLocation = System.fileUrl(path);
            mediaRecorder.record();
            if (win.page !== "record") win.page = "record";
        }
        function onStopRequested() { mediaRecorder.stop(); }
        function onPauseRequested() { mediaRecorder.pause(); }
        function onResumeRequested() { mediaRecorder.record(); }
        function onShowRequested() { win.bringUp(); }
        function onSaved(path) {
            // the new recording, ready to play
            if (win.page === "record") win.openRecording(path);
        }
    }

    // ---- keys -------------------------------------------------------------------------
    Shortcut {
        sequence: "Ctrl+R"
        onActivated: Recorder.toggle()
    }
    Shortcut {
        sequence: "Ctrl+M"
        enabled: Recorder.active
        onActivated: Recorder.mark()
    }
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: win.openPage("record")
    }
    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: sidebar.focusSearch()
    }
    Shortcut { sequences: [StandardKey.Preferences]; onActivated: win.openPage("settings") }
    Shortcut { sequences: [StandardKey.Close]; onActivated: win.close() }
    Shortcut {
        sequences: [StandardKey.Quit]
        // a recording is stopped and saved first
        onActivated: if (!Recorder.active) Qt.quit()
    }

    // ---- layout -----------------------------------------------------------------------
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: win.corners
        visible: false
        layer.enabled: win.corners > 0
    }
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: win.corners > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            TitleBar {
                objectName: "titleBar"
                visible: win.ownFrame
                window: win
                iconSource: "audio-input-microphone"
                Layout.fillWidth: true
            }
            Item { implicitHeight: Kirigami.Units.smallSpacing; visible: !win.ownFrame }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Sidebar {
                    id: sidebar
                    objectName: "sidebar"
                    page: win.page
                    current: win.page === "play" ? win.current : ""
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 15
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 15
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    onRecordingClicked: path => win.openRecording(path)
                    onPageClicked: name => win.openPage(name)
                }

                ContentSurface {
                    Loader {
                        id: pageLoader
                        objectName: "pageLoader"
                        anchors.fill: parent
                        clip: true
                        sourceComponent: win.page === "settings" ? settingsPage
                            : win.page === "play" && win.current !== "" ? playerPage : recordPage
                        transform: Translate { id: shift }
                        ParallelAnimation {
                            id: enter
                            NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                            NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                        }
                        onLoaded: {
                            shift.y = Kirigami.Units.gridUnit;
                            enter.restart();
                        }
                    }
                }
            }
        }
    }

    Component { id: recordPage; RecordPage { window: win } }
    Component { id: playerPage; PlayerPage { path: win.current } }
    Component { id: settingsPage; SettingsPage { window: win } }

    // ---- own frame: resizing at the edges and a thin outline ----------------------------
    Repeater {
        model: win.ownFrame && !win.maximized ? [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.TopEdge | Qt.LeftEdge, c: Qt.SizeFDiagCursor }, { e: Qt.BottomEdge | Qt.RightEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.TopEdge | Qt.RightEdge, c: Qt.SizeBDiagCursor }, { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }] : []
        delegate: MouseArea {
            required property var modelData
            readonly property int edge: modelData.e
            readonly property int grip: 5
            readonly property int corner: 14
            z: 100
            x: (edge & Qt.RightEdge) ? win.width - (edge & (Qt.TopEdge | Qt.BottomEdge) ? corner : grip) : 0
            y: (edge & Qt.BottomEdge) ? win.height - (edge & (Qt.LeftEdge | Qt.RightEdge) ? corner : grip) : 0
            width: (edge & (Qt.LeftEdge | Qt.RightEdge)) ? ((edge & (Qt.TopEdge | Qt.BottomEdge)) ? corner : grip) : win.width
            height: (edge & (Qt.TopEdge | Qt.BottomEdge)) ? ((edge & (Qt.LeftEdge | Qt.RightEdge)) ? corner : grip) : win.height
            parent: win.contentItem
            cursorShape: modelData.c
            hoverEnabled: true
            onPressed: win.startSystemResize(edge)
        }
    }
    Rectangle {
        parent: win.contentItem
        anchors.fill: parent
        z: 99
        visible: win.ownFrame && !win.maximized
        color: "transparent"
        border.color: Style.separator
        radius: win.corners
    }

    Component.onCompleted: {
        ownFrame = Config.ownTitleBar;
        // started by the shortcut (--toggle): recording at once
        if (startRecording) Recorder.start();
    }
}
