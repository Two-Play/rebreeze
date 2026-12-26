/*
    ReBreeze.Style: KDE's desktop SpinBox, but the mouse wheel does not
    change the value (scrolling a page must never change a setting by
    accident); set wheelEnabled: true to get it back.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import org.kde.desktop as Desktop

Desktop.SpinBox {
    wheelEnabled: false
}
