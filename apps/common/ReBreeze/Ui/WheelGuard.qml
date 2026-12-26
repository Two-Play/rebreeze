/*
    Put inside a Slider: the mouse wheel scrolls the page instead of
    changing the value, unless the slider was clicked first (has focus).
    Scrolling down a page must never change a setting by accident.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Item {
    id: guard
    visible: false
    // the control ignores the wheel without focus, so the event goes on to
    // the page's Flickable (all directions, its own speed)
    Binding {
        target: guard.parent
        property: "wheelEnabled"
        value: guard.parent ? guard.parent.activeFocus : false
    }
}
