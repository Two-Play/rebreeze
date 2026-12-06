/*
    The media playback in its own box, floating just above the quick settings
    (below them when the panel is at the top), like in Windows 11. It opens and
    closes with the quick settings and does not take the focus, so clicking it
    does not close them.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmaCore.Dialog {
    id: flyout

    // the quick settings popup window this box sits next to
    property var anchorWindow: null
    readonly property int gap: Kirigami.Units.largeSpacing
    readonly property bool above: Plasmoid.location !== PlasmaCore.Types.TopEdge

    type: PlasmaCore.Dialog.Notification
    flags: Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    location: PlasmaCore.Types.Floating
    hideOnWindowDeactivate: false
    visible: root.expanded && root.media !== null && root.media.available
             && anchorWindow !== null && anchorWindow.visible

    x: anchorWindow ? anchorWindow.x + (anchorWindow.width - width) / 2 : 0
    y: !anchorWindow ? 0 : above ? anchorWindow.y - height - gap
                                 : anchorWindow.y + anchorWindow.height + gap

    mainItem: MediaCard {
        width: flyout.anchorWindow ? flyout.anchorWindow.width - flyout.margins.left - flyout.margins.right
                                   : implicitWidth
        height: implicitHeight
    }
}
