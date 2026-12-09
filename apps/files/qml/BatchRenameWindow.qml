/*
    Renaming many files at once, in a window of its own like the
    properties: number them, or replace text in their names. The preview
    shows every new name before anything happens, and what stands in the
    way; extensions stay as they are.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: dlg
    objectName: "batchRename"

    // set when the window is made
    required property var urls
    required property var dirs
    required property var taken

    property string mode: "number"
    property string failure: ""
    readonly property var rule: mode === "number"
        ? ({ mode: "number", name: baseName.text, start: start.value, digits: digits.value, before: before.checked })
        : ({ mode: "replace", find: find.text, replace: replacement.text, matchCase: matchCase.checked })
    readonly property var preview: Files.renamePreview(urls, dirs, rule, taken)
    readonly property int changes: preview.filter(r => r.name !== r.newName).length
    readonly property int problems: preview.filter(r => r.error !== "").length
    readonly property bool ready: changes > 0 && problems === 0

    function apply() {
        if (!ready) return;
        failure = Files.renameMany(urls, dirs, rule, taken);
        if (failure === "") close();
    }
    function focusFirst() {
        (mode === "number" ? baseName : find).forceActiveFocus();
    }
    onModeChanged: {
        failure = "";
        Qt.callLater(focusFirst);
    }

    width: Kirigami.Units.gridUnit * 30
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 30
    flags: Qt.Dialog
    modality: Qt.WindowModal
    // a dialog: solid, no blur
    color: Style.window
    title: i18np("Rename %1 item", "Rename %1 items", urls.length)

    Component.onCompleted: {
        // enough digits that the names sort as they are numbered
        digits.value = String(urls.length).length;
        focusFirst();
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        onActivated: dlg.close()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- what this is about ---------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.gridUnit

            Rectangle {
                implicitWidth: Kirigami.Units.gridUnit * 3.5
                implicitHeight: implicitWidth
                radius: Style.radius * 2
                color: Style.card
                border.color: Style.cardBorder
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.medium
                    height: width
                    source: "edit-rename"
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                QQC2.Label {
                    text: dlg.title
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.35
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: i18n("File name extensions stay as they are.")
                    color: Style.subText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        PillTabs {
            objectName: "batchModes"
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            model: [{ value: "number", text: i18n("Number") }, { value: "replace", text: i18n("Replace text") }]
            value: dlg.mode
            onPicked: v => dlg.mode = v
        }

        // ---- how --------------------------------------------------------------------
        PaneCard {
            visible: dlg.mode === "number"
            PaneRow {
                label: i18n("New name")
                QQC2.TextField {
                    id: baseName
                    objectName: "batchName"
                    placeholderText: i18n("Keep the names")
                    Accessible.name: i18n("New name")
                    Layout.fillWidth: true
                    onAccepted: dlg.apply()
                }
            }
            PaneRow {
                label: i18n("Start at")
                QQC2.SpinBox {
                    id: start
                    objectName: "batchStart"
                    from: 0
                    to: 999999
                    value: 1
                    editable: true
                    Accessible.name: i18n("Start at")
                }
                Item { Layout.fillWidth: true }
                QQC2.Label { text: i18n("Digits"); color: Style.subText }
                QQC2.SpinBox {
                    id: digits
                    objectName: "batchDigits"
                    from: 1
                    to: 9
                    Accessible.name: i18n("Digits")
                }
            }
            SwitchRow {
                id: before
                objectName: "batchBefore"
                text: i18n("Number before the name")
            }
        }
        PaneCard {
            visible: dlg.mode === "replace"
            PaneRow {
                label: i18n("Find")
                QQC2.TextField {
                    id: find
                    objectName: "batchFind"
                    Accessible.name: i18n("Find")
                    Layout.fillWidth: true
                    onAccepted: dlg.apply()
                }
            }
            PaneRow {
                label: i18n("Replace with")
                QQC2.TextField {
                    id: replacement
                    objectName: "batchReplace"
                    Accessible.name: i18n("Replace with")
                    Layout.fillWidth: true
                    onAccepted: dlg.apply()
                }
            }
            SwitchRow {
                id: matchCase
                objectName: "batchCase"
                text: i18n("Match case")
            }
        }

        // ---- the preview ------------------------------------------------------------
        SectionLabel {
            text: i18n("Preview")
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        PaneCard {
            Layout.fillHeight: true
            Layout.bottomMargin: Kirigami.Units.gridUnit
            padding: Kirigami.Units.smallSpacing
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: dlg.preview
                // typing must not throw the list back to the top
                property real keptY: 0
                onContentYChanged: if (moving || bar.pressed) keptY = contentY
                onModelChanged: Qt.callLater(() => contentY = originY + Math.max(0, Math.min(keptY, contentHeight - height)))
                QQC2.ScrollBar.vertical: QQC2.ScrollBar { id: bar }
                delegate: Rectangle {
                    id: entry
                    required property var modelData
                    readonly property bool changed: modelData.name !== modelData.newName
                    readonly property bool wrong: modelData.error !== ""
                    width: list.width - (bar.visible ? bar.width : 0)
                    height: lines.implicitHeight + Kirigami.Units.smallSpacing * 2.5
                    radius: Style.radius
                    color: wrong ? Style.alpha(Style.negative, 0.13) : "transparent"

                    RowLayout {
                        id: lines
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Kirigami.Units.largeSpacing
                        anchors.rightMargin: Kirigami.Units.largeSpacing
                        spacing: Kirigami.Units.largeSpacing
                        QQC2.Label {
                            text: entry.modelData.name
                            color: Style.subText
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.alignment: Qt.AlignTop
                        }
                        Kirigami.Icon {
                            source: "go-next-symbolic"
                            opacity: entry.changed ? 0.8 : 0.25
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            Layout.alignment: Qt.AlignTop
                        }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            QQC2.Label {
                                text: entry.modelData.newName
                                color: entry.wrong ? Style.negative : entry.changed ? Style.text : Style.subText
                                font.weight: entry.changed ? Font.DemiBold : Font.Normal
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                visible: entry.wrong
                                text: entry.modelData.error
                                color: Style.negative
                                font: Kirigami.Theme.smallFont
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }

        // ---- how it stands, and the buttons -----------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: buttons.implicitHeight + Kirigami.Units.gridUnit * 1.2
            color: Style.raisedSolid
            Rectangle {
                width: parent.width
                height: 1
                color: Style.separator
            }
            RowLayout {
                id: buttons
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.gridUnit
                anchors.rightMargin: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.smallSpacing * 2
                QQC2.Label {
                    objectName: "batchSummary"
                    text: dlg.failure !== "" ? dlg.failure
                        : dlg.problems ? i18np("%1 name does not work yet", "%1 names do not work yet", dlg.problems)
                        : dlg.changes ? i18np("%1 item gets a new name", "%1 items get a new name", dlg.changes)
                        : i18n("No name changes yet")
                    color: dlg.failure !== "" || dlg.problems ? Style.negative : Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                AccentButton {
                    objectName: "batchApply"
                    text: i18n("Rename")
                    enabled: dlg.ready
                    onClicked: dlg.apply()
                }
                QQC2.Button {
                    text: i18n("Cancel")
                    onClicked: dlg.close()
                }
            }
        }
    }

    // ---- small pieces -------------------------------------------------------------------

    component PaneCard: Card {
        Layout.leftMargin: Kirigami.Units.gridUnit
        Layout.rightMargin: Kirigami.Units.gridUnit
    }
    component PaneRow: InfoRow {
        labelWidth: Kirigami.Units.gridUnit * 7
        labelAlignment: Qt.AlignVCenter
    }
    component SwitchRow: RowLayout {
        id: option
        property string text
        property alias checked: toggle.checked
        Layout.fillWidth: true
        QQC2.Label {
            text: option.text
            color: Style.subText
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Switch {
            id: toggle
            Accessible.name: option.text
        }
    }
}
