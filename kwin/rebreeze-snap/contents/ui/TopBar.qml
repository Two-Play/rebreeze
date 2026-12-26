/*
    ReBreeze snap layouts: the bar with the layouts at the top edge while a
    window is dragged, and the frame that shows where the window would go.
    Both are windows of KWin that take no input: the pointer belongs to the
    move, main.qml tells the bar where it is.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore

Item {
    id: bar

    property var layouts: []
    // the usable area of the screen the pointer is on (global, logical pixels)
    property rect area
    property bool shown: false
    property int currentLayout: -1
    property int currentZone: -1
    // where the dragged window would go, global; empty: nowhere
    property rect target

    readonly property real margin: 8
    // the rectangle of the bar, global: the pointer keeps it open while inside
    readonly property rect geometry: Qt.rect(dialog.x, dialog.y, dialog.width, dialog.height)

    // the area under a global point, or null
    function hit(globalX, globalY) {
        if (!shown) {
            return null;
        }
        const p = grid.mapToGlobal(0, 0);
        return grid.hit(globalX - p.x, globalY - p.y);
    }

    PlasmaCore.Dialog {
        id: dialog
        title: "rebreeze-snap-bar"
        location: PlasmaCore.Types.Floating
        // as KWin's own window switcher: KWin does not place or manage it
        flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        outputOnly: true
        visible: bar.shown && bar.layouts.length > 0
        x: Math.round(bar.area.x + (bar.area.width - width) / 2)
        y: Math.round(bar.area.y + bar.margin)
        mainItem: Item {
            width: grid.implicitWidth + 2 * Kirigami.Units.smallSpacing
            height: grid.implicitHeight + 2 * Kirigami.Units.smallSpacing
            LayoutGrid {
                id: grid
                anchors.centerIn: parent
                layouts: bar.layouts
                columns: Math.max(1, bar.layouts.length)
                // the picture of a layout has the shape of the screen
                tileHeight: Math.round(tileWidth * Math.max(0.5, Math.min(1.5, bar.area.height / Math.max(1, bar.area.width))))
                currentLayout: bar.currentLayout
                currentZone: bar.currentZone
                interactive: false
            }
        }
    }

    PlasmaCore.Dialog {
        title: "rebreeze-snap-target"
        location: PlasmaCore.Types.Floating
        // as KWin's own window switcher: KWin does not place or manage it
        flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        outputOnly: true
        backgroundHints: PlasmaCore.Dialog.NoBackground
        visible: bar.shown && bar.target.width > 0
        x: bar.target.x
        y: bar.target.y
        mainItem: Item {
            width: Math.max(1, bar.target.width)
            height: Math.max(1, bar.target.height)
            Rectangle {
                anchors.fill: parent
                anchors.margins: 6
                radius: 10
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.22)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
        }
    }
}
