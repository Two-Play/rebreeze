/*
    The play queue: what plays now and what comes next. Double click
    plays one, the menu (or Del, Alt+Up/Down) removes or moves it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui
import ReBreeze.Ui.Native

Item {
    id: page

    required property Player player
    signal openFiles()

    // what "Clear" removed, for Undo
    property var cleared: []
    property int clearedIndex: -1

    readonly property int totalMs: player.queue.reduce((sum, x) => sum + (x.duration || 0), 0)

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.largeSpacing

        PageTitle {
            objectName: "queueTitle"
            pinned: false
            title: i18n("Play queue")
            subtitle: page.player.queue.length === 0 ? i18n("Empty")
                    : i18np("%1 item", "%1 items", page.player.queue.length) + " · " + Library.formatTime(page.totalMs)
            QQC2.Button {
                text: i18n("Add files")
                icon.name: "list-add"
                onClicked: page.openFiles()
            }
            QQC2.Button {
                objectName: "clearQueue"
                text: i18n("Clear")
                icon.name: "edit-clear-all"
                enabled: page.player.queue.length > 0
                onClicked: {
                    page.cleared = page.player.queue;
                    page.clearedIndex = page.player.index;
                    page.player.clear();
                    undoTimer.restart();
                }
            }
        }

        // "Clear" can be taken back for a while
        Notice {
            objectName: "clearedNotice"
            visible: page.cleared.length > 0 && page.player.queue.length === 0
            type: "info"
            text: i18np("The queue was cleared (1 item).", "The queue was cleared (%1 items).", page.cleared.length)
            actionText: i18n("Undo")
            onAction: {
                page.player.restoreQueue(page.cleared, page.clearedIndex);
                page.cleared = [];
            }
        }
        Timer { id: undoTimer; interval: 15000; onTriggered: page.cleared = [] }

        Kirigami.PlaceholderMessage {
            visible: page.player.queue.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            icon.name: "view-media-playlist"
            text: i18n("The queue is empty")
            explanation: i18n("Play something from the library, or drop files and folders here.")
        }

        ListView {
            id: list
            objectName: "queueList"
            visible: page.player.queue.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: page.player.queue
            currentIndex: -1
            keyNavigationEnabled: true
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            Keys.onDeletePressed: if (currentIndex >= 0) page.player.removeAt(currentIndex)
            Keys.onPressed: event => {
                if (event.modifiers & Qt.AltModifier && currentIndex >= 0) {
                    if (event.key === Qt.Key_Up && currentIndex > 0) { page.player.move(currentIndex, currentIndex - 1); currentIndex--; event.accepted = true; }
                    else if (event.key === Qt.Key_Down && currentIndex < count - 1) { page.player.move(currentIndex, currentIndex + 1); currentIndex++; event.accepted = true; }
                }
            }
            delegate: SongRow {
                required property var modelData
                required property int index
                width: ListView.view.width - Kirigami.Units.largeSpacing
                song: modelData
                playing: index === page.player.index
                selected: list.currentIndex === index
                onClicked: { list.currentIndex = index; list.forceActiveFocus(); }
                onPlay: page.player.playAt(index)
                onMenu: (x, y) => {
                    list.currentIndex = index;
                    menu.at = index;
                    menu.popup(this, x, y, [
                        { id: "play", text: i18n("Play"), icon: "media-playback-start" },
                        { separator: true },
                        { id: "up", text: i18n("Move up"), icon: "go-up", enabled: index > 0, shortcut: "Alt+Up" },
                        { id: "down", text: i18n("Move down"), icon: "go-down", enabled: index < list.count - 1, shortcut: "Alt+Down" },
                        { separator: true },
                        { id: "folder", text: i18n("Open the folder"), icon: "folder-open", enabled: (modelData.folder || "") !== "" },
                        { id: "remove", text: i18n("Remove from the queue"), icon: "list-remove", shortcut: "Del" }
                    ]);
                }
            }
            footer: Item { height: Kirigami.Units.gridUnit }
        }
    }

    NativeMenu {
        id: menu
        objectName: "queueMenu"
        property int at: -1
        onTriggered: id => {
            const p = page.player;
            if (id === "play") p.playAt(at);
            else if (id === "up") p.move(at, at - 1);
            else if (id === "down") p.move(at, at + 1);
            else if (id === "remove") p.removeAt(at);
            else if (id === "folder") Qt.openUrlExternally(Library.localUrl(p.queue[at].folder));
        }
    }
}
