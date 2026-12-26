/*
    Reads the running processes, the processor load and the memory from
    /proc. Shared by the window (process list, graphs) and the RAM watcher
    that runs without a window.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QList>
#include <QString>

struct Proc {
    int pid = 0;
    int ppid = 0;
    uint uid = 0;
    QString name;      // program name (argv[0] or comm)
    QString command;   // full command line
    QString unit;      // systemd unit the process runs in ("app-…", "foo.service")
    QString appId;     // desktop id of the app it belongs to, or ""
    double cpu = 0;    // share of the whole processor, 0–100
    qint64 memory = 0; // private memory in bytes (RssAnon)
    int threads = 0;
    // the state letter of /proc/<pid>/stat: 'R' running, 'S' sleeping,
    // 'T' stopped by a signal (paused), 'Z' zombie, …
    char state = 0;
    int nice = 0;   // -20 … 19
    int policy = 0; // SCHED_OTHER, SCHED_BATCH, SCHED_IDLE, …
    quint64 start = 0; // start time in clock ticks after boot (tells a reused pid apart)
    // disk: bytes per second read from and written to storage since the
    // previous scan (/proc/<pid>/io read_bytes + write_bytes); -1 when not
    // known (another user's process, or the first reading of a process)
    double disk = -1;
    // graphics card: share of the busiest engine, 0–100; -1 when not
    // known. Filled in by GpuProcesses, not by the scanner.
    double gpu = -1;
};

struct MemInfo {
    qint64 total = 0;
    qint64 available = 0;
    qint64 swapTotal = 0;
    qint64 swapFree = 0;
    qint64 cached = 0;
    qint64 used() const { return total - available; }
    double percent() const { return total > 0 ? 100.0 * double(used()) / double(total) : 0; }
};

MemInfo readMemInfo();

// the app (desktop id) of a systemd unit name, e.g.
// "app-flatpak-org.mozilla.firefox-1234.scope" → "org.mozilla.firefox",
// "app-org.kde.dolphin@6b47….service" → "org.kde.dolphin"; "" otherwise
QString appIdFromUnit(const QString &unit);

class ProcScanner
{
public:
    ProcScanner();
    // reads all processes; the CPU shares are since the previous call
    QList<Proc> scan();
    // also read the disk rates of the processes (the window; the watcher
    // does not need them)
    void setDiskRates(bool on) { m_diskRates = on; }
    // load of the whole processor since the previous call, 0–100, and per core
    double cpuTotal() const { return m_cpuTotal; }
    QList<double> cpuCores() const { return m_cpuCores; }
    int cores() const { return m_cores; }

private:
    struct Prev {
        quint64 ticks = 0;
        quint64 start = 0;
        qint64 io = -1; // read_bytes + write_bytes, -1: not readable
    };
    QHash<int, Prev> m_prev;
    QList<quint64> m_lastTotal, m_lastIdle;
    quint64 m_lastAll = 0;
    double m_cpuTotal = 0;
    QList<double> m_cpuCores;
    int m_cores = 1;
    bool m_diskRates = false;
    QElapsedTimer m_clock;
    QHash<QString, QString> m_unitCache; // cgroup line → unit
    void readCpu(quint64 &allDelta);
};
