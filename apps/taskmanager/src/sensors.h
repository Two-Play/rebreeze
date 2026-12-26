/*
    Readings for the performance tabs that come from the kernel's sensor
    and device files, all read as a normal user and through SysFs::path()
    (so the tests can use a fake tree):

    - batteries:    /sys/class/power_supply/* of type "Battery" (laptops;
                    the batteries of mice and headsets are left out). The
                    same files UPower reads.
    - temperatures: /sys/class/hwmon (coretemp, k10temp, amdgpu, nvme,
                    drivetemp, …) and /sys/class/thermal, in groups:
                    processor, every graphics card, every drive, others.
    - fans:         fan*_input of every hwmon chip.
    - npus:         /sys/class/accel (Intel NPU "intel_vpu", AMD XDNA);
                    the usage only where the driver reports a busy time.
    - cpuInfo, memoryInfo: facts that do not change (caches, sockets,
                    memory slots, speed, …); what only root may read
                    (dmidecode) is left out, the value is then "".

    Every reading copes with missing files: a value it cannot read is -1
    (numbers) or "" (text), a device it cannot find is not in its list.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QVariantList>
#include <QVariantMap>

class Sensors : public QObject
{
    Q_OBJECT
    // [{id, name, vendor, model, technology, percent, state ("charging",
    //   "discharging", "full", "not-charging", "unknown"), power (W, -1),
    //   timeLeft (s, -1), energyNow, energyFull, energyDesign (Wh, -1),
    //   health (%, -1), cycles (-1), voltage (V, -1),
    //   percentHistory, powerHistory}]
    Q_PROPERTY(QVariantList batteries READ batteries NOTIFY updated)
    // [{id, kind ("cpu", "gpu", "disk", "other"), name, value (°C, the
    //   main sensor), value2 (hottest core, -1), high, critical,
    //   sensors: [{label, value}], history, history2}]
    Q_PROPERTY(QVariantList temperatures READ temperatures NOTIFY updated)
    // [{id, name, chip, rpm, history}]
    Q_PROPERTY(QVariantList fans READ fans NOTIFY updated)
    // [{id, name, driver, vendor, usage (%, -1), frequency (MHz, -1),
    //   maxFrequency (MHz, -1), memory (bytes, -1), usageHistory}]
    Q_PROPERTY(QVariantList npus READ npus NOTIFY updated)
    // {model, baseSpeed, maxSpeed (GHz, -1), sockets, cores, logical (-1
    //  when unknown), l1, l2, l3 (bytes, -1), virtualization ("vt-x",
    //  "amd-v", "none", ""), virtualMachine (bool)}
    Q_PROPERTY(QVariantMap cpuInfo READ cpuInfo CONSTANT)
    // {installed, reserved (bytes, -1), speed (MT/s, -1), slotsUsed,
    //  slotsTotal (-1), formFactor, type ("" when unknown)}
    Q_PROPERTY(QVariantMap memoryInfo READ memoryInfo CONSTANT)
public:
    explicit Sensors(int historyLength, QObject *parent = nullptr);

    QVariantList batteries() const { return m_batteries; }
    QVariantList temperatures() const { return m_temperatures; }
    QVariantList fans() const { return m_fans; }
    QVariantList npus() const { return m_npus; }
    QVariantMap cpuInfo() const { return m_cpuInfo; }
    QVariantMap memoryInfo() const { return m_memoryInfo; }

    // gpus: Hardware::gpus(), for the temperatures that only nvidia-smi knows
    void sample(const QVariantList &gpus);

    static QVariantMap readCpuInfo();
    static QVariantMap readMemoryInfo();

Q_SIGNALS:
    void updated();

private:
    void sampleBatteries();
    void sampleTemperatures(const QVariantList &gpus);
    void sampleFans();
    void sampleNpus(double seconds);
    QVariantList push(const QVariantList &list, double value) const;
    static QVariantMap byId(const QVariantList &list, const QString &id);

    int m_length;
    QElapsedTimer m_clock;
    QVariantList m_batteries, m_temperatures, m_fans, m_npus;
    QVariantMap m_cpuInfo, m_memoryInfo;
    QHash<QString, double> m_npuBusy; // last busy time per NPU (µs)
    QSet<QString> m_fansSeen;         // fans that turned at least once
};
