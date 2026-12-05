/*
    Reads the running processes, the processor load and the memory from
    /proc. Shared by the window (process list, graphs) and the RAM watcher
    that runs without a window.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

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
    // load of the whole processor since the previous call, 0–100, and per core
    double cpuTotal() const { return m_cpuTotal; }
    QList<double> cpuCores() const { return m_cpuCores; }
    int cores() const { return m_cores; }

private:
    struct Prev {
        quint64 ticks = 0;
        quint64 start = 0;
    };
    QHash<int, Prev> m_prev;
    QList<quint64> m_lastTotal, m_lastIdle;
    quint64 m_lastAll = 0;
    double m_cpuTotal = 0;
    QList<double> m_cpuCores;
    int m_cores = 1;
    QHash<QString, QString> m_unitCache; // cgroup line → unit
    void readCpu(quint64 &allDelta);
};
