/*
    ReBreeze.Style: the slider of the quick settings (a thin track filled
    with the accent, a round thumb with an accent dot) instead of KDE's
    desktop style with its row of tick marks. Steps still snap.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

T.Slider {
    id: control

    // whole even pixels, like the 4 pixel track: both centre exactly
    readonly property int thumb: 2 * Math.round(Kirigami.Units.gridUnit * 0.55)

    implicitWidth: horizontal ? Kirigami.Units.gridUnit * 11 : Kirigami.Units.gridUnit * 1.6
    implicitHeight: horizontal ? Kirigami.Units.gridUnit * 1.6 : Kirigami.Units.gridUnit * 11
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    leftPadding: horizontal ? thumb / 2 - 2 : 0
    rightPadding: leftPadding
    topPadding: horizontal ? 0 : thumb / 2 - 2
    bottomPadding: topPadding

    background: Item {
        x: control.leftPadding + (control.horizontal ? 0 : (control.availableWidth - width) / 2)
        y: control.topPadding + (control.horizontal ? Math.round((control.availableHeight - height) / 2) : 0)
        width: control.horizontal ? control.availableWidth : 4
        height: control.horizontal ? 4 : control.availableHeight
        Rectangle {
            anchors.fill: parent
            radius: 2
            color: Qt.alpha(Kirigami.Theme.textColor, 0.22)
        }
        Rectangle {
            // filled from the start (left, right when mirrored, or bottom)
            x: control.horizontal && control.mirrored ? parent.width - width : 0
            y: control.horizontal ? 0 : parent.height - height
            width: control.horizontal ? control.position * parent.width : parent.width
            height: control.horizontal ? parent.height : control.position * parent.height
            radius: 2
            color: Style.accent
        }
    }

    handle: Rectangle {
        x: control.leftPadding + (control.horizontal ? control.visualPosition * (control.availableWidth - width) : (control.availableWidth - width) / 2)
        y: control.topPadding + (control.horizontal ? Math.round((control.availableHeight - height) / 2) : control.visualPosition * (control.availableHeight - height))
        width: control.thumb
        height: width
        radius: width / 2
        color: Qt.lighter(Kirigami.Theme.backgroundColor, 1.35)
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
        // keyboard focus: a 2 px accent ring (hover alone only grows the dot)
        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: Style.accent
            visible: control.visualFocus
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Style.accent
            antialiasing: true
            // not resized: that moved it by half pixels
            scale: control.pressed ? 0.42 : control.hovered ? 0.66 : 0.52
            Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
        }
    }
}
