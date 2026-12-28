/*
    A small flat button with only an icon: its name for screen readers and
    as a tool tip, a ring when it has the keyboard focus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: button

    // shown instead of an icon when set (an emoji, a letter)
    property string glyph: ""
    property bool chosen: false

    hoverEnabled: true
    activeFocusOnTab: true
    implicitWidth: Kirigami.Units.gridUnit * 1.7
    implicitHeight: implicitWidth
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    QQC2.ToolTip.visible: hovered && text !== ""
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    QQC2.ToolTip.text: text

    background: Rectangle {
        radius: Style.radius
        color: button.down ? Style.cardPressed : button.chosen ? Style.selected : button.hovered ? Style.chipHover : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.accent
        Behavior on color { ColorAnimation { duration: Style.fast } }
    }
    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            visible: button.glyph === ""
            width: Kirigami.Units.iconSizes.small
            height: width
            source: button.icon.name
            isMask: true
            color: button.enabled ? Style.text : Style.subText
        }
        Text {
            anchors.centerIn: parent
            visible: button.glyph !== ""
            text: button.glyph
            color: Style.text
            font.pixelSize: Math.round(button.height * 0.55)
        }
    }
}
