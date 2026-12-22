/*
    Which backups to keep: the newest of each of the last N hours, days,
    weeks and months (the same rules as restic's forget --keep-hourly …),
    and always the newest backup. One rule for both engines, so the app can
    show beforehand what a clean-up would remove.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QList>
#include <QSet>

namespace Backup
{
struct Policy {
    int hourly = 24;
    int daily = 7;
    int weekly = 4;
    int monthly = 12;
    bool keepsAll() const { return hourly <= 0 && daily <= 0 && weekly <= 0 && monthly <= 0; }
};

// the indexes (into times) of the backups the policy keeps
QSet<int> keep(const QList<QDateTime> &times, const Policy &policy);
}
