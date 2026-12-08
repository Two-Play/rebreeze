/*
    The pages of a window as tabs in one soft track; the pill under the
    chosen one slides along. Left and right arrows work when it has the
    keyboard.

    PillTabs {
        model: [{ value: "general", text: i18n("General") }, …]
        value: page
        onPicked: v => page = v
    }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Rectangle {
    id: tabs

    // [{value, text}]
    property var model: []
    property string value
    signal picked(string value)

    readonly property int currentIndex: model.findIndex(e => e.value === value)
    function step(by) {
        const to = currentIndex + by;
        if (to >= 0 && to < model.length) picked(model[to].value);
    }

    implicitWidth: row.implicitWidth + 6
    implicitHeight: row.implicitHeight + 6
    radius: Style.radius + 1
    color: Style.track

    activeFocusOnTab: true
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Accessible.role: Accessible.PageTabList

    Rectangle {
        readonly property Item target: repeater.count > tabs.currentIndex && tabs.currentIndex >= 0
                                       ? repeater.itemAt(tabs.currentIndex) : null
        visible: target !== null
        x: target ? target.x + 3 : 3
        y: 3
        width: target ? target.width : 0
        height: target ? target.height : 0
        radius: Style.radius
        color: Style.card
        border.color: tabs.activeFocus ? Style.accent : Style.cardBorder
        Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        x: 3
        y: 3
        Repeater {
            id: repeater
            model: tabs.model
            delegate: QQC2.AbstractButton {
                id: tab
                required property var modelData
                readonly property bool chosen: tabs.value === modelData.value
                objectName: "tab:" + modelData.value
                text: modelData.text
                implicitWidth: label.implicitWidth + Kirigami.Units.gridUnit * 1.6
                implicitHeight: label.implicitHeight + Kirigami.Units.smallSpacing * 3
                hoverEnabled: true
                focusPolicy: Qt.NoFocus
                onClicked: tabs.picked(modelData.value)
                Accessible.role: Accessible.PageTab
                Accessible.selected: chosen
                contentItem: QQC2.Label {
                    id: label
                    text: tab.text
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: tab.chosen || tab.hovered ? Style.text : Style.subText
                }
                background: null
            }
        }
    }
}
