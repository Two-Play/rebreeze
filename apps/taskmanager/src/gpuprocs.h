/*
    How much of the graphics card every process uses, like the GPU column
    of the Windows task manager. Two sources, depending on the driver:

    - DRM fdinfo (amdgpu, i915, xe, nouveau, msm, panfrost, v3d, …): every
      open render node of a process has /proc/<pid>/fdinfo/<fd> with
      "drm-client-id", "drm-pdev" and busy counters per engine, either
      "drm-engine-<name>: <ns> ns" (with "drm-engine-capacity-<name>" when
      several engines share a name) or "drm-cycles-<name>" with
      "drm-total-cycles-<name>" (xe). The share is the counter's growth
      over the wall time between two readings. A client (drm-client-id)
      that several fds or processes share is counted once.
    - nvidia-smi pmon for NVIDIA's driver (also its open kernel modules),
      which does not fill in drm-engine counters. It runs on its own in
      the background, never more often than the update speed and less
      often when it is slow; its answer stays valid for a few updates.

    Like Windows, a process shows its busiest engine (3D, video decode,
    copy, …), not the sum of all engines – the sum would read 300 % for a
    video that keeps three engines a little busy. With several cards the
    busiest card counts.

    Not measurable (−1, "–" in the list): processes of other users and
    processes whose files cannot be read (e.g. KWin, which has extra
    capabilities), the first reading of a new client, and everything when
    nvidia-smi is missing or does not answer.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "procscan.h"

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QSet>

class QProcess;

class GpuProcesses : public QObject
{
    Q_OBJECT
public:
    explicit GpuProcesses(QObject *parent = nullptr);

    // fills in Proc::gpu; intervalMs: the update speed (for nvidia-smi)
    void update(QList<Proc> &procs, int intervalMs);
    // any source could measure something (else the column shows only "–")
    bool available() const { return m_fdinfoDrivers || m_nvidia; }

    // ---- parsing (public for the tests) -------------------------------------
    struct FdInfo {
        QString pdev;
        QString clientId; // empty: not a DRM client with statistics
        QHash<QString, quint64> engineNs;
        QHash<QString, int> capacity;
        QHash<QString, quint64> cycles, totalCycles;
        bool hasCounters() const { return !engineNs.isEmpty() || !cycles.isEmpty(); }
    };
    static FdInfo parseFdInfo(const QByteArray &text);
    // busy share of every engine between two readings of one client, 0–1
    static QHash<QString, double> engineShares(const FdInfo &before, const FdInfo &after, double wallNs);
    // pid → busiest engine in percent; ok: the output was understood
    static QHash<int, double> parsePmon(const QByteArray &text, bool *ok);

private:
    struct Client {
        FdInfo info;
        qint64 time = 0; // ns, monotonic
    };
    struct Fds {
        quint64 start = 0;
        QList<int> fds; // open DRM fds
        int age = 0;    // updates since the fd folder was last listed
        bool readable = true;
    };
    // usage of one process from fdinfo, -1: not measurable
    double fromFdinfo(const Proc &p, QHash<QString, Client> &clients, QSet<QString> &seen, bool &sawCounters);
    void startNvidia(int intervalMs);
    qint64 nvidiaGap(int intervalMs) const;
    void readNvidia();

    bool m_fdinfoDrivers = false; // a card whose driver fills in fdinfo
    bool m_fdinfoWorks = false;   // fdinfo had counters last time
    QHash<int, Fds> m_fds;
    QHash<QString, Client> m_clients; // "pid/pdev/client" → last reading
    QElapsedTimer m_clock;

    QProcess *m_nvidia = nullptr;
    QElapsedTimer m_nvidiaStarted, m_nvidiaAnswered;
    qint64 m_nvidiaDuration = 0;
    bool m_nvidiaOk = false;
    QHash<int, double> m_nvidiaUsage;
};
