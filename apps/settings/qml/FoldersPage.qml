/*
    Own page "Folders" (replaces KDE's "Locations" module): where the
    desktop, downloads, documents, music, pictures, videos, templates and
    the public folder are kept. Changed with xdg-user-dirs-update (the
    user-dirs.dirs file the KDE module writes too); like there, the files
    of the old folder can be moved along.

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
        ["PROJECTS", i18n("Projects"), "folder-development"],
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
    // a folder was picked: ask about moving the files when the old folder
    // has any (and is not the home folder itself)
    function picked(name, title, dir) {
        const old = path(name);
        if (dir === old) return;
        const hasFiles = old !== Sys.homePath() && Sys.run("ls", ["-A", old]).trim() !== "";
        if (hasFiles) {
            moveDialog.name = name; moveDialog.folderTitle = title; moveDialog.from = old; moveDialog.to = dir;
            moveDialog.open();
        } else {
            setPath(name, dir);
        }
    }

    QQC2.Label {
        text: i18n("The folders apps use for saving and opening files.")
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
                onClicked: { picker.folderName = row.modelData[0]; picker.folderTitle = row.modelData[1]; picker.currentFolder = Nav.fileUrl(row.current); picker.open(); }
                Accessible.name: i18n("Change %1", row.title)
            }
        }
    }
    Notice {
        id: moveResult
        visible: text !== ""
        type: "warning"
        text: ""
    }

    Connections {
        target: AppsSystem
        function onMoveFinished(from, to, collisions, errors) {
            page.setPath(moveDialog.pendingName, to);
            moveResult.type = "warning";
            const parts = [];
            if (collisions > 0)
                parts.push(i18np("1 item could not be moved because it exists in the new folder.", "%1 items could not be moved because they exist in the new folder.", collisions));
            if (errors.length > 0)
                parts.push(i18np("1 item could not be moved: %2", "%1 items could not be moved: %2", errors.length, errors.slice(0, 3).join("; ")));
            moveResult.text = parts.join(" ");
        }
    }
    FolderDialog {
        id: picker
        property string folderName: ""
        property string folderTitle: ""
        onAccepted: page.picked(folderName, folderTitle, decodeURIComponent(String(selectedFolder).replace(/^file:\/\//, "")))
    }
    FormDialog {
        id: moveDialog
        property string name
        property string folderTitle
        property string from
        property string to
        title: i18n("Move the files too?")
        acceptText: i18n("Move files")
        acceptIcon: "edit-move"
        onAccepted: {
            // in a thread of its own: the window stays usable; the folder
            // changes when the files are moved (moveFinished)
            moveResult.type = "info";
            moveResult.text = i18n("Moving the files …");
            pendingName = name;
            AppsSystem.moveContentsAsync(from, to);
        }
        property string pendingName: ""
        QQC2.Label {
            text: i18n("%1 now is %2. Move the files of %3 there?", moveDialog.folderTitle, page.shown(moveDialog.to), page.shown(moveDialog.from))
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.Button {
            text: i18n("Change without moving")
            onClicked: { page.setPath(moveDialog.name, moveDialog.to); moveDialog.close(); }
        }
    }
}
