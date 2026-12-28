/*
    The two global shortcuts, through KGlobalAccel's D-Bus interface:
    "rebreeze-clipboard --shortcuts enable|disable|status".

    enable   gives Meta+V and Meta+. to this program's desktop file
             (org.kde.rebreeze.clipboard.desktop: its start, and its action
             "emoji"). Whoever held them before (Klipper's popup, Plasma's
             emoji selector) is written to the backup file first and loses
             only that one key.
    disable  takes them away from this program and gives every key in the
             backup back to its former owner, unless something else took it
             in the meantime.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>

namespace Shortcuts
{
// the exit code; backup: the file that remembers the former owners
int run(const QString &verb, const QString &backup);
}
