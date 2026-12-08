/*
    Makes a window take part in the see-through look (Mica, like Windows
    11): while the shared setting is on, the window shows the desktop
    wallpaper under itself, strongly blurred and tinted with the window
    colour; the windows behind never show through. Colour the window with
    Style.windowBackground and its surfaces with Style's glass tokens.

        ApplicationWindow { id: win; color: Style.windowBackground; WindowGlass { window: win } }

    Until KWin has told where the window is (see glass.h), and when the
    wallpaper is no plain picture, KWin blurs the desktop behind instead.

    Only the active window is see-through: an inactive one is solid.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects
import ReBreeze.Ui.Native as Native

Item {
    id: glass

    required property Window window
    // the part of the wallpaper under the window (for tests)
    readonly property bool mica: native.mica
    readonly property url wallpaper: native.wallpaper
    readonly property point offset: native.offset

    Native.WindowGlass { id: native; window: glass.window }

    // the window's own root, under everything the window shows
    parent: window ? (window.contentItem.parent || window.contentItem) : null
    Component.onCompleted: if (window) parent = window.contentItem.parent || window.contentItem
    anchors.fill: parent
    z: -1000
    visible: Style.glass
    clip: true

    // the whole screen's wallpaper, placed so that the window shows its
    // own part of it; a small picture (it is blurred anyway)
    Image {
        id: picture
        visible: false
        source: native.mica ? native.wallpaper : ""
        x: -native.offset.x
        y: -native.offset.y
        width: native.screenSize.width
        height: native.screenSize.height
        // smaller = softer (96 pixels at the default strength)
        sourceSize.width: Math.round(96 * Math.pow(8, 0.67 - Style.blurStrength))
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
    }
    MultiEffect {
        visible: native.mica
        source: picture
        x: picture.x
        y: picture.y
        width: picture.width
        height: picture.height
        autoPaddingEnabled: false
        blurEnabled: true
        blur: Math.min(1, Style.blurStrength * 1.5)
        blurMax: 48
        saturation: 0.15
    }
    // the window colour over it: calm, and text stays readable on any picture
    Rectangle {
        anchors.fill: parent
        visible: native.mica
        color: Style.alpha(Style.window, Style.micaTint)
    }
    // inactive: solid, under all the see-through surfaces
    Rectangle {
        anchors.fill: parent
        color: Style.window
        opacity: glass.window && glass.window.active ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2 } }
    }
}
