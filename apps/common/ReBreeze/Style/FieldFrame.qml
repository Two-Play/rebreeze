/*
    ReBreeze.Style: the frame of every text input (TextField, TextArea and
    the fields built on them, like Kirigami's SearchField), the same in all
    ReBreeze apps, modelled on the search field of the file manager (like
    Windows 11): a soft field surface with a hairline; with the keyboard
    focus the line turns accent and an accent bar grows in at the bottom.
    Read-only fields keep the surface but get no focus accent.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Rectangle {
    id: frame

    required property Item control
    readonly property bool focused: control.activeFocus && !control.readOnly

    implicitWidth: Kirigami.Units.gridUnit * 10
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.75)
    radius: Style.radius
    color: Style.field
    border.width: 1
    border.color: focused ? Style.accent
        : control.hovered && control.enabled && !control.readOnly ? Style.alpha(Style.text, Style.dark ? 0.16 : 0.22)
        : Style.fieldBorder
    opacity: control.enabled ? 1 : 0.5
    // focus is animated, hover shows at once
    Behavior on border.color { enabled: frame.focused; ColorAnimation { duration: Style.fast } }

    // the accent bar at the bottom while typing
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: frame.focused ? parent.width - 2 * parent.radius : 0
        height: 2
        radius: 1
        color: Style.accent
        Behavior on width { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
    }
}
