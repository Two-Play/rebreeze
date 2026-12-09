/*
    Background of a navigation entry: hover and selection surface with
    the accent pill on the left (like the Windows 11 navigation and the
    taskbar). Used by NavItem and by entries that need more than that
    (e.g. the places of the file manager).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Rectangle {
    id: hl

    property bool selected: false
    property bool hovered: false
    property bool focused: false
    // overrides the surface (e.g. while files are dragged over it)
    property color highlight: "transparent"
    // false: hover and selection change at once, without a fade
    property bool animated: true

    radius: Style.radius
    color: highlight.a > 0 ? highlight : selected ? Style.navSelected : hovered ? Style.navHover : "transparent"
    border.width: focused ? 2 : 0
    border.color: Style.accent
    Behavior on color { enabled: hl.animated; ColorAnimation { duration: Style.fast } }

    Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.pillWidth
        radius: width / 2
        height: hl.selected ? parent.height * 0.45 : 0
        opacity: hl.selected ? 1 : 0
        color: Style.accent
        Behavior on height { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2 } }
    }
}
