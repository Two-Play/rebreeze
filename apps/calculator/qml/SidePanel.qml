/*
    History and memory, beside the calculator in a wide window (or over
    the keypad in a narrow one), as in Windows 11. A click on a result
    takes it back into the calculator; a memory entry has its own MC, M+
    and M− under the pointer. The bin at the bottom empties the list.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui

Item {
    id: panel

    // "history" or "memory"
    property string tab: "history"
    // a click took something into the calculator (the narrow window
    // closes the panel then)
    signal used()

    readonly property bool programmer: Calc.mode === 2
    // the results of this kind of calculator, with their place in the list
    readonly property var historyEntries: Calc.history.map((e, i) => Object.assign({ index: i }, e))
                                                     .filter(e => e.programmer === panel.programmer)
    readonly property alias list: list

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing * 1.5
        spacing: Kirigami.Units.smallSpacing

        PillTabs {
            objectName: "panelTabs"
            Layout.fillWidth: true
            model: [{ value: "history", text: i18n("History") }, { value: "memory", text: i18n("Memory") }]
            value: panel.tab
            onPicked: v => panel.tab = v
        }

        ListView {
            id: list
            objectName: "panelList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            model: panel.tab === "history" ? panel.historyEntries : Calc.memory
            delegate: panel.tab === "history" ? historyDelegate : memoryDelegate

            QQC2.Label {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                visible: list.count === 0
                text: panel.tab === "history" ? i18n("There's no history yet.") : i18n("There's nothing saved in memory.")
                color: Style.subText
                wrapMode: Text.WordWrap
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            QQC2.ToolButton {
                objectName: "clearList"
                focusPolicy: Qt.NoFocus
                icon.name: "edit-delete"
                display: QQC2.AbstractButton.IconOnly
                text: panel.tab === "history" ? i18n("Clear history") : i18n("Clear all memory")
                enabled: list.count > 0
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: {
                    if (panel.tab === "history") Calc.clearHistory();
                    else Calc.memoryClear(-1);
                }
            }
        }
    }

    Component {
        id: historyDelegate
        QQC2.ItemDelegate {
            id: entry
            required property var modelData
            width: ListView.view.width
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            Accessible.name: (modelData.expression ?? "") + " " + (modelData.result ?? "")
            onClicked: {
                Calc.recallHistory(modelData.index);
                panel.used();
            }
            background: Rectangle {
                radius: Style.radius
                color: entry.down ? Style.cardPressed : entry.hovered ? Style.navHover : "transparent"
            }
            contentItem: ColumnLayout {
                spacing: 0
                QQC2.Label {
                    text: entry.modelData.expression ?? ""
                    color: Style.subText
                    horizontalAlignment: Text.AlignRight
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: entry.modelData.result ?? ""
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.6
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignRight
                    // smaller first, broken only if that is not enough
                    fontSizeMode: Text.HorizontalFit
                    minimumPointSize: Kirigami.Theme.defaultFont.pointSize
                    wrapMode: Text.WrapAnywhere
                    Layout.fillWidth: true
                }
            }
        }
    }

    Component {
        id: memoryDelegate
        QQC2.ItemDelegate {
            id: slot
            required property var modelData
            required property int index
            width: ListView.view.width
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            Accessible.name: modelData.text ?? ""
            onClicked: {
                Calc.memoryRecall(index);
                panel.used();
            }
            background: Rectangle {
                radius: Style.radius
                color: slot.down ? Style.cardPressed : slot.hovered ? Style.navHover : "transparent"
            }
            contentItem: ColumnLayout {
                spacing: 2
                QQC2.Label {
                    text: slot.modelData.text ?? ""
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.6
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignRight
                    // smaller first, broken only if that is not enough
                    fontSizeMode: Text.HorizontalFit
                    minimumPointSize: Kirigami.Theme.defaultFont.pointSize
                    wrapMode: Text.WrapAnywhere
                    Layout.fillWidth: true
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 2
                    opacity: slot.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Style.fast } }
                    Repeater {
                        model: [{ t: "MC", tip: i18n("Clear this memory") }, { t: "M+", tip: i18n("Add to this memory") },
                                { t: "M−", tip: i18n("Subtract from this memory") }]
                        CalcButton {
                            required property var modelData
                            kind: "op"
                            text: modelData.t
                            tip: modelData.tip
                            Layout.fillHeight: false
                            Layout.fillWidth: false
                            implicitWidth: Kirigami.Units.gridUnit * 2.2
                            implicitHeight: Kirigami.Units.gridUnit * 1.4
                            textScale: 0.8
                            enabled: !Calc.error
                            onClicked: {
                                if (modelData.t === "MC") Calc.memoryClear(slot.index);
                                else if (modelData.t === "M+") Calc.memoryAdd(slot.index);
                                else Calc.memorySubtract(slot.index);
                            }
                        }
                    }
                }
            }
        }
    }
}
