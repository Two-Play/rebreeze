/*
    ReBreeze snap layouts: a glass panel inside the scene of the effect.
    No compositor blur reaches into an effect's own scene, so the panel
    blurs the picture of the desktop behind it itself and tints it with
    the window colour of the scheme, as the panels of the desktop do.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami

Item {
    id: panel

    // the item that shows the desktop; it has to fill the scene like this item's parent
    property Item backdrop
    property real radius: 12
    default property alias content: holder.data

    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false

    // a soft shadow
    Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        radius: panel.radius + 1
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.28)
    }
    ShaderEffectSource {
        id: behind
        anchors.fill: parent
        sourceItem: panel.backdrop
        sourceRect: Qt.rect(panel.x, panel.y, panel.width, panel.height)
        visible: false
    }
    FastBlur {
        id: blurred
        anchors.fill: parent
        source: behind
        radius: 48
        visible: false
    }
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: panel.radius
        visible: false
    }
    OpacityMask {
        anchors.fill: parent
        source: blurred
        maskSource: shape
    }
    Rectangle {
        anchors.fill: parent
        radius: panel.radius
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.80)
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.16)
    }
    Item {
        id: holder
        anchors.fill: parent
    }
}
