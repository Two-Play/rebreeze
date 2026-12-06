/*
    Background of anything clickable that looks like a card (tiles):
    hover and press surfaces, an accent border when current or focused.

    background: CardBackground { control: myButton; current: … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Templates as T

Rectangle {
    id: bg

    required property T.AbstractButton control
    property bool current: false

    radius: Style.radius
    color: control.down ? Style.cardPressed
         : control.hovered && !current ? Style.cardHover : Style.card
    border.width: current || control.visualFocus ? 2 : 1
    border.color: current || control.visualFocus ? Style.accent : Style.cardBorder
    Behavior on color { ColorAnimation { duration: Style.fast } }
}
