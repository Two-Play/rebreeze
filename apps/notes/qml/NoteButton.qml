/*
    A small flat button on a note: a symbol in the note's text colour, a
    soft fill on hover and when it is on (bold, a list …).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.AbstractButton {
    id: button

    property string iconName
    property string label
    property color tint: "black"
    // checked: a format that is on (bold, a list …), drawn filled
    property int size: Kirigami.Units.gridUnit + Kirigami.Units.smallSpacing * 2

    implicitWidth: size
    implicitHeight: size
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    Accessible.name: label
    Accessible.role: Accessible.Button
    QQC2.ToolTip.text: label
    QQC2.ToolTip.visible: hovered && label !== ""
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Rectangle {
        radius: 4
        color: Qt.rgba(button.tint.r, button.tint.g, button.tint.b,
                       button.down ? 0.2 : button.checked ? (button.hovered ? 0.2 : 0.15) : button.hovered ? 0.1 : 0)
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.small
            height: width
            source: button.iconName
            isMask: true
            color: button.tint
            opacity: button.enabled ? 0.9 : 0.35
        }
    }
}
