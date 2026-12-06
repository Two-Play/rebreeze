/*
    Print jobs of one printer or of all (part of the Printers page,
    instead of KDE's separate print queue window): waiting jobs with
    hold, release and cancel, finished ones with print again.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property string printer: ""      // "" = all printers
    property bool active: false
    property bool finished: false
    spacing: 4
    Layout.fillWidth: true

    property int tick: 0
    Timer { interval: 3000; running: root.active; repeat: true; onTriggered: root.tick++ }
    Connections { target: DevicesPrinters; function onPrintersChanged() { root.tick++; } }
    readonly property var jobs: { tick; return active ? DevicesPrinters.jobs(printer, finished ? "completed" : "not-completed") : []; }

    function sizeText(bytes) {
        return bytes >= 1048576 ? i18nc("size", "%1 MB", (bytes / 1048576).toFixed(1)) : i18nc("size", "%1 kB", Math.max(1, Math.round(bytes / 1024)));
    }

    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: root.finished ? i18n("Finished jobs") : i18n("Waiting jobs"); first: root.printer === ""; Layout.fillWidth: true }
        QQC2.Switch {
            text: i18n("Show finished jobs")
            checked: root.finished
            onToggled: root.finished = checked
        }
    }
    QQC2.Label {
        visible: root.jobs.length === 0
        text: root.finished ? i18n("No finished jobs.") : i18n("Nothing is waiting to be printed.")
        color: Style.subText
    }
    Repeater {
        model: root.jobs
        delegate: SettingCard {
            id: job
            required property var modelData
            iconName: modelData.held ? "media-playback-pause" : (root.finished ? "dialog-ok" : "document-print")
            title: root.printer === "" ? i18n("Job %1 on %2", modelData.id, modelData.printer) : i18n("Job %1", modelData.id)
            subtitle: {
                const parts = [modelData.user, root.sizeText(modelData.size), modelData.time];
                if (modelData.held) parts.unshift(i18n("On hold"));
                if (modelData.status) parts.push(modelData.status);
                return parts.join(" · ");
            }
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: !root.finished
                    text: job.modelData.held ? i18n("Release") : i18n("Hold")
                    onClicked: DevicesPrinters.holdJob(job.modelData.id, !job.modelData.held, job.modelData.own)
                }
                QQC2.Button {
                    visible: root.finished
                    text: i18n("Print again")
                    onClicked: DevicesPrinters.restartJob(job.modelData.id, job.modelData.own)
                }
                QQC2.ToolButton {
                    visible: !root.finished
                    icon.name: "edit-delete"
                    onClicked: DevicesPrinters.cancelJob(job.modelData.id, job.modelData.own)
                    QQC2.ToolTip.text: i18n("Cancel job")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
}
