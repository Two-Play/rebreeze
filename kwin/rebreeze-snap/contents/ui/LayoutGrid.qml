/*
    ReBreeze snap layouts: the small pictures of the layouts. Used in the
    flyout (with the mouse and the keyboard) and in the bar at the top edge
    (display only: while a window is dragged the pointer belongs to the
    move, so the bar is told where the pointer is and asks hit()).

    All sizes are logical pixels and follow from tileWidth, tileHeight and
    spacing alone; the test computes the same places (kwin/tests/windows).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: grid

    property var layouts: []
    property int columns: 3
    property real tileWidth: 88
    property real tileHeight: 56
    property real spacing: 10
    // the area that is chosen with the keyboard or under the pointer
    property int currentLayout: -1
    property int currentZone: -1
    // the keyboard is in use: show the focus ring
    property bool keyboardFocus: false
    // the mouse works here (not in the bar: see above)
    property bool interactive: true

    signal chosen(int layout, int zone)
    signal hovered(int layout, int zone)

    readonly property int rows: Math.ceil(layouts.length / Math.max(1, columns))
    implicitWidth: columns * tileWidth + (columns - 1) * spacing
    implicitHeight: rows * tileHeight + Math.max(0, rows - 1) * spacing

    // the rectangle of an area, in the coordinates of this item
    function zoneRect(layout, zone) {
        const z = layouts[layout].zones[zone];
        const tx = (layout % columns) * (tileWidth + spacing);
        const ty = Math.floor(layout / columns) * (tileHeight + spacing);
        const gap = 3;
        const left = Math.round(tx + z.x * tileWidth) + (z.x > 0.001 ? gap / 2 : 0);
        const top = Math.round(ty + z.y * tileHeight) + (z.y > 0.001 ? gap / 2 : 0);
        const right = Math.round(tx + (z.x + z.w) * tileWidth) - (z.x + z.w < 0.999 ? gap / 2 : 0);
        const bottom = Math.round(ty + (z.y + z.h) * tileHeight) - (z.y + z.h < 0.999 ? gap / 2 : 0);
        return Qt.rect(left, top, right - left, bottom - top);
    }

    // the area at a point of this item, or null
    function hit(x, y) {
        for (let l = 0; l < layouts.length; ++l) {
            const tx = (l % columns) * (tileWidth + spacing);
            const ty = Math.floor(l / columns) * (tileHeight + spacing);
            if (x < tx || y < ty || x >= tx + tileWidth || y >= ty + tileHeight) {
                continue;
            }
            const fx = (x - tx) / tileWidth, fy = (y - ty) / tileHeight;
            const zones = layouts[l].zones;
            for (let z = 0; z < zones.length; ++z) {
                if (fx >= zones[z].x && fx < zones[z].x + zones[z].w && fy >= zones[z].y && fy < zones[z].y + zones[z].h) {
                    return { layout: l, zone: z };
                }
            }
        }
        return null;
    }

    Repeater {
        model: grid.layouts.length
        Item {
            id: tile
            required property int index
            Repeater {
                model: grid.layouts[tile.index].zones.length
                Rectangle {
                    required property int index
                    readonly property rect r: grid.zoneRect(tile.index, index)
                    readonly property bool current: grid.currentLayout === tile.index && grid.currentZone === index
                    readonly property bool sameLayout: grid.currentLayout === tile.index
                    x: r.x
                    y: r.y
                    width: r.width
                    height: r.height
                    radius: 4
                    color: current ? Kirigami.Theme.highlightColor
                         : Qt.alpha(Kirigami.Theme.textColor, sameLayout ? 0.22 : 0.12)
                    border.width: 1
                    border.color: current ? Kirigami.Theme.highlightColor
                                : Qt.alpha(Kirigami.Theme.textColor, sameLayout ? 0.55 : 0.38)
                    // the focus ring: outside the area, so it shows on the accent fill too
                    Rectangle {
                        visible: parent.current && grid.keyboardFocus
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: parent.radius + 3
                        color: "transparent"
                        border.width: 2
                        border.color: Kirigami.Theme.textColor
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: i18nd("rebreeze-windows", "Layout %1, area %2", tile.index + 1, index + 1)
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: grid.interactive
        hoverEnabled: grid.interactive
        onPositionChanged: (mouse) => {
            const h = grid.hit(mouse.x, mouse.y);
            if (h) {
                grid.hovered(h.layout, h.zone);
            }
        }
        onClicked: (mouse) => {
            const h = grid.hit(mouse.x, mouse.y);
            if (h) {
                grid.chosen(h.layout, h.zone);
            }
        }
    }
}
