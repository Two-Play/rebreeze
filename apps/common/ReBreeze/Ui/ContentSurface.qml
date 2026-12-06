/*
    The surface right of the navigation that holds the pages, rounded only
    towards the window in the top-left corner (like Windows 11). Put it in
    a RowLayout next to the sidebar; children fill it.

    ContentSurface { Loader { anchors.fill: parent; … } }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: surface

    default property alias content: inner.data

    Layout.fillWidth: true
    Layout.fillHeight: true
    color: Style.content
    radius: Style.radiusLarge
    border.color: Style.cardBorder
    // only the top-left corner shows rounded: extend past the other edges
    Layout.rightMargin: -radius
    Layout.bottomMargin: -radius

    Item {
        id: inner
        anchors.fill: parent
        anchors.rightMargin: surface.radius
        anchors.bottomMargin: surface.radius
    }
}
