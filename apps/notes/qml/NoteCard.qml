/*
    A note in the overview: a card in its colour with the title, the
    first lines, when it was changed, the ticked boxes of its check list.
    Buttons on hover (pin, archive, delete; in "Recently deleted":
    restore and delete for good), a menu on right click.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Notes
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native
import "colors.js" as Colors

Item {
    id: card

    required property string noteId
    required property string noteTitle
    required property string preview
    required property string progress
    required property string noteColor
    required property double modified
    required property double deleted
    required property bool pinned
    required property bool open
    required property bool above

    property var overview
    property string mode
    readonly property bool dark: Style.dark
    readonly property color ink: Colors.text(dark)
    objectName: "card-" + noteId

    function activate() {
        if (mode === "trash") return;
        overview.app.showNote(noteId);
    }
    function entries() {
        if (mode === "trash") return [
            { id: "restore", text: i18n("Restore"), icon: "edit-undo" },
            { id: "purge", text: i18n("Delete for good"), icon: "edit-delete" }
        ];
        return [
            { id: "show", text: i18n("Show on the desktop"), icon: "view-visible" },
            { iconRow: Colors.names.map(c => ({ id: "color:" + c, icon: Desktop.swatch(Colors.dot(c), c === card.noteColor), text: overview.colorLabel(c) })) },
            { separator: true },
            { id: "pin", text: card.pinned ? i18n("Unpin") : i18n("Pin to the top"), icon: "pin" },
            { id: "archive", text: mode === "archive" ? i18n("Take out of the archive") : i18n("Archive"), icon: mode === "archive" ? "archive-extract" : "archive-insert" },
            { id: "export", text: i18n("Export…"), icon: "document-export" },
            { separator: true },
            { id: "delete", text: i18n("Delete"), icon: "edit-delete" }
        ];
    }
    function trigger(key) {
        if (key.startsWith("color:")) Notes.setColor(noteId, key.slice(6));
        else if (key === "show") overview.app.showNote(noteId);
        else if (key === "pin") Notes.setPinned(noteId, !pinned);
        else if (key === "archive") Notes.setArchived(noteId, mode !== "archive");
        else if (key === "export") overview.exportNote(noteId);
        else if (key === "delete") overview.deleteNote(noteId);
        else if (key === "restore") Notes.restore(noteId);
        else if (key === "purge") overview.askPurge(noteId);
    }

    Rectangle {
        id: face
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing + 1
        radius: Style.radius + 2
        color: Colors.background(card.noteColor, card.dark)
        border.width: area.containsMouse || card.activeFocus ? 2 : 1
        border.color: area.containsMouse || card.activeFocus ? Colors.dot(card.noteColor) : Colors.border(card.dark)
        opacity: card.mode === "trash" ? 0.8 : 1
        scale: area.pressed ? 0.98 : 1
        Behavior on scale { NumberAnimation { duration: Style.fast } }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: card.mode === "trash" ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) menu.popupAtCursor(card, card.entries());
                else card.activate();
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                QQC2.Label {
                    objectName: "cardTitle"
                    Layout.fillWidth: true
                    text: card.noteTitle !== "" ? card.noteTitle : i18n("Empty note")
                    textFormat: Text.PlainText
                    color: card.ink
                    opacity: card.noteTitle !== "" ? 1 : 0.6
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                }
                Kirigami.Icon {
                    visible: card.pinned && !area.containsMouse
                    source: "pin"
                    isMask: true
                    color: card.ink
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
            }
            QQC2.Label {
                objectName: "cardPreview"
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: card.preview
                color: Colors.subText(card.dark)
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                clip: true
                textFormat: Text.PlainText
                verticalAlignment: Text.AlignTop
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                QQC2.Label {
                    objectName: "cardWhen"
                    Layout.fillWidth: true
                    text: card.mode === "trash"
                        ? i18np("Removed for good in 1 day", "Removed for good in %1 days", Notes.daysLeft(card.noteId))
                        : card.overview.when(card.modified)
                    color: Colors.subText(card.dark)
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                }
                Rectangle {
                    visible: card.progress !== ""
                    radius: height / 2
                    color: Qt.rgba(card.ink.r, card.ink.g, card.ink.b, 0.1)
                    implicitWidth: progressRow.implicitWidth + Kirigami.Units.smallSpacing * 2
                    implicitHeight: progressRow.implicitHeight + 2
                    Row {
                        id: progressRow
                        anchors.centerIn: parent
                        spacing: 2
                        Kirigami.Icon {
                            source: "checkbox"
                            isMask: true
                            color: card.ink
                            width: Kirigami.Units.iconSizes.small * 0.8
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        QQC2.Label {
                            text: card.progress
                            color: card.ink
                            font: Kirigami.Theme.smallFont
                        }
                    }
                }
                Kirigami.Icon {
                    visible: card.open && card.mode === "notes"
                    source: "view-visible"
                    isMask: true
                    color: Colors.subText(card.dark)
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    QQC2.ToolTip.text: i18n("On the desktop")
                }
            }
        }

        // ---- buttons on hover --------------------------------------------------------------
        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: 1
            visible: area.containsMouse || hovered
            readonly property bool hovered: pinB.hovered || archB.hovered || delB.hovered || restB.hovered
            NoteButton {
                id: pinB
                objectName: "pinButton"
                visible: card.mode !== "trash"
                iconName: "pin"
                label: card.pinned ? i18n("Unpin") : i18n("Pin to the top")
                checked: card.pinned
                tint: card.ink
                onClicked: Notes.setPinned(card.noteId, !card.pinned)
            }
            NoteButton {
                id: archB
                objectName: "archiveButton"
                visible: card.mode !== "trash"
                iconName: card.mode === "archive" ? "archive-extract" : "archive-insert"
                label: card.mode === "archive" ? i18n("Take out of the archive") : i18n("Archive")
                tint: card.ink
                onClicked: Notes.setArchived(card.noteId, card.mode !== "archive")
            }
            NoteButton {
                id: restB
                objectName: "restoreButton"
                visible: card.mode === "trash"
                iconName: "edit-undo"
                label: i18n("Restore")
                tint: card.ink
                onClicked: Notes.restore(card.noteId)
            }
            NoteButton {
                id: delB
                objectName: "deleteButton"
                iconName: "edit-delete"
                label: card.mode === "trash" ? i18n("Delete for good") : i18n("Delete")
                tint: card.ink
                onClicked: card.mode === "trash" ? card.overview.askPurge(card.noteId) : card.overview.deleteNote(card.noteId)
            }
        }
    }

    Native.NativeMenu {
        id: menu
        onTriggered: key => card.trigger(key)
    }
}
