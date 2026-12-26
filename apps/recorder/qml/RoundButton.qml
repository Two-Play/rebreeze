/*
    A round button with a symbol: the big record and play buttons
    (filled: red for recording, the accent for playing) and the smaller
    ones beside them (soft fill on hover).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: button

    property string iconName
    property string label
    // the filled colour; transparent: a soft round button
    property color fill: "transparent"
    property color glyphColor: Style.text
    property real diameter: Kirigami.Units.gridUnit * 2.4
    // a square instead of the symbol (stop)
    property bool square: false

    implicitWidth: diameter
    implicitHeight: diameter
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: label
    Accessible.role: Accessible.Button
    QQC2.ToolTip.text: label
    QQC2.ToolTip.visible: hovered && label !== ""
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    scale: down ? 0.94 : 1
    Behavior on scale { NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }

    readonly property bool filled: fill.a > 0
    background: Rectangle {
        radius: width / 2
        color: !button.enabled ? (button.filled ? Style.alpha(button.fill, 0.35) : "transparent")
             : button.filled ? (button.down ? Qt.darker(button.fill, 1.15) : button.hovered ? Qt.lighter(button.fill, 1.1) : button.fill)
             : button.down ? Style.cardPressed : button.hovered ? Style.navHover : Style.card
        border.width: button.visualFocus ? 2 : (button.filled ? 0 : 1)
        border.color: button.visualFocus ? Style.text : Style.cardBorder
        Behavior on color { ColorAnimation { duration: Style.fast } }
    }
    contentItem: Item {
        Rectangle {
            visible: button.square
            anchors.centerIn: parent
            width: button.diameter * 0.3
            height: width
            radius: width * 0.18
            color: button.glyphColor
        }
        Kirigami.Icon {
            visible: !button.square
            anchors.centerIn: parent
            width: button.diameter >= Kirigami.Units.gridUnit * 3 ? Kirigami.Units.iconSizes.medium : Kirigami.Units.iconSizes.small
            height: width
            source: button.iconName
            isMask: true
            color: button.glyphColor
            opacity: button.enabled ? 1 : 0.5
        }
    }
}
