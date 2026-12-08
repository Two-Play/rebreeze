/*
    A row of tabs in one soft frame, one of them chosen:
    SegmentedTabs { model: [{ value: "light", text: i18n("Light") }, …]; value: x; onPicked: v => x = v }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Rectangle {
    id: tabs

    property var model: []
    property string value
    signal picked(string value)

    implicitWidth: row.implicitWidth + 6
    implicitHeight: row.implicitHeight + 6
    radius: Style.radius + 2
    color: Style.field
    border.width: 1
    border.color: Style.fieldBorder

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: tabs.model
            delegate: QQC2.AbstractButton {
                id: tab
                required property var modelData
                readonly property bool chosen: tabs.value === modelData.value
                objectName: "tab:" + modelData.value
                text: modelData.text
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                implicitWidth: Math.max(Kirigami.Units.gridUnit * 6, label.implicitWidth + Kirigami.Units.gridUnit * 2)
                implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.7)
                onClicked: tabs.picked(modelData.value)
                Accessible.role: Accessible.PageTab
                Accessible.selected: chosen
                background: Rectangle {
                    radius: Style.radius
                    color: tab.chosen ? Style.alpha(Style.text, 0.12) : tab.hovered ? Style.navHover : "transparent"
                    border.width: tab.visualFocus ? 2 : 0
                    border.color: Style.accent
                    Rectangle {
                        visible: tab.chosen
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Kirigami.Units.gridUnit
                        height: 3
                        radius: 1.5
                        color: Style.accent
                    }
                }
                contentItem: QQC2.Label {
                    id: label
                    text: tab.text
                    font.weight: tab.chosen ? Font.DemiBold : Font.Normal
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
