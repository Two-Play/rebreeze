/*
    Whether the program runs from an installation (below /usr/ or in
    ~/.local/bin) and not from a build folder: only then it registers the
    global shortcut and starts the watcher.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>

inline bool runsInstalled(const QString &appDir, const QString &home)
{
    using namespace Qt::StringLiterals;
    return appDir.startsWith(u"/usr/"_s) || appDir == home + u"/.local/bin"_s;
}
