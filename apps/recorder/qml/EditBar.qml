/*
    The edits of a recording, below its waveform: trim (keep the chosen
    part) or cut out (remove it), the part as times, and saving it as a
    copy or – after asking – over the recording itself.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui

Card {
    id: bar

    required property var page
    readonly property bool working: Editor.busy && Editor.task === "edit"
    spacing: Kirigami.Units.largeSpacing

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        PillTabs {
            objectName: "editMode"
            model: [{ text: i18n("Trim"), value: "trim" }, { text: i18n("Cut out"), value: "cut" }]
            value: bar.page.editMode
            onPicked: v => bar.page.setMode(v)
        }
        QQC2.Label {
            objectName: "selectionLabel"
            text: i18nc("the chosen part of a recording: from, to, length", "%1 – %2 (%3)",
                        Library.durationText(bar.page.selectionStart), Library.durationText(bar.page.selectionEnd),
                        Library.durationText(bar.page.selectionEnd - bar.page.selectionStart))
            font.features: { "tnum": 1 }
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
        }
    }
    QQC2.Label {
        text: bar.page.editMode === "cut"
              ? i18n("Drag across the waveform to choose the part to remove.")
              : i18n("Drag across the waveform, or the edges, to choose the part to keep.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        QQC2.BusyIndicator {
            running: bar.working
            visible: running
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }
        QQC2.Label {
            visible: bar.working
            text: i18n("Saving…")
            color: Style.subText
        }
        Item { Layout.fillWidth: true }
        QQC2.Button {
            objectName: "cancelEdit"
            text: i18n("Cancel")
            icon.name: "dialog-cancel"
            enabled: !bar.working
            onClicked: bar.page.editing = false
        }
        QQC2.Button {
            objectName: "overwriteButton"
            text: i18n("Overwrite…")
            icon.name: "document-save"
            enabled: !Editor.busy && bar.page.selectionValid
            onClicked: bar.page.overwriteDialog.open()
        }
        AccentButton {
            objectName: "saveCopyButton"
            text: i18n("Save as copy")
            icon.name: "document-save-as"
            enabled: !Editor.busy && bar.page.selectionValid
            onClicked: bar.page.applyEdit(false)
        }
    }
}
