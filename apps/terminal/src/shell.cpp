/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "shell.h"

#include <QFileInfo>
#include <QStringList>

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

bool isShell(const QString &program)
{
    static const QStringList shells{u"sh"_s, u"bash"_s, u"zsh"_s, u"fish"_s, u"dash"_s, u"ksh"_s, u"tcsh"_s, u"csh"_s, u"nu"_s, u"elvish"_s, u"xonsh"_s};
    return shells.contains(QFileInfo(program).fileName());
}

QString login()
{
    QString passwdShell;
    if (const passwd *pw = ::getpwuid(::getuid()); pw && pw->pw_shell) passwdShell = QString::fromLocal8Bit(pw->pw_shell);
    return pick(passwdShell, qEnvironmentVariable("SHELL"));
}
}
