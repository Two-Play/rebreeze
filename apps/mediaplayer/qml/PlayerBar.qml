/*
    The control bar at the bottom: what
    plays on the left (a click opens the playing view), the time line and
    the buttons in the middle, volume, full screen and more on the right.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui
import ReBreeze.Ui.Native

Rectangle {
    id: bar

    required property Player player
    property bool fullScreen: false
    // over a video (immersive view): a dark see-through band
    property bool overVideo: false
    signal openNowPlaying()
    signal toggleFullScreen()
    signal menuRequested(string id)

    implicitHeight: column.implicitHeight + Kirigami.Units.largeSpacing * 2
    color: overVideo ? Qt.rgba(0, 0, 0, 0.6) : Style.raised
    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: Style.separator
        visible: !bar.overVideo
    }

    // over a video the bar is light on dark, whatever the colour scheme
    Kirigami.Theme.inherit: !overVideo
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    readonly property var item: player.current
    readonly property color textColor: overVideo ? "white" : Style.text
    readonly property color subColor: overVideo ? Qt.rgba(1, 1, 1, 0.7) : Style.subText

    component BarButton: QQC2.ToolButton {
        id: btn
        property string tip
        display: QQC2.AbstractButton.IconOnly
        icon.width: Kirigami.Units.iconSizes.small
        icon.height: Kirigami.Units.iconSizes.small
        icon.color: checked ? Style.accent : bar.textColor
        QQC2.ToolTip.text: tip
        QQC2.ToolTip.visible: hovered && tip !== ""
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        Accessible.name: tip
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing * 2
        anchors.rightMargin: Kirigami.Units.largeSpacing * 2
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.bottomMargin: Kirigami.Units.largeSpacing
        spacing: 0

        // ---- time line ------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label {
                objectName: "positionText"
                text: Library.formatTime(seek.pressed ? seek.value : bar.player.position)
                color: bar.subColor
                font.features: { "tnum": 1 }
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.minimumWidth: durationText.implicitWidth
                horizontalAlignment: Text.AlignRight
            }
            QQC2.Slider {
                id: seek
                objectName: "seekSlider"
                Layout.fillWidth: true
                from: 0
                to: Math.max(1, bar.player.duration)
                enabled: bar.player.current !== null && bar.player.seekable
                // follows the playback unless dragged
                Binding on value {
                    when: !seek.pressed
                    value: bar.player.position
                    restoreMode: Binding.RestoreNone
                }
                onMoved: if (!pressed) bar.player.seek(value)
                onPressedChanged: if (!pressed) bar.player.seek(value)
                Accessible.name: i18n("Position")
                WheelGuard {}
            }
            QQC2.Label {
                id: durationText
                objectName: "durationText"
                text: Library.formatTime(bar.player.duration)
                color: bar.subColor
                font.features: { "tnum": 1 }
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }

        // ---- what plays, buttons, volume -----------------------------------
        Item {
            Layout.fillWidth: true
            implicitHeight: Math.max(buttons.implicitHeight, Kirigami.Units.gridUnit * 3)

            // what plays: cover, title and artist; opens the playing view
            QQC2.AbstractButton {
                id: nowPlaying
                objectName: "nowPlayingButton"
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, buttons.x - Kirigami.Units.largeSpacing)
                hoverEnabled: true
                enabled: bar.item !== null
                onClicked: bar.openNowPlaying()
                Accessible.name: i18n("Open the playing view")
                padding: Kirigami.Units.smallSpacing
                background: Rectangle {
                    radius: Style.radius
                    color: nowPlaying.down ? Style.cardPressed : nowPlaying.hovered ? Style.navHover : "transparent"
                }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    CoverArt {
                        source: bar.item ? bar.item.cover : ""
                        video: bar.item ? bar.item.video : false
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 2.6
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.6
                        fallbackIcon: bar.item ? (bar.item.video ? "video-x-generic-symbolic" : "media-album-cover") : "media-album-cover"
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 14
                        QQC2.Label {
                            objectName: "barTitle"
                            textFormat: Text.PlainText
                            text: bar.item ? bar.item.title : i18n("Nothing is playing")
                            color: bar.textColor
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            objectName: "barSubtitle"
                            textFormat: Text.PlainText
                            text: bar.player.errorString !== "" ? i18n("Cannot play this file: %1", bar.player.errorString)
                                : bar.item ? (bar.item.artist || (bar.item.video ? i18n("Video") : i18n("Unknown artist")))
                                           : i18n("Choose something in the library")
                            color: bar.player.errorString !== "" ? Style.negative : bar.subColor
                            elide: Text.ElideRight
                            font: Kirigami.Theme.smallFont
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            // transport in the middle
            RowLayout {
                id: buttons
                anchors.centerIn: parent
                spacing: Kirigami.Units.smallSpacing
                BarButton {
                    objectName: "shuffleButton"
                    icon.name: "media-playlist-shuffle"
                    checkable: true
                    checked: Config.shuffle
                    onToggled: Config.shuffle = checked
                    tip: Config.shuffle ? i18n("Shuffle: on") : i18n("Shuffle: off")
                }
                BarButton {
                    objectName: "previousButton"
                    icon.name: "media-skip-backward"
                    enabled: bar.player.canPrevious
                    onClicked: bar.player.previous()
                    tip: i18n("Previous (Ctrl+Left)")
                }
                BarButton {
                    icon.name: "media-seek-backward"
                    enabled: bar.player.current !== null && bar.player.seekable
                    onClicked: bar.player.seekBy(-Config.seekStep * 1000)
                    tip: i18n("Back %1 seconds (Left)", Config.seekStep)
                }
                AccentButton {
                    id: playButton
                    objectName: "playButton"
                    icon.name: bar.player.playing ? "media-playback-pause" : "media-playback-start"
                    icon.width: Kirigami.Units.iconSizes.smallMedium
                    icon.height: Kirigami.Units.iconSizes.smallMedium
                    implicitWidth: Kirigami.Units.gridUnit * 2.4
                    implicitHeight: Kirigami.Units.gridUnit * 2.4
                    leftPadding: 0
                    rightPadding: 0
                    enabled: bar.player.queue.length > 0
                    onClicked: bar.player.toggle()
                    Accessible.name: bar.player.playing ? i18n("Pause") : i18n("Play")
                    // round, the symbol alone in the middle
                    background: Rectangle {
                        radius: width / 2
                        color: !playButton.enabled ? Style.alpha(Style.accent, 0.35)
                             : playButton.down ? Qt.darker(Style.accent, 1.15)
                             : playButton.hovered ? Qt.lighter(Style.accent, 1.08) : Style.accent
                        border.width: playButton.visualFocus ? 2 : 0
                        border.color: Style.text
                        Behavior on color { ColorAnimation { duration: Style.fast } }
                    }
                    contentItem: Item {
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: playButton.icon.width
                            height: playButton.icon.height
                            source: playButton.icon.name
                            isMask: true
                            color: Style.accentText
                        }
                    }
                    QQC2.ToolTip.text: (bar.player.playing ? i18n("Pause") : i18n("Play")) + " " + i18nc("key", "(Space)")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
                BarButton {
                    icon.name: "media-seek-forward"
                    enabled: bar.player.current !== null && bar.player.seekable
                    onClicked: bar.player.seekBy(Config.seekStep * 1000)
                    tip: i18n("Forward %1 seconds (Right)", Config.seekStep)
                }
                BarButton {
                    objectName: "nextButton"
                    icon.name: "media-skip-forward"
                    enabled: bar.player.canNext
                    onClicked: bar.player.next()
                    tip: i18n("Next (Ctrl+Right)")
                }
                BarButton {
                    objectName: "repeatButton"
                    icon.name: Config.repeat === "one" ? "media-repeat-single" : "media-repeat-all"
                    checkable: true
                    checked: Config.repeat !== "off"
                    onClicked: bar.player.cycleRepeat()
                    tip: Config.repeat === "one" ? i18n("Repeat: this one") : Config.repeat === "all" ? i18n("Repeat: all") : i18n("Repeat: off")
                }
            }

            // volume, full screen, more
            RowLayout {
                id: right
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Kirigami.Units.smallSpacing
                // room for the volume slider only on wide windows
                readonly property bool roomy: bar.width > Kirigami.Units.gridUnit * 52
                BarButton {
                    objectName: "muteButton"
                    icon.name: Config.muted || Config.volume === 0 ? "audio-volume-muted"
                             : Config.volume < 0.34 ? "audio-volume-low"
                             : Config.volume < 0.67 ? "audio-volume-medium" : "audio-volume-high"
                    onClicked: Config.muted = !Config.muted
                    tip: Config.muted ? i18n("Sound on (M)") : i18n("Mute (M)")
                }
                QQC2.Slider {
                    objectName: "volumeSlider"
                    visible: right.roomy
                    from: 0
                    to: 1
                    value: Config.muted ? 0 : Config.volume
                    onMoved: bar.player.setVolume(value)
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                    Accessible.name: i18n("Volume")
                    QQC2.ToolTip.text: i18nc("percent", "%1 %", Math.round(value * 100))
                    QQC2.ToolTip.visible: hovered || pressed
                    WheelGuard {}
                }
                BarButton {
                    objectName: "fullScreenButton"
                    icon.name: bar.fullScreen ? "view-restore" : "view-fullscreen"
                    onClicked: bar.toggleFullScreen()
                    tip: bar.fullScreen ? i18n("Leave full screen (Esc)") : i18n("Full screen (F11)")
                }
                BarButton {
                    id: more
                    objectName: "moreButton"
                    icon.name: "overflow-menu"
                    tip: i18n("More options")
                    onClicked: moreMenu.toggle(more, more.width, 0, [
                        { id: "openFiles", text: i18n("Open files…"), icon: "document-open", shortcut: "Ctrl+O" },
                        { id: "openFolder", text: i18n("Open folder…"), icon: "folder-open" },
                        { separator: true },
                        { id: "nowPlaying", text: i18n("Playing view"), icon: "view-media-visualization", enabled: bar.item !== null },
                        { id: "queue", text: i18n("Play queue"), icon: "view-media-playlist" },
                        { id: "clearQueue", text: i18n("Clear the queue"), icon: "edit-clear-all", enabled: bar.player.queue.length > 0 },
                        { separator: true },
                        { id: "settings", text: i18n("Settings"), icon: "configure" }
                    ])
                }
            }
        }
    }

    NativeMenu {
        id: moreMenu
        objectName: "moreMenu"
        rightAligned: true
        onTriggered: id => bar.menuRequested(id)
    }
}
