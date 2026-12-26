/*
    Home: open files or folders, go on with the queue, and a row each of
    albums and videos from the library.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui

ScrollPage {
    id: page

    required property Player player
    signal openFiles()
    signal openFolder()
    signal showPage(string name)
    signal itemMenu(Item item, real x, real y, var items, int index)

    // as many tiles as fit in one row
    readonly property int albumColumns: Math.max(1, Math.floor((columnWidth + Kirigami.Units.largeSpacing) / (Kirigami.Units.gridUnit * 9)))
    readonly property int videoColumns: Math.max(1, Math.floor((columnWidth + Kirigami.Units.largeSpacing) / (Kirigami.Units.gridUnit * 12)))

    PageTitle {
        objectName: "homeTitle"
        title: i18n("Home")
        AccentButton {
            objectName: "openFiles"
            text: i18n("Open files")
            icon.name: "document-open"
            onClicked: page.openFiles()
        }
        QQC2.Button {
            text: i18n("Open folder")
            icon.name: "folder-open"
            onClicked: page.openFolder()
        }
    }

    // ---- go on ----------------------------------------------------------------
    SettingCard {
        objectName: "continueCard"
        visible: page.player.current !== null
        iconName: page.player.playing ? "media-playback-pause" : "media-playback-start"
        title: page.player.current ? page.player.current.title : ""
        subtitle: page.player.playing ? i18n("Playing – open the playing view") : i18n("Paused – continue where you left off")
        onClicked: page.showPage("nowplaying")
    }

    SectionLabel {
        text: i18n("Albums")
        visible: Library.albums.length > 0
        first: page.player.current === null
    }
    RowLayout {
        visible: Library.albums.length > 0
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: Library.albums.slice(0, page.albumColumns)
            delegate: MediaTile {
                required property var modelData
                Layout.preferredWidth: (page.columnWidth - (page.albumColumns - 1) * Kirigami.Units.largeSpacing) / page.albumColumns
                Layout.preferredHeight: Layout.preferredWidth + Kirigami.Units.gridUnit * 3
                Layout.alignment: Qt.AlignTop
                cover: modelData.cover || ""
                name: modelData.title
                detail: modelData.artist
                onClicked: page.player.playItems(Library.albumSongs(modelData.key), 0)
                onPlay: page.player.playItems(Library.albumSongs(modelData.key), 0)
                onMenu: (x, y) => page.itemMenu(this, x, y, Library.albumSongs(modelData.key), -1)
            }
        }
        Item { Layout.fillWidth: true }
    }
    QQC2.Button {
        visible: Library.albums.length > page.albumColumns
        text: i18n("All music")
        flat: true
        onClicked: page.showPage("music")
    }

    SectionLabel {
        text: i18n("Videos")
        visible: Library.videos.length > 0
    }
    RowLayout {
        visible: Library.videos.length > 0
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: Library.videos.slice(0, page.videoColumns)
            delegate: MediaTile {
                required property var modelData
                Layout.preferredWidth: (page.columnWidth - (page.videoColumns - 1) * Kirigami.Units.largeSpacing) / page.videoColumns
                Layout.preferredHeight: (Layout.preferredWidth - Kirigami.Units.smallSpacing * 4) * 9 / 16 + Kirigami.Units.gridUnit * 3.4
                Layout.alignment: Qt.AlignTop
                video: true
                cover: modelData.cover
                name: modelData.title
                detail: modelData.duration > 0 ? Library.formatTime(modelData.duration) : ""
                onClicked: page.player.playItems([modelData], 0)
                onPlay: page.player.playItems([modelData], 0)
                onMenu: (x, y) => page.itemMenu(this, x, y, [modelData], -1)
            }
        }
        Item { Layout.fillWidth: true }
    }
    QQC2.Button {
        visible: Library.videos.length > page.videoColumns
        text: i18n("All videos")
        flat: true
        onClicked: page.showPage("videos")
    }

    Kirigami.PlaceholderMessage {
        visible: Library.ready && Library.albums.length === 0 && Library.videos.length === 0
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.gridUnit * 3
        icon.name: "multimedia-player"
        text: i18n("Your library is empty")
        explanation: i18n("Put music and videos into your Music and Videos folders, or drop files here to play them.")
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
