/*
    The last file operations: what was copied, moved or deleted, and after a
    cancel or an error which items were done and which were not.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.Dialog {
    id: dialog
    objectName: "operations"

    title: i18n("File operations")
    modal: true
    focus: true
    anchors.centerIn: QQC2.Overlay.overlay
    width: Math.min(Kirigami.Units.gridUnit * 36, parent ? parent.width * 0.9 : 600)
    height: Math.min(Kirigami.Units.gridUnit * 28, parent ? parent.height * 0.85 : 500)
    standardButtons: QQC2.Dialog.Close

    function stateText(op) {
        switch (op.state) {
        case "running": return i18n("Running…");
        case "done": return i18n("Done");
        case "cancelled": return i18n("Cancelled");
        case "failed": return i18n("Failed");
        default: return i18n("Partly done");
        }
    }
    function lines(op) {
        const out = [];
        if (op.error) out.push(op.error);
        if (op.openCount) out.push(i18n("Not done (%1):", op.openCount), ...op.open);
        if (op.doneCount) out.push(i18n("Done (%1):", op.doneCount), ...op.done);
        return out.join("\n");
    }

    contentItem: ListView {
        id: list
        clip: true
        spacing: Kirigami.Units.largeSpacing
        model: Files.operations
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        delegate: ColumnLayout {
            id: op
            required property var modelData
            required property int index
            // open at once what did not work out
            property bool open: index === 0 && modelData.state !== "done" && modelData.state !== "running"
            width: list.width - Kirigami.Units.gridUnit
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                QQC2.Label {
                    text: op.modelData.title
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: dialog.stateText(op.modelData) + " · " + op.modelData.time
                    color: op.modelData.state === "failed" ? Kirigami.Theme.negativeTextColor : Style.subText
                }
                QQC2.ToolButton {
                    visible: dialog.lines(op.modelData) !== ""
                    text: op.open ? i18n("Hide") : i18n("Files")
                    onClicked: op.open = !op.open
                }
            }
            TextEdit {
                visible: op.open
                text: visible ? dialog.lines(op.modelData) : ""
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                color: Style.subText
                selectionColor: Kirigami.Theme.highlightColor
                font: Kirigami.Theme.smallFont
                Layout.fillWidth: true
            }
        }
        QQC2.Label {
            anchors.centerIn: parent
            visible: list.count === 0
            text: i18n("Nothing has been copied, moved or deleted yet.")
            color: Style.subText
        }
    }
}
