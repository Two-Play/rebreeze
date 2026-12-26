/*
    The music library: songs, albums and artists of the music folders, as
    tabs. A click on an album or artist shows its songs.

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
    property string tab: "songs"
    // an album or artist opened from its tile (or null)
    property var openAlbum: null
    property var openArtist: null
    // the menu of items (Main)
    signal itemMenu(Item item, real x, real y, var items, int index)

    function matches(s, f) {
        if (f === "") return true;
        f = f.toLowerCase();
        return [s.title, s.artist, s.album, s.name].some(t => t && t.toLowerCase().indexOf(f) >= 0);
    }
    readonly property var songs: Library.songs.filter(s => matches(s, filter))
    readonly property var albums: Library.albums.filter(a => matches(a, filter))
    readonly property var artists: Library.artists.filter(a => matches(a, filter))
    // the songs shown in the list
    readonly property var listSongs: openAlbum ? Library.albumSongs(openAlbum.key)
                                   : openArtist ? Library.artistSongs(openArtist.name) : songs
    readonly property bool detail: openAlbum !== null || openArtist !== null
    readonly property string playingUrl: player.current ? player.current.url : ""

    onFilterChanged: if (filter !== "") { openAlbum = null; openArtist = null; }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.largeSpacing

        // ---- title (or the album / artist that is open) -------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 1.2
            spacing: Kirigami.Units.gridUnit
            QQC2.ToolButton {
                objectName: "detailBack"
                visible: page.detail
                icon.name: "go-previous"
                onClicked: { page.openAlbum = null; page.openArtist = null; }
                Accessible.name: i18n("Back")
                QQC2.ToolTip.text: i18n("Back")
                QQC2.ToolTip.visible: hovered
                Layout.alignment: Qt.AlignTop
            }
            CoverArt {
                visible: page.detail
                source: page.openAlbum ? page.openAlbum.cover : page.openArtist ? page.openArtist.cover : ""
                round: page.openArtist !== null
                fallbackIcon: page.openArtist ? "view-media-artist" : "media-album-cover"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                Layout.preferredHeight: Kirigami.Units.gridUnit * 6
                radius: Style.radiusLarge
            }
            PageTitle {
                objectName: "musicTitle"
                Layout.topMargin: 0
                pinned: false
                title: page.openAlbum ? page.openAlbum.title : page.openArtist ? page.openArtist.name : i18n("Music library")
                subtitle: page.openAlbum ? [page.openAlbum.artist, page.openAlbum.year > 0 ? String(page.openAlbum.year) : "",
                                            i18np("%1 song", "%1 songs", page.listSongs.length)].filter(x => x !== "").join(" · ")
                        : page.openArtist ? i18np("%1 song", "%1 songs", page.listSongs.length)
                        : Library.scanning && !Library.ready ? i18n("Looking for music…")
                        : i18np("%1 song", "%1 songs", Library.songs.length) + " · " + i18np("%1 album", "%1 albums", Library.albums.length)
                AccentButton {
                    objectName: "shuffleAll"
                    text: page.detail ? i18n("Play all") : i18n("Shuffle and play")
                    icon.name: page.detail ? "media-playback-start" : "media-playlist-shuffle"
                    enabled: page.listSongs.length > 0
                    onClicked: page.detail ? page.player.playItems(page.listSongs, 0) : page.player.shuffleItems(page.listSongs)
                }
                QQC2.Button {
                    visible: page.detail
                    text: i18n("Add to queue")
                    icon.name: "list-add"
                    onClicked: page.player.enqueue(page.listSongs)
                }
            }
        }

        PillTabs {
            objectName: "musicTabs"
            visible: !page.detail
            model: [
                { value: "songs", text: i18n("Songs") },
                { value: "albums", text: i18n("Albums") },
                { value: "artists", text: i18n("Artists") }
            ]
            value: page.tab
            onPicked: v => page.tab = v
        }

        // ---- nothing there -------------------------------------------------
        Kirigami.PlaceholderMessage {
            visible: Library.ready && Library.songs.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon.name: "folder-music"
            text: i18n("No music yet")
            explanation: i18n("Music in %1 shows here. Add more folders in the settings.", Config.musicFolders.join(", "))
        }

        // ---- songs -----------------------------------------------------------
        ListView {
            id: songList
            objectName: "songList"
            visible: (page.tab === "songs" || page.detail) && Library.songs.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.listSongs
            spacing: 2
            reuseItems: true
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            currentIndex: -1
            delegate: SongRow {
                required property var modelData
                required property int index
                width: ListView.view.width - Kirigami.Units.largeSpacing
                song: modelData
                number: page.openAlbum && modelData.track > 0 ? modelData.track : -1
                showAlbum: page.openAlbum === null
                playing: modelData.url === page.playingUrl
                selected: songList.currentIndex === index
                onClicked: { songList.currentIndex = index; forceActiveFocus(); }
                onPlay: page.player.playItems(page.listSongs, index)
                onMenu: (x, y) => { songList.currentIndex = index; page.itemMenu(this, x, y, [modelData], index); }
            }
            footer: Item { height: Kirigami.Units.gridUnit }
        }

        // ---- albums and artists ----------------------------------------------
        GridView {
            id: grid
            objectName: page.tab === "albums" ? "albumGrid" : "artistGrid"
            visible: (page.tab === "albums" || page.tab === "artists") && !page.detail && Library.songs.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            readonly property int columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 9)))
            cellWidth: Math.floor(width / columns)
            cellHeight: cellWidth + Kirigami.Units.gridUnit * 3
            model: page.tab === "albums" ? page.albums : page.tab === "artists" ? page.artists : []
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            delegate: Item {
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight
                MediaTile {
                    objectName: "tile-" + (page.tab === "albums" ? modelData.title : modelData.name)
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    cover: modelData.cover || ""
                    round: page.tab === "artists"
                    name: page.tab === "albums" ? modelData.title : modelData.name
                    detail: page.tab === "albums" ? modelData.artist : i18np("%1 song", "%1 songs", modelData.count)
                    onClicked: page.tab === "albums" ? page.openAlbum = modelData : page.openArtist = modelData
                    onPlay: page.player.playItems(page.tab === "albums" ? Library.albumSongs(modelData.key) : Library.artistSongs(modelData.name), 0)
                    onMenu: (x, y) => page.itemMenu(this, x, y,
                        page.tab === "albums" ? Library.albumSongs(modelData.key) : Library.artistSongs(modelData.name), -1)
                }
            }
        }
    }
}
