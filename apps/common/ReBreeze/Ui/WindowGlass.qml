/*
    Makes a window take part in the see-through look: KWin blurs the
    desktop behind it while the shared setting is on. Colour the window
    with Style.windowBackground and its surfaces with Style's glass tokens.

        ApplicationWindow { id: win; color: Style.windowBackground; WindowGlass { window: win } }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import ReBreeze.Ui.Native as Native

Native.WindowGlass {}
