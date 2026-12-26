/*
    One recording in the list: its name, then when it was made, how long
    it is and how big; a mark when it has markers or a transcript. A
    right click offers the usual (rename, show in folder, copy, delete).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

QQC2.AbstractButton {
    id: row

    required property int index
    required property string path
    required property string name
    required property var modified
    required property var duration
    required property var size
    required property var markers
    required property string transcript
    required property string format
    property bool selected: false

    objectName: "row-" + name
    implicitHeight: Kirigami.Units.gridUnit * 3
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    Accessible.name: name
    Accessible.description: details.text

    leftPadding: Kirigami.Units.smallSpacing * 2 + Kirigami.Units.largeSpacing
    rightPadding: Kirigami.Units.smallSpacing * 2 + Kirigami.Units.largeSpacing

    background: NavHighlight {
        anchors.leftMargin: Kirigami.Units.smallSpacing * 2
        anchors.rightMargin: Kirigami.Units.smallSpacing * 2
        selected: row.selected
        hovered: row.hovered || row.ListView.isCurrentItem && row.ListView.view.activeFocus
    }

    contentItem: ColumnLayout {
        spacing: 1
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                text: row.name
                textFormat: Text.PlainText
                font.weight: row.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Kirigami.Icon {
                visible: row.markers.length > 0
                source: "flag"
                isMask: true
                color: Style.subText
                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.8
                Layout.preferredHeight: Layout.preferredWidth
            }
            Kirigami.Icon {
                visible: row.transcript !== ""
                source: "document-edit"
                isMask: true
                color: Style.subText
                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.8
                Layout.preferredHeight: Layout.preferredWidth
            }
        }
        QQC2.Label {
            id: details
            text: [Library.dateText(row.modified), Library.durationText(row.duration), Library.sizeText(row.size)].join("  ·  ")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: menu.popupAtCursor(row, [
            { id: "play", text: i18n("Play"), icon: "media-playback-start" },
            { id: "rename", text: i18n("Rename…"), icon: "edit-rename" },
            { separator: true },
            { id: "folder", text: i18n("Show in folder"), icon: "folder-open" },
            { id: "copy", text: i18n("Copy file"), icon: "edit-copy" },
            { separator: true },
            { id: "delete", text: i18n("Move to trash"), icon: "edit-delete" }])
    }
    Native.NativeMenu {
        id: menu
        onTriggered: key => {
            if (key === "play" || key === "rename" || key === "delete") {
                row.clicked();
                // the player page does these
                Qt.callLater(() => {
                    const p = row.Window.window ? row.Window.window.pageLoader.item : null;
                    if (!p || !p.isPlayer) return;
                    if (key === "play") p.play();
                    else if (key === "rename") p.askRename();
                    else p.askDelete();
                });
            }
            else if (key === "folder") Library.showInFolder(row.path);
            else if (key === "copy") Library.copyFile(row.path);
        }
    }
}
