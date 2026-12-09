/*
    Readings for the performance tabs besides processor and memory:
    disks (/proc/diskstats), network (/proc/net/dev) and graphics cards
    (nvidia-smi for NVIDIA, sysfs for AMD), plus processor temperature and
    clock. Each device keeps the last minute for the graphs. All paths go
    through SysFs::path() (sysfs.h), so the tests can use a fake tree.

    The lists keep their order and length between updates, so QML can
    show them with a Repeater over the count without rebuilding items.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QVariantList>

class QProcess;

class Hardware : public QObject
{
    Q_OBJECT
    // [{id, name, model, kind ("ssd", "hdd", "nvme", "usb"), size, mounts,
    //   active, read, write, activeHistory, readHistory, writeHistory,
    //   system (holds "/"), used, free, mountedSize (bytes of the mounted
    //   partitions, -1: none mounted),
    //   partitions: [{name, size, mount, fs, used, free (-1: not mounted)}]}]
    Q_PROPERTY(QVariantList disks READ disks NOTIFY updated)
    // [{id, name, kind ("ethernet", "wifi", "vpn"), address, speed,
    //   send, receive, sendHistory, receiveHistory}]
    Q_PROPERTY(QVariantList networks READ networks NOTIFY updated)
    // [{id, name, vendor, usage (-1: unknown), memUsed, memTotal, temperature,
    //   power, sharedUsed, sharedTotal (-1: unknown), driver, driverVersion
    //   ("" for drivers in the kernel), kernel, usageHistory, memHistory}]
    Q_PROPERTY(QVariantList gpus READ gpus NOTIFY updated)
    Q_PROPERTY(double cpuTemperature READ cpuTemperature NOTIFY updated)
    Q_PROPERTY(double cpuClock READ cpuClock NOTIFY updated)
public:
    explicit Hardware(int historyLength, QObject *parent = nullptr);

    QVariantList disks() const { return m_disks; }
    QVariantList networks() const { return m_networks; }
    QVariantList gpus() const { return m_gpus; }
    double cpuTemperature() const { return m_cpuTemp; }
    double cpuClock() const { return m_cpuClock; }

    void sample();

    // 12.3 MB/s style rate
    Q_INVOKABLE QString formatRate(double bytesPerSecond) const;
    Q_INVOKABLE QString formatBits(double bytesPerSecond) const;

Q_SIGNALS:
    void updated();

private:
    struct Counter {
        quint64 a = 0, b = 0, c = 0;
    };
    void sampleDisks(double seconds);
    void sampleNetworks(double seconds);
    void sampleGpus();
    void sampleCpu();
    void readNvidia();
    QVariantList push(const QVariantMap &old, const QString &key, double value) const;
    static QVariantMap byId(const QVariantList &list, const QString &id);

    int m_length;
    QElapsedTimer m_clock;
    QHash<QString, Counter> m_last;
    QVariantList m_disks, m_networks, m_gpus;
    double m_cpuTemp = -1;
    double m_cpuClock = 0;
    QString m_cpuTempPath;
    QProcess *m_nvidia = nullptr;
    QVariantList m_nvidiaGpus;
    bool m_hasNvidia = false;
};
