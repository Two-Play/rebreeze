/*
    ReBreeze.Style: the hover surface of buttons and drop-down boxes. A soft
    fill like the app buttons in the panel, instead of the accent outline of
    KDE's desktop style (which then only marks keyboard focus).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    property Item control
    property bool down: control.down
    property bool on: false

    anchors.fill: parent
    // inside the frame KDE's style draws around framed buttons
    anchors.margins: control.flat ? 0 : 1
    radius: Kirigami.Units.cornerRadius
    color: Kirigami.Theme.textColor
    opacity: !control.enabled ? 0
           : down ? 0.13
           : control.hovered ? (on ? 0.06 : 0.08)
           : 0
    Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
}
