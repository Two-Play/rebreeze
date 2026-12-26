/*
    The one highlight of the ReBreeze buttons in the panel (start button,
    quick settings, date and time): a rounded plate behind the content that
    fades in on hover, gets stronger while pressed and stays faintly while
    the popup is open, plus a ring for the keyboard focus. Shape, strengths
    and timing are those of the task bar (org.kde.rebreeze.tasks, Task.qml),
    so every button in the panel answers the pointer the same way. Nothing
    moves or changes size: only the plate's opacity is animated.

    The same file lives in each plasmoid (they are separate packages);
    plasmoid/tests/panel.sh fails when the copies differ.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: highlight

    property bool hovered: false
    property bool pressed: false
    // the button's popup is open (or it is checked)
    property bool open: false
    // keyboard focus (not a mouse click)
    property bool focused: false

    // the task bar's values
    readonly property real inset: 3
    readonly property real radius: 6
    readonly property int duration: 156
    readonly property real hoverLevel: 0.10
    readonly property real pressedLevel: 0.14
    readonly property real openLevel: 0.07
    readonly property real level: pressed ? pressedLevel : hovered ? hoverLevel : open ? openLevel : 0

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        anchors.margins: highlight.inset
        radius: highlight.radius
        color: Kirigami.Theme.textColor
        opacity: highlight.level
        Behavior on opacity { NumberAnimation { duration: highlight.duration; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: highlight.inset
        radius: highlight.radius
        color: "transparent"
        border.width: 2
        border.color: Kirigami.Theme.focusColor
        visible: highlight.focused
    }
}
