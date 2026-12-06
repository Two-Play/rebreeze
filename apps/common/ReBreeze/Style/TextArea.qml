/*
    ReBreeze.Style: KDE's desktop text area with the shared ReBreeze frame
    (FieldFrame). Areas that should look like text set background: null.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import org.kde.desktop as Desktop

Desktop.TextArea {
    id: control
    leftPadding: 8
    rightPadding: 8
    background: FieldFrame { control: control }
}
