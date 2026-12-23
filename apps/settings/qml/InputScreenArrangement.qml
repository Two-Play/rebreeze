/*
    The screens as boxes in their real arrangement, scaled down. A box can
    be dragged; when it is let go it snaps against the nearest edge of
    another screen (screens must touch, KWin allows no gaps) and moved()
    reports the new positions of all screens, shifted so the top left
    corner is 0,0. A click picks a screen.

    screens: [{name, label, x, y, width, height, current}] in logical pixels

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: view

    property var screens: []
    signal picked(string name)
    // {name: [x, y]} of every screen
    signal moved(var positions)

    implicitHeight: Kirigami.Units.gridUnit * 11

    readonly property rect bounds: {
        if (screens.length === 0) return Qt.rect(0, 0, 1, 1);
        let x1 = Infinity, y1 = Infinity, x2 = -Infinity, y2 = -Infinity;
        for (const s of screens) {
            x1 = Math.min(x1, s.x); y1 = Math.min(y1, s.y);
            x2 = Math.max(x2, s.x + s.width); y2 = Math.max(y2, s.y + s.height);
        }
        return Qt.rect(x1, y1, x2 - x1, y2 - y1);
    }
    // room around the screens so one can be dragged to any side
    readonly property real factor: Math.min((width - Kirigami.Units.gridUnit * 4) / bounds.width,
                                            (height - Kirigami.Units.gridUnit * 3) / bounds.height)
    readonly property real offsetX: (width - bounds.width * factor) / 2 - bounds.x * factor
    readonly property real offsetY: (height - bounds.height * factor) / 2 - bounds.y * factor

    // snaps the rectangle r (logical) to the closest edge of the others
    function snap(r, others) {
        let best = null;
        let bestDist = Infinity;
        for (const o of others) {
            // candidate positions: left, right, above, below the other one,
            // aligned to the nearer of its two edges
            const alignY = Math.abs(r.y - o.y) < Math.abs(r.y + r.height - (o.y + o.height)) ? o.y : o.y + o.height - r.height;
            const alignX = Math.abs(r.x - o.x) < Math.abs(r.x + r.width - (o.x + o.width)) ? o.x : o.x + o.width - r.width;
            const clampY = Math.max(o.y - r.height + 1, Math.min(o.y + o.height - 1, r.y));
            const clampX = Math.max(o.x - r.width + 1, Math.min(o.x + o.width - 1, r.x));
            const candidates = [
                [o.x - r.width, Math.abs(r.y - alignY) < r.height * 0.1 ? alignY : clampY],
                [o.x + o.width, Math.abs(r.y - alignY) < r.height * 0.1 ? alignY : clampY],
                [Math.abs(r.x - alignX) < r.width * 0.1 ? alignX : clampX, o.y - r.height],
                [Math.abs(r.x - alignX) < r.width * 0.1 ? alignX : clampX, o.y + o.height]
            ];
            for (const c of candidates) {
                // never overlap any screen
                const overlaps = others.some(q => c[0] < q.x + q.width && c[0] + r.width > q.x && c[1] < q.y + q.height && c[1] + r.height > q.y);
                if (overlaps) continue;
                const d = Math.hypot(c[0] - r.x, c[1] - r.y);
                if (d < bestDist) { bestDist = d; best = c; }
            }
        }
        return best || [r.x, r.y];
    }
    function drop(name, x, y) {
        const me = screens.find(s => s.name === name);
        const others = screens.filter(s => s.name !== name);
        const p = others.length > 0 ? snap({ x: x, y: y, width: me.width, height: me.height }, others) : [0, 0];
        const all = screens.map(s => s.name === name ? { name: s.name, x: Math.round(p[0]), y: Math.round(p[1]) } : { name: s.name, x: s.x, y: s.y });
        const minX = Math.min(...all.map(s => s.x));
        const minY = Math.min(...all.map(s => s.y));
        const out = {};
        for (const s of all) out[s.name] = [s.x - minX, s.y - minY];
        moved(out);
    }

    Rectangle {
        anchors.fill: parent
        radius: Style.radius
        color: Style.card
        border.color: Style.cardBorder
    }
    Repeater {
        model: view.screens
        delegate: Rectangle {
            id: box
            required property var modelData
            x: view.offsetX + modelData.x * view.factor
            y: view.offsetY + modelData.y * view.factor
            width: Math.max(8, modelData.width * view.factor - 2)
            height: Math.max(8, modelData.height * view.factor - 2)
            radius: Kirigami.Units.cornerRadius
            color: modelData.current ? Style.selected : Style.chip
            border.width: box.activeFocus ? 3 : modelData.current ? 2 : 1
            border.color: box.activeFocus || modelData.current ? Style.accent : Style.chipBorder
            z: drag.active ? 2 : 1
            Accessible.role: Accessible.Button
            Accessible.name: modelData.label
            // by keyboard: Tab to a screen, Enter picks it, the arrow keys put
            // it on that side (it snaps to the nearest edge like a drop)
            activeFocusOnTab: true
            Keys.onPressed: event => {
                const lx = (box.x - view.offsetX) / view.factor, ly = (box.y - view.offsetY) / view.factor;
                const far = 100000;
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) view.picked(box.modelData.name);
                else if (view.screens.length < 2) return;
                else if (event.key === Qt.Key_Left) view.drop(box.modelData.name, lx - far, ly);
                else if (event.key === Qt.Key_Right) view.drop(box.modelData.name, lx + far, ly);
                else if (event.key === Qt.Key_Up) view.drop(box.modelData.name, lx, ly - far);
                else if (event.key === Qt.Key_Down) view.drop(box.modelData.name, lx, ly + far);
                else return;
                event.accepted = true;
            }

            QQC2.Label {
                anchors.fill: parent
                anchors.margins: 4
                text: box.modelData.label
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                font: Kirigami.Theme.smallFont
            }
            DragHandler {
                id: drag
                enabled: view.screens.length > 1
                onActiveChanged: {
                    if (active) return;
                    view.drop(box.modelData.name, (box.x - view.offsetX) / view.factor, (box.y - view.offsetY) / view.factor);
                }
            }
            TapHandler { onTapped: view.picked(box.modelData.name) }
        }
    }
}
