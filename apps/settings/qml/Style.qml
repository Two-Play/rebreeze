/*
    Shared look: colours come from the active colour scheme, only the
    surfaces (cards, hover) are mixed on top of it.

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
    // content area: the "view" colour of the scheme (slightly darker)
    readonly property color content: Qt.darker(window, 1.28)
    readonly property color card: Qt.rgba(1, 1, 1, 0.035)
    readonly property color cardHover: Qt.rgba(1, 1, 1, 0.06)
    readonly property color cardPressed: Qt.rgba(1, 1, 1, 0.025)
    readonly property color cardBorder: Qt.rgba(1, 1, 1, 0.055)
    readonly property color navHover: Qt.rgba(1, 1, 1, 0.045)
    readonly property color navSelected: Qt.rgba(1, 1, 1, 0.075)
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
