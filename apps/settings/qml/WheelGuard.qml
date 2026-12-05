/*
    Put inside a Slider: the mouse wheel scrolls the page instead of
    changing the value, unless the slider was clicked first (has focus).
    Scrolling down a page must never change a setting by accident.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

MouseArea {
    id: guard
    anchors.fill: parent
    z: 100
    acceptedButtons: Qt.NoButton
    onWheel: wheel => {
        if (parent.activeFocus) {
            wheel.accepted = false;   // the slider itself handles it
            return;
        }
        // find the page's Flickable and scroll it
        let f = parent;
        while (f && !(f.contentY !== undefined && f.contentHeight !== undefined && f.flick !== undefined)) f = f.parent;
        if (!f) return;
        const dy = wheel.pixelDelta.y !== 0 ? wheel.pixelDelta.y : wheel.angleDelta.y / 120 * 60;
        f.contentY = Math.max(0, Math.min(f.contentHeight - f.height, f.contentY - dy));
    }
}
