/*
    The user's default shell, as the system has it: the login shell of the
    passwd entry (getpwuid(getuid())->pw_shell), else $SHELL, else /bin/sh.
    A shell that is missing or cannot be run is passed over.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>

namespace Shell
{
// the rule itself, for the given passwd shell and $SHELL (tests)
QString pick(const QString &passwdShell, const QString &envShell);
// the default shell of the user running this program
QString login();
// true for the common shells (by the name of the program), false for any other program
bool isShell(const QString &program);
}
