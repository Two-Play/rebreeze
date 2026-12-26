/*
    With several screens: which one the pointer is on (the greeter tells).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kscreenlocker as ScreenLocker

Item {
    id: part
    readonly property bool active: monitor.active
    ScreenLocker.ActiveScreenMonitor {
        id: monitor
        lockscreenState: ScreenLocker.LockscreenState
        window: part.Window.window
    }
}
