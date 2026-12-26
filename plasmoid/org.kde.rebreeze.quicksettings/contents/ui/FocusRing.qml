/*
    Focus ring for items that take the keyboard focus: a rounded outline in the
    focus colour, drawn just inside the parent. Make it visible only while the
    parent has the focus.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    anchors.fill: parent
    anchors.margins: 1
    radius: parent && parent.radius !== undefined ? parent.radius : Kirigami.Units.cornerRadius
    color: "transparent"
    border.width: 2
    border.color: Kirigami.Theme.focusColor
    z: 10
}
