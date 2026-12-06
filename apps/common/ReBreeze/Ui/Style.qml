/*
    The shared look of all ReBreeze apps. Colours come from the active
    colour scheme, only the surfaces (cards, hover, selection) are mixed
    on top of it – light on dark schemes, white cards on a soft grey
    ground on light schemes (like Windows 11 in both modes).

    Use these values instead of numbers or colours of your own, so every
    app looks the same; Kirigami.Units stays the source for spacing and
    icon sizes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami

QtObject {
    // ---- text and accent ---------------------------------------------------
    readonly property color window: Kirigami.Theme.backgroundColor
    readonly property color text: Kirigami.Theme.textColor
    readonly property color subText: Qt.rgba(text.r, text.g, text.b, 0.62)
    readonly property color accent: Kirigami.Theme.focusColor
    readonly property color negative: Kirigami.Theme.negativeTextColor
    readonly property color neutral: Kirigami.Theme.neutralTextColor
    readonly property color positive: Kirigami.Theme.positiveTextColor
    readonly property bool dark: window.hslLightness < 0.5

    // ---- surfaces ----------------------------------------------------------
    // content area: a bit darker than the window on dark schemes, a soft
    // grey on light ones so the white cards stand out
    readonly property color content: dark ? Qt.darker(window, 1.28) : Qt.tint(window, Qt.rgba(0, 0, 0, 0.025))
    readonly property color card: dark ? Qt.rgba(1, 1, 1, 0.035) : Qt.rgba(1, 1, 1, 0.72)
    readonly property color cardHover: dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.45)
    readonly property color cardPressed: dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(1, 1, 1, 0.3)
    readonly property color cardBorder: dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(0, 0, 0, 0.07)
    // input fields on a raised surface (address bar, search)
    readonly property color field: dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.85)
    readonly property color fieldBorder: dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.09)
    // a thin line between groups
    readonly property color separator: cardBorder
    // a quiet line or track (sliders, level meters, separators)
    readonly property color track: dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(0, 0, 0, 0.04)

    // ---- navigation and selection -----------------------------------------
    readonly property color navHover: dark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color navSelected: dark ? Qt.rgba(1, 1, 1, 0.075) : Qt.rgba(0, 0, 0, 0.06)
    // selected items in lists and grids (files, processes)
    readonly property color selected: alpha(accent, dark ? 0.26 : 0.18)
    readonly property color selectedHover: alpha(accent, dark ? 0.34 : 0.25)
    readonly property color selectedBorder: alpha(accent, dark ? 0.45 : 0.4)
    readonly property color dropTarget: alpha(accent, 0.4)
    // round badges behind an initial or an app icon
    readonly property color accentSoft: alpha(accent, 0.22)

    // ---- shapes, sizes, motion --------------------------------------------
    readonly property int radius: 6
    readonly property int radiusSmall: 3
    // the content surface next to the navigation
    readonly property int radiusLarge: radius * 2
    // the navigation on the left, the same in every app
    readonly property int sidebarWidth: Kirigami.Units.gridUnit * 15
    // the accent pill of the current navigation entry
    readonly property int pillWidth: 3
    readonly property real titleSize: Kirigami.Theme.defaultFont.pointSize * 1.9
    readonly property int navHeight: Math.round(Kirigami.Units.gridUnit * 2.1)
    readonly property int rowHeight: Math.round(Kirigami.Units.gridUnit * 1.6)
    readonly property int animDuration: Kirigami.Units.longDuration
    readonly property int fast: Kirigami.Units.shortDuration

    // a colour with another opacity
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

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
