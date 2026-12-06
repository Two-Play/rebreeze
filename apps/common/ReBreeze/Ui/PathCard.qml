/*
    A card that shows a folder or file and lets the user pick another.
    picked(path) with a local path (no file:// prefix).

    PathCard { title: i18n("Downloads"); path: x; onPicked: p => … }
    PathCard { folder: false; nameFilters: ["Images (*.png *.jpg)"]; … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingCard {
    id: card
    property string path
    property bool folder: true
    property var nameFilters: []
    property string buttonText: i18n("Change…")
    signal picked(string path)
    chevron: false
    subtitle: path
    onClicked: open()

    function open() {
        if (folder) folderDialog.open();
        else fileDialog.open();
    }
    function local(url) {
        return decodeURIComponent(String(url).replace(/^file:\/\//, ""));
    }

    QQC2.Button {
        text: card.buttonText
        icon.name: card.folder ? "folder-open" : "document-open"
        onClicked: card.open()
    }
    FolderDialog {
        id: folderDialog
        title: card.title
        currentFolder: card.path !== "" ? "file://" + card.path : ""
        onAccepted: card.picked(card.local(selectedFolder))
    }
    FileDialog {
        id: fileDialog
        title: card.title
        nameFilters: card.nameFilters
        onAccepted: card.picked(card.local(selectedFile))
    }
}
