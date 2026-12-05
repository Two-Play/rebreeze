/*
    Shared look: colours come from the active colour scheme, only the
    surfaces (cards, hover) are mixed on top of it – light on dark
    schemes, white cards on a soft grey ground on light schemes (like
    Windows 11 in both modes).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami

QtObject {
    readonly property color window: Kirigami.Theme.backgroundColor
    readonly property color text: Kirigami.Theme.textColor
    readonly property color subText: Qt.rgba(text.r, text.g, text.b, 0.62)
    readonly property color accent: Kirigami.Theme.focusColor
    readonly property bool dark: window.hslLightness < 0.5
    // content area: a bit darker than the window on dark schemes, a soft
    // grey on light ones so the white cards stand out
    readonly property color content: dark ? Qt.darker(window, 1.28) : Qt.tint(window, Qt.rgba(0, 0, 0, 0.025))
    readonly property color card: dark ? Qt.rgba(1, 1, 1, 0.035) : Qt.rgba(1, 1, 1, 0.72)
    readonly property color cardHover: dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.45)
    readonly property color cardPressed: dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(1, 1, 1, 0.3)
    readonly property color cardBorder: dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(0, 0, 0, 0.07)
    readonly property color navHover: dark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color navSelected: dark ? Qt.rgba(1, 1, 1, 0.075) : Qt.rgba(0, 0, 0, 0.06)
    // a quiet line or track (sliders, level meters, separators)
    readonly property color track: dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(0, 0, 0, 0.04)
    readonly property int radius: 6
    readonly property int animDuration: Kirigami.Units.longDuration

    // calm, single-colour symbols for the navigation (instead of the
    // colourful category icons)
    function navIcon(id) {
        const map = {
            "input-devices": "input-mouse",
            "hardware": "drive-removable-media",
            "network": "network-wireless",
            "appearance": "draw-brush",
            "applications": "window",
            "workspace": "user-desktop",
            "personalization": "user",
            "security-privacy": "object-locked",
            "regionalsettings": "globe",
            "system-administration": "configure",
            "search": "search"
        };
        return map[id] || "configure";
    }
}
