/*
    A value with a small label above, like the facts under the Windows
    task manager graphs. An optional colour mark ties it to a graph line.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

ColumnLayout {
    id: fact
    property string label
    property string value
    // "solid" or "dashed" mark in this colour before the label
    property color mark: "transparent"
    property bool dashed: false
    spacing: 0
    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Row {
            visible: fact.mark.a > 0
            spacing: 2
            Layout.alignment: Qt.AlignVCenter
            Repeater {
                model: fact.dashed ? 2 : 1
                delegate: Rectangle {
                    width: fact.dashed ? 5 : 12
                    height: 2
                    color: fact.mark
                }
            }
        }
        QQC2.Label {
            text: fact.label
            color: Style.subText
            font: Kirigami.Theme.smallFont
        }
    }
    QQC2.Label {
        text: fact.value
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
        font.features: { "tnum": 1 }
        elide: Text.ElideRight
        Layout.fillWidth: true
    }
}
