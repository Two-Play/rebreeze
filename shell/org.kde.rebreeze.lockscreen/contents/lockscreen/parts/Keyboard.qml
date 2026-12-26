/*
    The keyboard layouts of the session and the switch to the next one.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.plasma.workspace.keyboardlayout

QtObject {
    readonly property int count: layout.layoutsList.length
    readonly property var current: count > 0 && layout.layout < count ? layout.layoutsList[layout.layout] : null
    readonly property string longName: current ? (current.longName || current.shortName || "") : ""
    readonly property string shortName: current ? (current.displayName || current.shortName || "") : ""
    function next() { layout.switchToNextLayout(); }

    property KeyboardLayout layout: KeyboardLayout {}
}
