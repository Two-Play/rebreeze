/*
    Small things the whole backup app shares: the clock (a test clock in
    the tests), test mode, where the app keeps its state, and sizes and
    paths in words.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QString>
#include <QStringList>

namespace Backup
{
// REBREEZE_BACKUP_TEST is set (only a test build knows it, testhooks.h):
// no real snapper, no polkit, no real drives,
// no real power or network state; the clock is a test clock
bool testMode();

// the wall clock; in test mode it starts at REBREEZE_BACKUP_NOW (ISO, local
// time) and only moves through setNow / advance
QDateTime now();
void setNow(const QDateTime &t);
void advance(qint64 seconds);

// $XDG_STATE_HOME/rebreeze-backup (created)
QString stateDir();
// $XDG_CACHE_HOME/rebreeze-backup (created)
QString cacheDir();

// "~/Documents" for a path below the home folder
QString prettyPath(const QString &path);
// "~/x" and "$HOME/x" to absolute paths
QString expandPath(const QString &path);
// a program by name: in a test build the env override
// (REBREEZE_BACKUP_<NAME>), else PATH (and ~/.local/bin, ~/bin)
QString findProgram(const QString &name);
// the name of this computer, as backups are tagged with it
QString hostName();
}
