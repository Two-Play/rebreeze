/*
    Rounds the corners of an item drawn into a layer (the 3D view):

      layer.enabled: true
      layer.effect: RoundedMask { radius: Style.radiusLarge }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects

MultiEffect {
    id: effect
    property real radius: 0

    maskEnabled: true
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1.0
    maskSource: mask

    Item {
        id: mask
        width: effect.width
        height: effect.height
        layer.enabled: true
        layer.smooth: true
        visible: false
        Rectangle {
            anchors.fill: parent
            radius: effect.radius
            antialiasing: true
        }
    }
}
