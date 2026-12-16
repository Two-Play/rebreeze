/*
    Everything /proc tells about one process, for the details dialog of the
    process list, and its priority (nice, scheduling policy, I/O class).

    Fields that may not be read (another user's process: its executable,
    working folder, open files, disk use, environment) stay empty; the
    dialog shows "Not available" for them.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>
#include <QVariantMap>

namespace ProcDetails
{
// scheduling policies (sched.h) and I/O classes (linux/ioprio.h)
enum IoClass { IoNone = 0, IoRealtime = 1, IoBestEffort = 2, IoIdle = 3 };

struct Priority {
    bool valid = false;
    int nice = 0;
    int policy = 0;     // SCHED_OTHER, SCHED_BATCH, SCHED_IDLE, SCHED_FIFO, SCHED_RR
    int ioClass = -1;   // IoClass, -1: not readable
    int ioLevel = 4;    // 0 (highest) – 7, best effort and realtime
};

// nice, policy and I/O priority of a process (its main thread)
Priority priority(int pid);
// the threads of a process (/proc/<pid>/task), at least the pid itself
QList<int> threads(int pid);
// the I/O class of a nice value when none was set: best effort, (nice + 20) / 5
int ioLevelOf(int nice);

// "Normal", "Idle (batch)"… for the priority column
QString priorityText(int nice, int policy);
QString policyName(int policy);
QString ioText(int ioClass, int ioLevel);

// the dialog: { pid, ppid, name, command, exe, cwd, sections: [ { title, rows: [ { id, label, value, available } ] } ] }
QVariantMap read(int pid);
// the environment, one "NAME=value" per line; "" when it may not be read
QString environment(int pid);
}
