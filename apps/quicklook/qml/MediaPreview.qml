/*
    A video or a piece of music, playing at once, with simple controls:
    play and pause, where it is (drag to jump), the time, sound on or
    off. Music shows its cover (a KIO thumbnail) or its icon, with title
    and artist.

    QtMultimedia is only needed when this is shown; without it the window
    shows the facts of the file instead.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtMultimedia
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property bool video: info.kind === "video"
    readonly property alias player: player
    readonly property bool failed: player.error !== MediaPlayer.NoError
    readonly property bool loaded: player.duration > 0
    readonly property size frame: video && vo.sourceRect.width > 0 ? Qt.size(vo.sourceRect.width, vo.sourceRect.height) : Qt.size(0, 0)
    readonly property size preferred: video ? (frame.width > 0 ? Qt.size(frame.width, frame.height + controls.height)
                                                                : Qt.size(Kirigami.Units.gridUnit * 36, Kirigami.Units.gridUnit * 22))
                                            : Qt.size(Kirigami.Units.gridUnit * 30, Kirigami.Units.gridUnit * 17)
    readonly property string detail: {
        const parts = [];
        if (loaded) parts.push(time(player.duration));
        if (frame.width > 0) parts.push(i18nc("video size", "%1 × %2", String(frame.width), String(frame.height)));
        return parts.join(" · ");
    }
    readonly property string title: meta(MediaMetaData.Title)
    readonly property string artist: meta(MediaMetaData.ContributingArtist) || meta(MediaMetaData.AlbumArtist) || meta(MediaMetaData.Author)

    function meta(key) {
        const v = player.metaData.value(key);
        return v === undefined || v === null ? "" : String(v);
    }
    function time(ms) {
        const s = Math.floor(ms / 1000), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = s % 60;
        const two = n => (n < 10 ? "0" : "") + n;
        return h > 0 ? h + ":" + two(m) + ":" + two(sec) : m + ":" + two(sec);
    }
    function togglePlay() {
        if (player.playbackState === MediaPlayer.PlayingState) player.pause();
        else player.play();
    }

    MediaPlayer {
        id: player
        source: root.info.url
        audioOutput: AudioOutput { id: sound; muted: testMode }
        videoOutput: vo
        Component.onCompleted: play()
    }

    VideoOutput {
        id: vo
        visible: root.video
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: controls.top
        fillMode: VideoOutput.PreserveAspectFit
        TapHandler {
            onTapped: root.togglePlay()
        }
    }

    // music: the cover and what it is
    ColumnLayout {
        visible: !root.video
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: controls.top
        anchors.margins: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.largeSpacing
        Item { Layout.fillHeight: true }
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.gridUnit * 7
            Layout.preferredHeight: Kirigami.Units.gridUnit * 7
            Image {
                id: cover
                anchors.fill: parent
                source: root.video ? "" : "image://thumb/" + encodeURIComponent(root.info.url)
                sourceSize: Qt.size(256, 256)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                // KIO gives one empty pixel when it has no cover
                readonly property bool real: status === Image.Ready && implicitWidth > 1
                visible: real
            }
            Kirigami.Icon {
                anchors.fill: parent
                visible: !cover.real
                source: root.info.icon || "audio-x-generic"
            }
        }
        QQC2.Label {
            objectName: "mediaTitle"
            text: root.title || root.info.name
            textFormat: Text.PlainText
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
            font.weight: Font.DemiBold
            elide: Text.ElideMiddle
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: root.artist
            textFormat: Text.PlainText
            visible: text !== ""
            color: Style.subText
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        Item { Layout.fillHeight: true }
    }

    // the controls
    Rectangle {
        id: controls
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: controlRow.implicitHeight + Kirigami.Units.smallSpacing * 2
        color: Style.raised
        RowLayout {
            id: controlRow
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.smallSpacing
            anchors.rightMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            HeaderButton {
                objectName: "playButton"
                icon.name: player.playbackState === MediaPlayer.PlayingState ? "media-playback-pause" : "media-playback-start"
                text: player.playbackState === MediaPlayer.PlayingState ? i18n("Pause") : i18n("Play")
                onClicked: root.togglePlay()
            }
            QQC2.Label {
                text: root.time(player.position)
                font.features: { "tnum": 1 }
                color: Style.subText
            }
            QQC2.Slider {
                id: seek
                objectName: "seekSlider"
                focusPolicy: Qt.NoFocus
                Layout.fillWidth: true
                from: 0
                to: Math.max(1, player.duration)
                enabled: player.seekable
                onMoved: player.position = value
                Binding on value {
                    value: player.position
                    when: !seek.pressed
                }
            }
            QQC2.Label {
                text: root.loaded ? root.time(player.duration) : "–:––"
                font.features: { "tnum": 1 }
                color: Style.subText
            }
            HeaderButton {
                icon.name: sound.muted ? "audio-volume-muted" : "audio-volume-high"
                text: sound.muted ? i18n("Sound on") : i18n("Sound off")
                onClicked: sound.muted = !sound.muted
            }
        }
    }
}
