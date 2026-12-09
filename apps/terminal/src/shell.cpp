/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "shell.h"

#include <QFileInfo>

#include <pwd.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace Shell
{
static bool usable(const QString &path)
{
    if (path.isEmpty() || !path.startsWith(u'/')) return false;
    const QFileInfo info(path);
    return info.isFile() && info.isExecutable();
}

QString pick(const QString &passwdShell, const QString &envShell)
{
    if (usable(passwdShell)) return passwdShell;
    if (usable(envShell)) return envShell;
    return u"/bin/sh"_s;
}

QString login()
{
    QString passwdShell;
    if (const passwd *pw = ::getpwuid(::getuid()); pw && pw->pw_shell) passwdShell = QString::fromLocal8Bit(pw->pw_shell);
    return pick(passwdShell, qEnvironmentVariable("SHELL"));
}
}
