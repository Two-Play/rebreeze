/*
    The readings of the GPU column: DRM fdinfo of the common drivers and
    the output of nvidia-smi pmon.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "gpuprocs.h"

#include <QTest>

class GpuProcsTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void amdgpu()
    {
        const QByteArray a = "pos:\t0\nflags:\t02100002\ndrm-driver:\tamdgpu\ndrm-client-id:\t42\ndrm-pdev:\t0000:03:00.0\n"
                             "drm-memory-vram:\t1024 KiB\ndrm-engine-gfx:\t1000000000 ns\ndrm-engine-dec:\t0 ns\n";
        const QByteArray b = "drm-driver:\tamdgpu\ndrm-client-id:\t42\ndrm-pdev:\t0000:03:00.0\n"
                             "drm-engine-gfx:\t1500000000 ns\ndrm-engine-dec:\t100000000 ns\n";
        const auto before = GpuProcesses::parseFdInfo(a);
        const auto after = GpuProcesses::parseFdInfo(b);
        QCOMPARE(before.clientId, QStringLiteral("42"));
        QCOMPARE(before.pdev, QStringLiteral("0000:03:00.0"));
        QVERIFY(before.hasCounters());
        // one second: gfx busy half of it, video decode a tenth
        const auto shares = GpuProcesses::engineShares(before, after, 1e9);
        QCOMPARE(shares.value(QStringLiteral("gfx")), 0.5);
        QCOMPARE(shares.value(QStringLiteral("dec")), 0.1);
    }

    void i915Capacity()
    {
        // two video engines share the name: busy time counts for both
        const auto before = GpuProcesses::parseFdInfo("drm-client-id: 7\ndrm-engine-video: 0 ns\ndrm-engine-capacity-video: 2\n");
        const auto after = GpuProcesses::parseFdInfo("drm-client-id: 7\ndrm-engine-video: 1000000000 ns\ndrm-engine-capacity-video: 2\n");
        QCOMPARE(GpuProcesses::engineShares(before, after, 1e9).value(QStringLiteral("video")), 0.5);
    }

    void xeCycles()
    {
        const auto before = GpuProcesses::parseFdInfo("drm-client-id: 3\ndrm-cycles-rcs: 100\ndrm-total-cycles-rcs: 1000\n");
        const auto after = GpuProcesses::parseFdInfo("drm-client-id: 3\ndrm-cycles-rcs: 350\ndrm-total-cycles-rcs: 2000\n");
        QVERIFY(after.hasCounters());
        QCOMPARE(GpuProcesses::engineShares(before, after, 1e9).value(QStringLiteral("rcs")), 0.25);
    }

    void noCounters()
    {
        // a render node of a driver without statistics
        const auto info = GpuProcesses::parseFdInfo("pos:\t0\nflags:\t0100002\nmnt_id:\t41\n");
        QVERIFY(info.clientId.isEmpty());
        QVERIFY(!info.hasCounters());
    }

    void counterReset()
    {
        const auto before = GpuProcesses::parseFdInfo("drm-client-id: 1\ndrm-engine-gfx: 500 ns\n");
        const auto after = GpuProcesses::parseFdInfo("drm-client-id: 1\ndrm-engine-gfx: 100 ns\n");
        QVERIFY(!GpuProcesses::engineShares(before, after, 1e9).contains(QStringLiteral("gfx")));
    }

    void pmon()
    {
        const QByteArray out = "# gpu         pid   type     sm    mem    enc    dec    jpg    ofa    command \n"
                               "# Idx           #    C/G      %      %      %      %      %      %    name \n"
                               "    0    1327701   C+G      5      1      -      -      -      -    kwin_wayland   \n"
                               "    0    1545841   C+G      -      -      -     12      -      -    .var           \n"
                               "    0    1656776     G      -      -      -      -      -      -    plasmashell    \n"
                               "    1    1327701   C+G     30     70      -      -      -      -    kwin_wayland   \n";
        bool ok = false;
        const QHash<int, double> usage = GpuProcesses::parsePmon(out, &ok);
        QVERIFY(ok);
        QCOMPARE(usage.size(), 3);
        // the busiest card, not the memory bandwidth column
        QCOMPARE(usage.value(1327701), 30.0);
        // video decode is the busiest engine
        QCOMPARE(usage.value(1545841), 12.0);
        // listed, but idle
        QCOMPARE(usage.value(1656776, -1), 0.0);
    }

    void pmonOldColumns()
    {
        bool ok = false;
        const auto usage = GpuProcesses::parsePmon("# gpu pid type sm mem enc dec command\n# Idx # C/G % % % % name\n 0 99 G 7 1 - - Xorg\n", &ok);
        QVERIFY(ok);
        QCOMPARE(usage.value(99), 7.0);
    }

    void pmonError()
    {
        bool ok = true;
        QVERIFY(GpuProcesses::parsePmon("Failed to initialize NVML: Driver/library version mismatch\n", &ok).isEmpty());
        QVERIFY(!ok);
    }
};

QTEST_GUILESS_MAIN(GpuProcsTest)
#include "gpuprocstest.moc"
