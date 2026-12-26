/*
    One recording: its name and facts, the waveform (a click seeks, the
    played part in the accent colour, markers as pins), the time, the
    buttons (10 s back, play, 10 s ahead), the speed, the markers, the
    transcript and the simple edits (EditBar: trim or cut out a part
    chosen on the waveform).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtMultimedia
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

ScrollPage {
    id: page
    objectName: "playerPage"

    required property string path
    readonly property bool isPlayer: true

    // what the list knows about it, read again when it changes
    property int revision: 0
    readonly property var info: { revision; Library.count; return Library.get(path); }
    property var peaks: { revision; return Library.peaks(path); }
    readonly property var markers: info.markers || []
    // the player's length once it has read this file (before that it may
    // still have the last one's), else the one the list knows
    readonly property bool loaded: player.mediaStatus === MediaPlayer.LoadedMedia || player.mediaStatus === MediaPlayer.BufferedMedia
        || player.mediaStatus === MediaPlayer.BufferingMedia || player.mediaStatus === MediaPlayer.StalledMedia || player.mediaStatus === MediaPlayer.EndOfMedia
    readonly property real duration: loaded && player.duration > 0 ? player.duration : Math.max(0, info.duration || 0)
    Connections {
        target: Library
        function onChangedRecording(p) { if (p === page.path) page.revision++; }
        function onPeaksReady(p) { if (p === page.path) page.revision++; }
    }

    // ---- playback ---------------------------------------------------------------------
    readonly property alias player: player
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    MediaPlayer {
        id: player
        source: page.path !== "" ? System.fileUrl(page.path) : ""
        audioOutput: AudioOutput { id: output }
        playbackRate: Config.playbackRate
        pitchCompensation: true
        onErrorOccurred: (code, text) => page.playError = text
    }
    property string playError: ""
    function play() {
        if (player.position >= duration - 50 && duration > 0) player.position = 0;
        player.play();
    }
    function togglePlay() {
        if (playing) player.pause();
        else play();
    }
    function seek(ms) {
        player.position = Math.max(0, Math.min(duration, Math.round(ms)));
    }
    function jump(by) { seek(player.position + by); }
    // a recording that was edited in place: read it again
    function reload() {
        const wasPlaying = playing;
        player.stop();
        player.source = "";
        player.source = System.fileUrl(page.path);
        if (wasPlaying) player.play();
    }

    // ---- editing ----------------------------------------------------------------------
    property bool editing: false
    // "trim": keep the selection; "cut": remove it
    property string editMode: "trim"
    property real selectionStart: 0
    property real selectionEnd: 0
    property string editMessage: ""
    property bool editFailed: false
    function startEditing() {
        player.pause();
        editMode = "trim";
        selectionStart = 0;
        selectionEnd = duration;
        editMessage = "";
        editing = true;
    }
    function setMode(m) {
        editMode = m;
        // a cut starts with the middle third, a trim with everything
        if (m === "cut" && selectionStart <= 0 && selectionEnd >= duration) {
            selectionStart = Math.round(duration / 3);
            selectionEnd = Math.round(duration * 2 / 3);
        } else if (m === "trim" && selectionEnd <= selectionStart) {
            selectionStart = 0;
            selectionEnd = duration;
        }
    }
    function applyEdit(overwrite) {
        player.stop();
        const a = Math.round(selectionStart), b = Math.round(selectionEnd);
        const ok = editMode === "cut" ? Editor.cut(path, a, b, overwrite) : Editor.trim(path, a, b, overwrite);
        if (!ok) {
            editFailed = true;
            editMessage = i18n("This recording cannot be edited.");
        }
    }
    readonly property bool selectionValid: selectionEnd - selectionStart >= 100
        && (editMode === "cut" ? selectionEnd - selectionStart < duration - 100 : !(selectionStart <= 0 && selectionEnd >= duration))
    Connections {
        target: Editor
        function onEdited(source, result, error) {
            if (source !== page.path) return;
            if (result === "") {
                page.editFailed = true;
                page.editMessage = error;
                return;
            }
            page.editing = false;
            page.editFailed = false;
            if (result === page.path) {
                page.editMessage = i18n("The recording was changed.");
                page.revision++;
                page.reload();
            } else {
                page.Window.window.openRecording(result);
            }
        }
        function onTranscribed(p, error) {
            if (p !== page.path) return;
            page.transcriptError = error;
            page.revision++;
        }
    }
    property string transcriptError: ""

    // ---- keys -------------------------------------------------------------------------
    focus: true
    Keys.onSpacePressed: togglePlay()
    Keys.onLeftPressed: jump(-10000)
    Keys.onRightPressed: jump(10000)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_F2) { askRename(); event.accepted = true; }
        else if (event.key === Qt.Key_Delete) { askDelete(); event.accepted = true; }
        else if (event.key === Qt.Key_M && !(event.modifiers & Qt.ControlModifier)) { addMarker(); event.accepted = true; }
    }
    function addMarker() { Library.addMarker(path, Math.round(player.position)); }

    // ---- title ------------------------------------------------------------------------
    PageTitle {
        objectName: "playerTitle"
        title: page.info.name || ""
        subtitle: page.info.name ? [Library.dateText(page.info.modified), page.info.format, Library.sizeText(page.info.size)].join("  ·  ") : ""
        QQC2.ToolButton {
            objectName: "renameButton"
            icon.name: "edit-rename"
            text: i18n("Rename")
            display: QQC2.AbstractButton.IconOnly
            QQC2.ToolTip.text: text + " (F2)"
            QQC2.ToolTip.visible: hovered
            onClicked: page.askRename()
        }
        QQC2.ToolButton {
            id: shareButton
            objectName: "shareButton"
            icon.name: "emblem-shared-symbolic"
            text: i18n("Share")
            display: QQC2.AbstractButton.IconOnly
            QQC2.ToolTip.text: text
            QQC2.ToolTip.visible: hovered
            onClicked: shareMenu.toggle(shareButton, 0, shareButton.height, page.shareEntries)
        }
        QQC2.ToolButton {
            objectName: "folderButton"
            icon.name: "folder-open"
            text: i18n("Show in folder")
            display: QQC2.AbstractButton.IconOnly
            QQC2.ToolTip.text: text
            QQC2.ToolTip.visible: hovered
            onClicked: Library.showInFolder(page.path)
        }
        QQC2.ToolButton {
            objectName: "deleteButton"
            icon.name: "edit-delete"
            text: i18n("Move to trash")
            display: QQC2.AbstractButton.IconOnly
            QQC2.ToolTip.text: text + " (Del)"
            QQC2.ToolTip.visible: hovered
            onClicked: page.askDelete()
        }
    }
    readonly property var shareEntries: [
        { id: "copy", text: i18n("Copy file"), icon: "edit-copy" },
        { id: "email", text: i18n("Send by e-mail…"), icon: "mail-send" },
        { id: "open", text: i18n("Open in another app"), icon: "document-open" }]
    Native.NativeMenu {
        id: shareMenu
        rightAligned: true
        onTriggered: key => {
            if (key === "copy") Library.copyFile(page.path);
            else if (key === "email") Library.email(page.path);
            else if (key === "open") Library.openWith(page.path);
        }
    }

    Notice {
        objectName: "editNotice"
        visible: page.editMessage !== ""
        type: page.editFailed ? "error" : "positive"
        text: page.editMessage
        actionText: i18n("Close")
        onAction: page.editMessage = ""
        Layout.fillWidth: true
    }
    Notice {
        visible: page.playError !== ""
        type: "error"
        title: i18n("This recording cannot be played")
        text: page.playError
        Layout.fillWidth: true
    }

    // ---- waveform and controls --------------------------------------------------------
    Card {
        objectName: "playerCard"
        Layout.fillWidth: true
        padding: Kirigami.Units.gridUnit * 1.2
        spacing: Kirigami.Units.largeSpacing

        Item {
            id: waveArea
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 7

            Waveform {
                id: wave
                objectName: "waveform"
                anchors.fill: parent
                peaks: page.peaks
                duration: page.duration
                position: player.position
                color: Style.alpha(Style.text, 0.32)
                playedColor: Style.accent
                markerColor: Style.neutral
                selectionColor: page.editMode === "cut" ? Style.alpha(Style.negative, 0.16) : Style.alpha(Style.text, 0.08)
                selectionRemoves: page.editMode === "cut"
                selectionStart: page.editing ? page.selectionStart : 0
                selectionEnd: page.editing ? page.selectionEnd : 0
                markers: page.markers
                barWidth: 3
            }
            // the waveform not known yet
            QQC2.BusyIndicator {
                anchors.centerIn: parent
                running: page.peaks.byteLength === 0 && Editor.canEdit && page.duration > 0
                visible: running
            }
            // a click seeks; while editing, a drag chooses the part
            MouseArea {
                id: waveMouse
                objectName: "waveMouse"
                anchors.fill: parent
                property real pressX: 0
                property bool dragged: false
                cursorShape: page.editing ? Qt.IBeamCursor : Qt.PointingHandCursor
                onPressed: mouse => { pressX = mouse.x; dragged = false; }
                onPositionChanged: mouse => {
                    if (!dragged && Math.abs(mouse.x - pressX) < 4) return;
                    dragged = true;
                    if (page.editing) {
                        const a = wave.timeAt(Math.min(pressX, mouse.x)), b = wave.timeAt(Math.max(pressX, mouse.x));
                        page.selectionStart = a;
                        page.selectionEnd = b;
                    } else {
                        page.seek(wave.timeAt(mouse.x));
                    }
                }
                onReleased: mouse => { if (!dragged) page.seek(wave.timeAt(mouse.x)); }
            }
            // the edges of the selection, to drag
            Repeater {
                model: page.editing ? ["start", "end"] : []
                Rectangle {
                    required property string modelData
                    objectName: "handle-" + modelData
                    readonly property real at: wave.xAt(modelData === "start" ? page.selectionStart : page.selectionEnd)
                    x: at - width / 2
                    y: -Kirigami.Units.smallSpacing
                    width: Kirigami.Units.smallSpacing * 2.5
                    height: parent.height + Kirigami.Units.smallSpacing * 2
                    radius: width / 2
                    color: page.editMode === "cut" ? Style.negative : Style.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Kirigami.Units.smallSpacing
                        cursorShape: Qt.SizeHorCursor
                        preventStealing: true
                        onPositionChanged: mouse => {
                            const x = mapToItem(waveArea, mouse.x, 0).x;
                            const t = wave.timeAt(x);
                            if (parent.modelData === "start") page.selectionStart = Math.min(t, page.selectionEnd - 100);
                            else page.selectionEnd = Math.max(t, page.selectionStart + 100);
                        }
                    }
                }
            }
        }

        QQC2.Slider {
            id: seekBar
            objectName: "seekBar"
            Layout.fillWidth: true
            from: 0
            to: Math.max(1, page.duration)
            value: player.position
            Accessible.name: i18n("Position")
            onMoved: page.seek(value)
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                objectName: "positionLabel"
                text: Library.durationText(player.position)
                font.features: { "tnum": 1 }
                color: Style.subText
            }
            Item { Layout.fillWidth: true }
            QQC2.Label {
                text: Library.durationText(page.duration)
                font.features: { "tnum": 1 }
                color: Style.subText
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            QQC2.ComboBox {
                id: speedBox
                objectName: "speedBox"
                Accessible.name: i18n("Speed")
                model: [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].map(v => ({ text: i18nc("playback speed", "%1×", v.toLocaleString(Qt.locale(), "f", v % 0.5 === 0 ? 1 : 2)), value: v }))
                textRole: "text"
                valueRole: "value"
                currentIndex: Math.max(0, [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].indexOf(Config.playbackRate))
                onActivated: Config.playbackRate = currentValue
                QQC2.ToolTip.text: i18n("Speed")
                QQC2.ToolTip.visible: hovered
                Layout.preferredWidth: Kirigami.Units.gridUnit * 5
            }
            Item { Layout.fillWidth: true }
            RoundButton {
                objectName: "backButton"
                iconName: "media-seek-backward"
                label: i18n("10 seconds back (Left)")
                onClicked: page.jump(-10000)
            }
            RoundButton {
                objectName: "playButton"
                diameter: Kirigami.Units.gridUnit * 3.2
                fill: Style.accent
                glyphColor: Style.accentText
                iconName: page.playing ? "media-playback-pause" : "media-playback-start"
                label: page.playing ? i18n("Pause (Space)") : i18n("Play (Space)")
                onClicked: page.togglePlay()
            }
            RoundButton {
                objectName: "forwardButton"
                iconName: "media-seek-forward"
                label: i18n("10 seconds ahead (Right)")
                onClicked: page.jump(10000)
            }
            Item { Layout.fillWidth: true }
            QQC2.ToolButton {
                objectName: "addMarkerButton"
                icon.name: "bookmark-new"
                text: i18n("Marker")
                QQC2.ToolTip.text: i18n("Add a marker here (M)")
                QQC2.ToolTip.visible: hovered
                onClicked: page.addMarker()
            }
            QQC2.ToolButton {
                objectName: "editButton"
                icon.name: "edit-cut"
                text: i18n("Edit")
                visible: Editor.canEdit
                checkable: true
                checked: page.editing
                enabled: !Editor.busy && page.duration > 0
                onClicked: page.editing ? page.editing = false : page.startEditing()
            }
        }
    }

    EditBar {
        objectName: "editBar"
        page: page
        visible: page.editing
        Layout.fillWidth: true
    }

    // ---- markers ----------------------------------------------------------------------
    SectionLabel {
        text: i18n("Markers")
        visible: page.markers.length > 0
    }
    Repeater {
        model: page.markers
        SettingCard {
            required property var modelData
            required property int index
            objectName: "marker-" + index
            iconName: "flag"
            title: i18n("Marker %1", index + 1)
            subtitle: Library.durationText(modelData)
            onClicked: { page.seek(modelData); page.play(); }
            Layout.fillWidth: true
            QQC2.ToolButton {
                icon.name: "edit-delete-remove"
                text: i18n("Remove marker")
                display: QQC2.AbstractButton.IconOnly
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                onClicked: Library.removeMarker(page.path, index)
            }
        }
    }

    // ---- transcript (whisper.cpp, offline) ---------------------------------------------
    SectionLabel {
        text: i18n("Transcript")
        visible: Editor.canTranscribe
    }
    Card {
        id: transcriptCard
        objectName: "transcriptCard"
        visible: Editor.canTranscribe
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        readonly property bool working: Editor.busy && Editor.task === "transcribe" && Editor.busyPath === page.path
        RowLayout {
            visible: (page.info.transcript || "") === ""
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label {
                text: transcriptCard.working ? i18n("Writing down what was said…")
                    : page.transcriptError !== "" ? page.transcriptError
                    : i18n("Writes down what was said, on this computer (%1). Nothing is sent anywhere.", Editor.model)
                textFormat: Text.PlainText
                color: page.transcriptError !== "" ? Style.negative : Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.BusyIndicator {
                running: transcriptCard.working
                visible: running
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            QQC2.Button {
                objectName: "transcribeButton"
                text: i18n("Transcribe")
                icon.name: "document-edit"
                enabled: !Editor.busy
                onClicked: { page.transcriptError = ""; Editor.transcribe(page.path); }
            }
        }
        QQC2.TextArea {
            objectName: "transcriptText"
            visible: (page.info.transcript || "") !== ""
            text: page.info.transcript || ""
            textFormat: TextEdit.PlainText
            readOnly: true
            wrapMode: Text.Wrap
            selectByMouse: true
            background: null
            padding: 0
            Layout.fillWidth: true
        }
        RowLayout {
            visible: (page.info.transcript || "") !== ""
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            QQC2.Button {
                text: i18n("Copy")
                icon.name: "edit-copy"
                onClicked: System.copyText(page.info.transcript)
            }
            QQC2.Button {
                objectName: "saveTranscriptButton"
                text: i18n("Save as text file")
                icon.name: "document-save"
                onClicked: {
                    const f = Library.saveTranscript(page.path);
                    page.editFailed = f === "";
                    page.editMessage = f !== "" ? i18n("Saved as %1.", f.substring(f.lastIndexOf("/") + 1)) : i18n("The text file could not be saved.");
                }
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    // ---- dialogs ----------------------------------------------------------------------
    function askRename() {
        renameDialog.error = "";
        nameField.text = page.info.name || "";
        renameDialog.open();
        nameField.selectAll();
        nameField.forceActiveFocus();
    }
    function askDelete() { deleteDialog.open(); }
    readonly property alias renameDialog: renameDialog
    readonly property alias nameField: nameField
    readonly property alias deleteDialog: deleteDialog
    readonly property alias overwriteDialog: overwriteDialog

    FormDialog {
        id: renameDialog
        objectName: "renameDialog"
        property string error: ""
        title: i18n("Rename recording")
        acceptText: i18n("Rename")
        acceptIcon: "edit-rename"
        acceptEnabled: nameField.text.trim() !== ""
        QQC2.TextField {
            id: nameField
            objectName: "nameField"
            Layout.fillWidth: true
            onAccepted: if (renameDialog.acceptEnabled) renameDialog.accept()
        }
        QQC2.Label {
            visible: renameDialog.error !== ""
            text: renameDialog.error
            textFormat: Text.PlainText
            color: Style.negative
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        onAccepted: {
            const err = Library.rename(page.path, nameField.text);
            if (err !== "") {
                error = err;
                Qt.callLater(open);
            }
        }
    }
    ConfirmDialog {
        id: deleteDialog
        objectName: "deleteDialog"
        title: i18n("Move “%1” to the trash?", page.info.name || "")
        text: i18n("You can get it back from the trash.")
        acceptText: i18n("Move to trash")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: {
            player.stop();
            player.source = "";
            Library.trash(page.path);
        }
    }
    ConfirmDialog {
        id: overwriteDialog
        objectName: "overwriteDialog"
        title: i18n("Change the recording itself?")
        text: page.editMode === "cut" ? i18n("The selected part is removed from “%1”. This cannot be undone.", page.info.name || "")
                                      : i18n("Everything outside the selection is removed from “%1”. This cannot be undone.", page.info.name || "")
        acceptText: i18n("Overwrite")
        acceptIcon: "document-save"
        destructive: true
        onAccepted: page.applyEdit(true)
    }
    Connections {
        target: Library
        function onFailed(p, error) {
            if (p !== page.path) return;
            page.editFailed = true;
            page.editMessage = error;
        }
    }
}
