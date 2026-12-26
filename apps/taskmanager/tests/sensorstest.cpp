/*
    Sensors on fake trees made by tests/fakeroot.sh: a full laptop, an
    empty tree (no battery, no NPU, no sensors: no tabs) and a tree with
    files that cannot be read. Never reads the real hardware.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "sensors.h"
#include "sysfs.h"

#include <QProcess>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

class SensorsTest : public QObject
{
    Q_OBJECT
    QTemporaryDir m_dir;
    QString m_full, m_empty;

    static QVariantMap find(const QVariantList &list, const QString &key, const QString &value)
    {
        for (const QVariant &v : list)
            if (v.toMap().value(key).toString() == value) return v.toMap();
        return {};
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_dir.isValid());
        m_full = m_dir.path() + u"/full"_s;
        m_empty = m_dir.path() + u"/empty"_s;
        QCOMPARE(QProcess::execute(u"bash"_s, {QStringLiteral(FAKEROOT_SCRIPT), m_full, u"8"_s}), 0);
        QVERIFY(QDir().mkpath(m_empty));
    }

    void battery()
    {
        SysFs::setRoot(m_full);
        Sensors s(60);
        s.sample({});
        // the mouse's battery is left out
        QCOMPARE(s.batteries().size(), 1);
        const QVariantMap b = s.batteries().first().toMap();
        QCOMPARE(b.value(u"id"_s).toString(), u"BAT0"_s);
        QCOMPARE(b.value(u"percent"_s).toDouble(), 76.0);
        QCOMPARE(b.value(u"state"_s).toString(), u"discharging"_s);
        QCOMPARE(b.value(u"power"_s).toDouble(), 9.8);
        QCOMPARE(b.value(u"health"_s).toDouble(), 90.0);
        QCOMPARE(b.value(u"cycles"_s).toInt(), 214);
        QCOMPARE(b.value(u"vendor"_s).toString(), u"Test Cells"_s);
        QCOMPARE(b.value(u"model"_s).toString(), u"RB-Test 60Wh"_s);
        // 41.04 Wh at 9.8 W: 4 h 11 min
        QVERIFY(qAbs(b.value(u"timeLeft"_s).toDouble() - 41.04 / 9.8 * 3600) < 1);
        QCOMPARE(b.value(u"percentHistory"_s).toList().size(), 60);
        QCOMPARE(b.value(u"powerHistory"_s).toList().last().toDouble(), 9.8);
    }

    void batteryFromCharge()
    {
        // charge (µAh) instead of energy, charging, current instead of power
        QTemporaryDir d;
        const QString b = d.path() + u"/sys/class/power_supply/BAT1"_s;
        QVERIFY(QDir().mkpath(b));
        auto put = [&](const QString &f, const QByteArray &v) {
            QFile file(b + u'/' + f);
            QVERIFY(file.open(QIODevice::WriteOnly));
            file.write(v + '\n');
        };
        put(u"type"_s, "Battery");
        put(u"status"_s, "Charging");
        put(u"charge_now"_s, "2000000");
        put(u"charge_full"_s, "4000000");
        put(u"charge_full_design"_s, "5000000");
        put(u"current_now"_s, "-1000000");
        put(u"voltage_now"_s, "12000000");
        put(u"voltage_min_design"_s, "12000000");
        SysFs::setRoot(d.path());
        Sensors s(60);
        s.sample({});
        QCOMPARE(s.batteries().size(), 1);
        const QVariantMap m = s.batteries().first().toMap();
        QCOMPARE(m.value(u"state"_s).toString(), u"charging"_s);
        QCOMPARE(m.value(u"percent"_s).toDouble(), 50.0);
        QCOMPARE(m.value(u"power"_s).toDouble(), 12.0);
        QCOMPARE(m.value(u"health"_s).toDouble(), 80.0);
        // 24 Wh to go at 12 W
        QVERIFY(qAbs(m.value(u"timeLeft"_s).toDouble() - 7200) < 1);
        QCOMPARE(m.value(u"cycles"_s).toDouble(), -1.0);
        QCOMPARE(m.value(u"vendor"_s).toString(), QString());
    }

    void temperatures()
    {
        SysFs::setRoot(m_full);
        Sensors s(60);
        s.sample({});
        const QVariantList t = s.temperatures();
        const QVariantMap cpu = find(t, u"kind"_s, u"cpu"_s);
        QCOMPARE(cpu.value(u"value"_s).toDouble(), 58.0); // the package
        QCOMPARE(cpu.value(u"value2"_s).toDouble(), 55.0); // hottest of 4 cores
        QCOMPARE(cpu.value(u"sensors"_s).toList().size(), 5);
        QCOMPARE(cpu.value(u"high"_s).toDouble(), 100.0);
        const QVariantMap disk = find(t, u"kind"_s, u"disk"_s);
        QCOMPARE(disk.value(u"name"_s).toString(), u"Test NVMe SSD 1TB"_s);
        QCOMPARE(disk.value(u"value"_s).toDouble(), 41.85);
        const QVariantMap gpu = find(t, u"kind"_s, u"gpu"_s);
        QCOMPARE(gpu.value(u"id"_s).toString(), u"gpu:card1"_s);
        QCOMPARE(gpu.value(u"name"_s).toString(), u"Radeon 780M"_s);
        QCOMPARE(gpu.value(u"value"_s).toDouble(), 47.0);
        // ACPI from the thermal zones; the package zone is not counted twice
        const QVariantMap other = find(t, u"kind"_s, u"other"_s);
        QCOMPARE(other.value(u"sensors"_s).toList().size(), 1);
        QCOMPARE(other.value(u"value"_s).toDouble(), 45.0);
        // order: processor, graphics, drives, others
        QCOMPARE(t.first().toMap().value(u"kind"_s).toString(), u"cpu"_s);
        QCOMPARE(t.last().toMap().value(u"kind"_s).toString(), u"other"_s);
        // the unreadable chip adds nothing
        QCOMPARE(t.size(), 4);
    }

    void nvidiaTemperature()
    {
        // a card only nvidia-smi knows: its temperature joins the list
        SysFs::setRoot(m_empty);
        Sensors s(60);
        s.sample({QVariantMap{{u"id"_s, u"card2"_s}, {u"name"_s, u"Test GeForce"_s}, {u"temperature"_s, 61.0}}});
        QCOMPARE(s.temperatures().size(), 1);
        QCOMPARE(s.temperatures().first().toMap().value(u"name"_s).toString(), u"Test GeForce"_s);
    }

    void fans()
    {
        SysFs::setRoot(m_full);
        Sensors s(60);
        s.sample({});
        // fan2 never turned and has no name: not shown; the broken chip neither
        QCOMPARE(s.fans().size(), 2);
        const QVariantMap f1 = s.fans().at(0).toMap(), f7 = s.fans().at(1).toMap();
        QCOMPARE(f1.value(u"rpm"_s).toDouble(), 1180.0);
        QCOMPARE(f1.value(u"chip"_s).toString(), u"nct6798"_s);
        QCOMPARE(f7.value(u"name"_s).toString(), u"Case fan"_s);
    }

    void npu()
    {
        SysFs::setRoot(m_full);
        Sensors s(60);
        s.sample({});
        QCOMPARE(s.npus().size(), 1);
        QVariantMap n = s.npus().first().toMap();
        QCOMPARE(n.value(u"name"_s).toString(), u"Meteor Lake NPU"_s);
        QCOMPARE(n.value(u"driver"_s).toString(), u"intel_vpu"_s);
        QCOMPARE(n.value(u"vendor"_s).toString(), u"Intel"_s);
        QCOMPARE(n.value(u"usage"_s).toDouble(), 0.0);
        QCOMPARE(n.value(u"maxFrequency"_s).toDouble(), 1850.0);
        // busy for half of the time since the last reading
        QTest::qWait(200);
        QFile busy(m_full + u"/sys/devices/pci0000:00/0000:00:0b.0/npu_busy_time_us"_s);
        QVERIFY(busy.open(QIODevice::WriteOnly | QIODevice::Truncate));
        busy.write("100000\n");
        busy.close();
        s.sample({});
        n = s.npus().first().toMap();
        QVERIFY2(n.value(u"usage"_s).toDouble() > 20 && n.value(u"usage"_s).toDouble() <= 55, qPrintable(n.value(u"usage"_s).toString()));
    }

    void cpuInfo()
    {
        SysFs::setRoot(m_full);
        const QVariantMap c = Sensors::readCpuInfo();
        QCOMPARE(c.value(u"model"_s).toString(), u"ReBreeze Test CPU 8000 @ 2.60GHz"_s);
        QCOMPARE(c.value(u"logical"_s).toInt(), 8);
        QCOMPARE(c.value(u"cores"_s).toInt(), 4);
        QCOMPARE(c.value(u"sockets"_s).toInt(), 1);
        QCOMPARE(c.value(u"l1"_s).toDouble(), 4 * (48 + 32) * 1024.0);
        QCOMPARE(c.value(u"l2"_s).toDouble(), 4 * 1280 * 1024.0);
        QCOMPARE(c.value(u"l3"_s).toDouble(), 24576 * 1024.0);
        QCOMPARE(c.value(u"baseSpeed"_s).toDouble(), 2.6);
        QCOMPARE(c.value(u"maxSpeed"_s).toDouble(), 4.8);
        QCOMPARE(c.value(u"virtualization"_s).toString(), u"vt-x"_s);
        QCOMPARE(c.value(u"virtualMachine"_s).toBool(), false);
    }

    void memoryInfo()
    {
        SysFs::setRoot(m_full);
        const QVariantMap m = Sensors::readMemoryInfo();
        QCOMPARE(m.value(u"installed"_s).toDouble(), 16.0 * 1024 * 1024 * 1024);
        QCOMPARE(m.value(u"speed"_s).toInt(), 5600);
        QCOMPARE(m.value(u"slotsUsed"_s).toInt(), 2);
        QCOMPARE(m.value(u"slotsTotal"_s).toInt(), 4);
        QCOMPARE(m.value(u"formFactor"_s).toString(), u"SODIMM"_s);
        QCOMPARE(m.value(u"type"_s).toString(), u"DDR5"_s);
        QCOMPARE(m.value(u"reserved"_s).toDouble(), 16.0 * 1024 * 1024 * 1024 - 16106508.0 * 1024);
    }

    void memoryFromSmbios()
    {
        // no udev data, but a readable SMBIOS entry of type 17 (8 GiB DDR4 DIMM, 3200 MT/s)
        QTemporaryDir d;
        const QString e = d.path() + u"/sys/firmware/dmi/entries/17-0"_s;
        QVERIFY(QDir().mkpath(e));
        QByteArray raw(0x28, '\0');
        raw[0] = 17;
        raw[1] = 0x28;
        raw[0x0C] = char(0x00), raw[0x0D] = char(0x20); // 8192 MB
        raw[0x0E] = 0x09;                               // DIMM
        raw[0x12] = 0x1A;                               // DDR4
        raw[0x15] = char(0x80), raw[0x16] = char(0x0C); // 3200
        QFile f(e + u"/raw"_s);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(raw);
        f.close();
        QVERIFY(QDir().mkpath(d.path() + u"/sys/firmware/dmi/entries/17-1"_s)); // an entry without raw (not readable)
        SysFs::setRoot(d.path());
        const QVariantMap m = Sensors::readMemoryInfo();
        QCOMPARE(m.value(u"installed"_s).toDouble(), 8.0 * 1024 * 1024 * 1024);
        QCOMPARE(m.value(u"formFactor"_s).toString(), u"DIMM"_s);
        QCOMPARE(m.value(u"type"_s).toString(), u"DDR4"_s);
        QCOMPARE(m.value(u"speed"_s).toInt(), 3200);
        QCOMPARE(m.value(u"slotsUsed"_s).toInt(), 1);
        QCOMPARE(m.value(u"reserved"_s).toDouble(), -1.0); // no /proc/meminfo
    }

    void nothingThere()
    {
        // a desktop without battery, NPU, sensors, fans and readable facts
        SysFs::setRoot(m_empty);
        Sensors s(60);
        s.sample({});
        QVERIFY(s.batteries().isEmpty());
        QVERIFY(s.temperatures().isEmpty());
        QVERIFY(s.fans().isEmpty());
        QVERIFY(s.npus().isEmpty());
        const QVariantMap c = Sensors::readCpuInfo(), m = Sensors::readMemoryInfo();
        QCOMPARE(c.value(u"logical"_s).toInt(), -1);
        QCOMPARE(c.value(u"l3"_s).toDouble(), -1.0);
        QCOMPARE(c.value(u"virtualization"_s).toString(), QString());
        QCOMPARE(m.value(u"installed"_s).toDouble(), -1.0);
        QCOMPARE(m.value(u"slotsTotal"_s).toInt(), -1);
        QCOMPARE(m.value(u"speed"_s).toInt(), -1);
    }
};

QTEST_GUILESS_MAIN(SensorsTest)
#include "sensorstest.moc"
