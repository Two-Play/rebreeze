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
    // a PinnedHeader in the corner rounds itself like the surface
    readonly property bool isContentSurface: true

    Layout.fillWidth: true
    Layout.fillHeight: true
    // solid, or see-through with glass on
    color: Style.surfaceBackground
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
