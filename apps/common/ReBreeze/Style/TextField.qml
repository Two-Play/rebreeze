/*
    ReBreeze.Style: KDE's desktop text field (context menu, password
    handling, touch support) with the shared ReBreeze frame (FieldFrame).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import org.kde.desktop as Desktop

Desktop.TextField {
    id: control
    leftPadding: 8
    rightPadding: 8
    background: FieldFrame { control: control }
}
