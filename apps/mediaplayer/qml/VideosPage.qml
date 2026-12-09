/*
    The video library: the videos of the video folders as tiles with a
    frame of each video.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui

Item {
    id: page

    required property Player player
    property string filter: ""
    signal itemMenu(Item item, real x, real y, var items, int index)

    readonly property var videos: Library.videos.filter(v => filter === "" || v.title.toLowerCase().indexOf(filter.toLowerCase()) >= 0)
    readonly property string playingUrl: player.current ? player.current.url : ""

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.largeSpacing

        PageTitle {
            objectName: "videosTitle"
            pinned: false
            title: i18n("Video library")
            subtitle: Library.scanning && !Library.ready ? i18n("Looking for videos…") : i18np("%1 video", "%1 videos", Library.videos.length)
            AccentButton {
                text: i18n("Play all")
                icon.name: "media-playback-start"
                enabled: page.videos.length > 0
                onClicked: page.player.playItems(page.videos, 0)
            }
        }

        Kirigami.PlaceholderMessage {
            visible: Library.ready && Library.videos.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon.name: "folder-videos"
            text: i18n("No videos yet")
            explanation: i18n("Videos in %1 show here. Add more folders in the settings.", Config.videoFolders.join(", "))
        }

        GridView {
            id: grid
            objectName: "videoGrid"
            visible: Library.videos.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            readonly property int columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 12)))
            cellWidth: Math.floor(width / columns)
            cellHeight: Math.round((cellWidth - Kirigami.Units.smallSpacing * 6) * 9 / 16) + Kirigami.Units.gridUnit * 3.6
            model: page.videos
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            delegate: Item {
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight
                MediaTile {
                    objectName: "video-" + modelData.title
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    video: true
                    cover: modelData.cover
                    name: modelData.title
                    current: modelData.url === page.playingUrl
                    detail: [modelData.duration > 0 ? Library.formatTime(modelData.duration) : "",
                             modelData.height > 0 ? i18nc("video height", "%1p", modelData.height) : ""].filter(x => x !== "").join(" · ")
                    onClicked: page.player.playItems(page.videos, index)
                    onPlay: page.player.playItems(page.videos, index)
                    onMenu: (x, y) => page.itemMenu(this, x, y, [modelData], index)
                }
            }
        }
    }
}
