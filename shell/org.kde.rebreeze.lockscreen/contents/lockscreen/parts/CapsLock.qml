/*
    Whether Caps Lock is on.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

QtObject {
    readonly property bool on: state.locked
    property KeyboardIndicator.KeyState state: KeyboardIndicator.KeyState {
        key: Qt.Key_CapsLock
    }
}
