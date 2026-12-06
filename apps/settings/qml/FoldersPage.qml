/*
    Own page "Folders": where the desktop, downloads, documents, music,
    pictures and videos are kept. Changed with xdg-user-dirs-update like
    the KDE module; files stay where they are.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "system"
    title: i18n("Folders")

    property int tick: 0
    readonly property var folders: [
        ["DESKTOP", i18n("Desktop"), "user-desktop"],
        ["DOWNLOAD", i18n("Downloads"), "folder-download"],
        ["DOCUMENTS", i18n("Documents"), "folder-documents"],
        ["MUSIC", i18n("Music"), "folder-music"],
        ["PICTURES", i18n("Pictures"), "folder-pictures"],
        ["VIDEOS", i18n("Videos"), "folder-videos"],
        ["TEMPLATES", i18n("Templates"), "folder-templates"],
        ["PUBLICSHARE", i18n("Public"), "folder-public"]
    ]
    function path(name) {
        page.tick;
        return Sys.run("xdg-user-dir", [name]).trim().replace(/(.)\/$/, "$1");
    }
    function setPath(name, dir) {
        Sys.run("xdg-user-dirs-update", ["--set", name, dir]);
        page.tick++;
    }
    function shown(p) {
        const home = Sys.homePath();
        return p === home ? "~" : p.indexOf(home + "/") === 0 ? "~" + p.slice(home.length) : p;
    }

    QQC2.Label {
        text: i18n("The folders apps use for saving and opening files. Files already in a folder are not moved.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: page.folders
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property string current: page.path(modelData[0])
            iconName: modelData[2]
            maskIcon: false
            title: modelData[1]
            subtitle: page.shown(current)
            chevron: false
            QQC2.Button {
                text: i18n("Change…")
                onClicked: { picker.folderName = row.modelData[0]; picker.currentFolder = "file://" + row.current; picker.open(); }
                Accessible.name: i18n("Change %1", row.title)
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Move existing files along and the complete KDE module")
        onClicked: page.moduleClicked("kcm_desktoppaths")
    }

    FolderDialog {
        id: picker
        property string folderName: ""
        onAccepted: page.setPath(folderName, decodeURIComponent(String(selectedFolder).replace(/^file:\/\//, "")))
    }
}
