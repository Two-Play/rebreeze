/*
    One entry in the list of devices on the performance page: name, the
    current value and a small graph – like the left column of the Windows
    11 task manager.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

QQC2.AbstractButton {
    id: tab

    property string title
    property string subtitle
    property var values: []
    property var values2: []
    property bool autoScale: false
    property real minimumTop: 1
    property color lineColor: Style.accent
    property bool selected: false

    Layout.fillWidth: true
    padding: Kirigami.Units.largeSpacing
    leftPadding: Kirigami.Units.largeSpacing + 4
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: title
    Accessible.description: subtitle

    background: Rectangle {
        radius: Style.radius
        color: tab.selected ? Style.navSelected : (tab.hovered ? Style.navHover : "transparent")
        border.width: tab.visualFocus ? 2 : 0
        border.color: Style.accent
        Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            radius: 1.5
            height: tab.selected ? parent.height * 0.4 : 0
            opacity: tab.selected ? 1 : 0
            color: Style.accent
            Behavior on height { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2 } }
        }
    }

    contentItem: ColumnLayout {
        id: col
        spacing: 2
        QQC2.Label {
            text: tab.title
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: tab.subtitle
            color: Style.subText
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Graph {
            mini: true
            values: tab.values
            values2: tab.values2
            autoScale: tab.autoScale
            minimumTop: tab.minimumTop
            lineColor: tab.lineColor
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 1.6
            Layout.topMargin: 3
        }
    }
}
