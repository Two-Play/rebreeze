/*
    The steps running: each with its state (waiting, working with the
    build's progress, done, failed, skipped) and the last thing its script
    reported; the whole output below. At the end what went wrong, if
    anything, and signing out.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "progressPage"
    readonly property var steps: Installer.steps
    readonly property int doneCount: steps.filter(s => s.state === "done" || s.state === "failed" || s.state === "skipped").length
    readonly property bool cancelled: steps.some(s => s.state === "skipped")
    readonly property bool removing: win.mode === "remove"

    PageTitle {
        objectName: "progressTitle"
        title: Installer.running ? (page.removing ? i18n("Removing ReBreeze …") : i18n("Installing ReBreeze …"))
            : Installer.failedCount > 0 ? i18n("Finished with problems")
            : page.cancelled ? i18n("Cancelled")
            : page.removing ? i18n("ReBreeze is removed") : i18n("ReBreeze is ready")
        subtitle: Installer.running ? i18n("Step %1 of %2", Math.min(Installer.current + 1, page.steps.length), page.steps.length)
            : Installer.failedCount > 0 ? i18np("One step did not work – see the output below.", "%1 steps did not work – see the output below.", Installer.failedCount)
            : i18n("Sign out and in again once so that every app picks up the change.")
    }

    QQC2.ProgressBar {
        Layout.fillWidth: true
        from: 0
        to: Math.max(1, page.steps.length)
        value: page.doneCount
        visible: Installer.running
        Accessible.name: i18n("Step %1 of %2", Math.min(Installer.current + 1, page.steps.length), page.steps.length)
    }

    Card {
        objectName: "progressCard"
        spacing: Kirigami.Units.largeSpacing
        Repeater {
            model: page.steps
            RowLayout {
                id: row
                Accessible.role: Accessible.ListItem
                Accessible.name: modelData.title + ", " + (modelData.state === "done" ? i18n("done") : modelData.state === "failed" ? i18n("failed")
                    : modelData.state === "running" ? i18n("running") : modelData.state === "skipped" ? i18n("skipped") : i18n("waiting"))
                required property var modelData
                required property int index
                objectName: "progress-" + modelData.id
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                opacity: modelData.state === "waiting" || modelData.state === "skipped" ? 0.6 : 1

                Item {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: Kirigami.Units.iconSizes.smallMedium
                    implicitHeight: implicitWidth
                    QQC2.BusyIndicator {
                        anchors.centerIn: parent
                        width: parent.width * 1.3; height: width
                        running: row.modelData.state === "running"
                        visible: running
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: row.modelData.state !== "running"
                        radius: width / 2
                        color: row.modelData.state === "done" ? Style.positive
                             : row.modelData.state === "failed" ? Style.negative : "transparent"
                        border.width: row.modelData.state === "waiting" || row.modelData.state === "skipped" ? 1.5 : 0
                        border.color: Style.subText
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: parent.width * 0.7; height: width
                            visible: row.modelData.state === "done" || row.modelData.state === "failed"
                            source: row.modelData.state === "done" ? "checkmark" : "dialog-close"
                            isMask: true
                            color: Style.luminance(parent.color) > 0.45 ? "#1a1a1a" : "white"
                        }
                    }
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: row.modelData.title
                        font.bold: row.modelData.state === "running"
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }
                    QQC2.Label {
                        visible: text !== ""
                        text: row.modelData.state === "skipped" ? i18n("Skipped")
                            : row.modelData.state === "failed" ? i18n("Did not work")
                            : row.modelData.state === "running" && row.modelData.progress >= 0 ? i18n("Building … %1 %", Math.round(row.modelData.progress * 100))
                            : row.modelData.message
                        color: row.modelData.state === "failed" ? Style.negative : Style.subText
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    QQC2.ProgressBar {
                        visible: row.modelData.state === "running" && row.modelData.progress >= 0
                        Layout.fillWidth: true
                        from: 0; to: 1
                        value: Math.max(0, row.modelData.progress)
                    }
                }
            }
        }
    }

    ExpanderCard {
        id: details
        objectName: "logCard"
        iconName: "utilities-terminal"
        title: i18n("Output")
        subtitle: i18n("Everything the scripts wrote")
        expanded: Installer.failedCount > 0
        QQC2.ScrollView {
            id: logScroll
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 14
            Layout.margins: Kirigami.Units.largeSpacing
            QQC2.TextArea {
                id: logText
                objectName: "logText"
                Accessible.name: i18n("Output")
                readOnly: true
                wrapMode: TextEdit.WrapAnywhere
                font.family: "monospace"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                text: Installer.log
                textFormat: TextEdit.PlainText
                background: null
                // follows the output
                onTextChanged: cursorPosition = length
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        QQC2.Button {
            objectName: "stopStepButton"
            visible: Installer.running
            text: i18n("Stop this step")
            icon.name: "process-stop"
            onClicked: Installer.stopStep()
        }
        QQC2.Button {
            objectName: "cancelButton"
            visible: Installer.running
            text: i18n("Cancel the remaining steps")
            icon.name: "dialog-cancel"
            onClicked: Installer.cancel()
        }
        QQC2.Button {
            visible: Installer.finished
            text: i18n("Show log file")
            icon.name: "document-open-folder"
            onClicked: Installer.openLogFolder()
        }
        Item { Layout.fillWidth: true }
        QQC2.Button {
            objectName: "closeButton"
            visible: Installer.finished
            text: i18n("Close")
            onClicked: win.close()
        }
        AccentButton {
            objectName: "logoutButton"
            visible: Installer.finished && page.doneCount > 0 && Installer.failedCount === 0 && !page.cancelled
            text: i18n("Sign out now")
            icon.name: "system-log-out"
            onClicked: Installer.logout()
        }
    }
}
