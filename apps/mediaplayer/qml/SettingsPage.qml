/*
    Settings: the folders of the library, playback (skip step, the queue
    between starts, videos in the playing view) and about.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui

ScrollPage {
    id: page

    PageTitle { title: i18n("Settings") }

    // a library folder: path and a button to take it away
    component FolderCard: SettingCard {
        id: card
        property string path
        property bool removable: true
        signal remove()
        iconName: "folder"
        title: path.substring(path.lastIndexOf("/") + 1) || path
        subtitle: path
        chevron: false
        nested: true
        QQC2.ToolButton {
            visible: card.removable
            icon.name: "edit-delete-remove"
            onClicked: card.remove()
            Accessible.name: i18n("Remove “%1” from the library", card.path)
            QQC2.ToolTip.text: i18n("Remove from the library")
            QQC2.ToolTip.visible: hovered
        }
    }

    SectionLabel { text: i18n("Library"); first: true }
    ExpanderCard {
        objectName: "musicFolders"
        iconName: "folder-music"
        title: i18n("Music folders")
        subtitle: i18np("%1 folder", "%1 folders", Config.musicFolders.length)
        expanded: true
        Repeater {
            model: Config.musicFolders
            delegate: FolderCard {
                required property string modelData
                path: modelData
                removable: Config.musicFolders.length > 1 || modelData !== Config.defaultMusicFolders[0]
                onRemove: Config.musicFolders = Config.musicFolders.filter(f => f !== modelData)
            }
        }
        SettingCard {
            nested: true
            iconName: "list-add"
            title: i18n("Add a folder")
            chevron: false
            onClicked: { folderDialog.forMusic = true; folderDialog.open(); }
        }
    }
    ExpanderCard {
        objectName: "videoFolders"
        iconName: "folder-videos"
        title: i18n("Video folders")
        subtitle: i18np("%1 folder", "%1 folders", Config.videoFolders.length)
        Repeater {
            model: Config.videoFolders
            delegate: FolderCard {
                required property string modelData
                path: modelData
                removable: Config.videoFolders.length > 1 || modelData !== Config.defaultVideoFolders[0]
                onRemove: Config.videoFolders = Config.videoFolders.filter(f => f !== modelData)
            }
        }
        SettingCard {
            nested: true
            iconName: "list-add"
            title: i18n("Add a folder")
            chevron: false
            onClicked: { folderDialog.forMusic = false; folderDialog.open(); }
        }
    }
    SettingCard {
        objectName: "rescan"
        iconName: "view-refresh"
        title: i18n("Look for new files")
        subtitle: Library.scanning ? i18n("Looking…")
                : i18n("%1 and %2 in the library", i18np("%1 song", "%1 songs", Library.songs.length), i18np("%1 video", "%1 videos", Library.videos.length))
        chevron: false
        QQC2.Button {
            text: i18n("Refresh")
            enabled: !Library.scanning
            onClicked: Library.rescan()
        }
    }

    SectionLabel { text: i18n("Playback") }
    ComboCard {
        objectName: "seekStep"
        iconName: "media-seek-forward"
        title: i18n("Skip back and forward")
        subtitle: i18n("The arrow keys and the skip buttons")
        model: [5, 10, 15, 30].map(s => ({ text: i18np("%1 second", "%1 seconds", s), value: s }))
        value: Config.seekStep
        onActivated: v => Config.seekStep = v
    }
    SwitchCard {
        objectName: "videoFullView"
        iconName: "video-display"
        title: i18n("Show videos in the playing view")
        subtitle: i18n("A video that starts opens the big view")
        isOn: Config.videoFullView
        onSwitched: on => Config.videoFullView = on
    }
    SwitchCard {
        objectName: "rememberQueue"
        iconName: "view-media-playlist"
        title: i18n("Keep the play queue")
        subtitle: i18n("The next start continues with the same queue")
        isOn: Config.rememberQueue
        onSwitched: on => Config.rememberQueue = on
    }

    SectionLabel { text: i18n("Media controls") }
    SettingCard {
        objectName: "mprisCard"
        iconName: "media-playback-start"
        title: i18n("Plasma media controls")
        subtitle: Mpris.registered ? i18n("The tray, the lock screen and the media keys control the player")
                                   : i18n("Not connected to the session")
        chevron: false
    }

    SectionLabel { text: i18n("About") }
    SettingCard {
        iconName: "help-about"
        title: i18n("Media Player")
        subtitle: i18n("Version %1 · plays with QtMultimedia", Qt.application.version)
        chevron: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    FolderDialog {
        id: folderDialog
        property bool forMusic: true
        title: forMusic ? i18n("Add a music folder") : i18n("Add a video folder")
        onAccepted: {
            const path = Config.pathOf(selectedFolder);
            if (forMusic) { if (Config.musicFolders.indexOf(path) < 0) Config.musicFolders = Config.musicFolders.concat([path]); }
            else if (Config.videoFolders.indexOf(path) < 0) Config.videoFolders = Config.videoFolders.concat([path]);
        }
    }
}
