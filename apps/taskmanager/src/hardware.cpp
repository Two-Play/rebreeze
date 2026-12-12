/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "hardware.h"
#include "sysfs.h"

#include <KFormat>
#include <KLocalizedString>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QNetworkInterface>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>

using namespace Qt::StringLiterals;

namespace
{
using SysFs::readNumber;
using SysFs::readText;
using SysFs::path;

// the block device among "targets" (whole disks or partitions) that a block
// device ("sda2", "dm-0", "nvme0n1p3") lives on
QStringList disksOf(const QString &block, const QSet<QString> &disks, int depth = 0)
{
    if (depth > 4 || block.isEmpty()) return {};
    if (disks.contains(block)) return {block};
    const QDir slaves(path(u"/sys/class/block/"_s + block + u"/slaves"_s));
    if (slaves.exists()) {
        QStringList out;
        for (const QString &s : slaves.entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System)) out += disksOf(s, disks, depth + 1);
        if (!out.isEmpty()) return out;
    }
    // a partition sits in its disk's folder: …/block/sda/sda2
    const QString parent = QFileInfo(QFileInfo(path(u"/sys/class/block/"_s + block)).canonicalFilePath()).dir().dirName();
    return disks.contains(parent) ? QStringList{parent} : QStringList{};
}

// the kernel's name of a mounted device: /dev/mapper/luks-… → dm-0
QString blockName(const QString &dev)
{
    const QString c = QFileInfo(path(dev)).canonicalFilePath();
    return (c.isEmpty() ? dev : c).section(u'/', -1);
}

bool hiddenInterface(const QString &name)
{
    static const QRegularExpression virt(u"^(lo|virbr|vnet|veth|docker|br-|podman|cni|flannel|kube)"_s);
    return virt.match(name).hasMatch();
}
}

Hardware::Hardware(int historyLength, QObject *parent)
    : QObject(parent)
    , m_length(historyLength)
{
    m_clock.start();
    // processor temperature: the package sensor of Intel or AMD
    for (const QFileInfo &hw : QDir(path(u"/sys/class/hwmon"_s)).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString name = readText(hw.absoluteFilePath() + u"/name"_s);
        if (name == u"coretemp"_s || name == u"k10temp"_s || name == u"zenpower"_s || name == u"cpu_thermal"_s) {
            m_cpuTempPath = hw.absoluteFilePath() + u"/temp1_input"_s;
            break;
        }
    }
    // not with a fake tree (tests): that would read the real card
    m_hasNvidia = SysFs::root().isEmpty() && !QStandardPaths::findExecutable(u"nvidia-smi"_s).isEmpty();
    if (m_hasNvidia) {
        m_nvidia = new QProcess(this);
        connect(m_nvidia, &QProcess::finished, this, &Hardware::readNvidia);
        m_nvidia->start(u"nvidia-smi"_s, {u"--query-gpu=index,name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw"_s,
                                          u"--format=csv,noheader,nounits"_s});
    }
    sample();
}

QVariantMap Hardware::byId(const QVariantList &list, const QString &id)
{
    for (const QVariant &v : list) {
        const QVariantMap m = v.toMap();
        if (m.value(u"id"_s).toString() == id) return m;
    }
    return {};
}

QVariantList Hardware::push(const QVariantMap &old, const QString &key, double value) const
{
    QVariantList list = old.value(key).toList();
    while (list.size() < m_length) list.prepend(0.0);
    list << value;
    while (list.size() > m_length) list.removeFirst();
    return list;
}

void Hardware::sample()
{
    const double seconds = std::max(0.05, m_clock.restart() / 1000.0);
    sampleCpu();
    sampleDisks(seconds);
    sampleNetworks(seconds);
    sampleGpus();
    Q_EMIT updated();
}

void Hardware::sampleCpu()
{
    if (!m_cpuTempPath.isEmpty()) {
        const double t = readNumber(m_cpuTempPath);
        m_cpuTemp = t > 0 ? t / 1000.0 : -1;
    }
    // average clock of all cores (kHz in sysfs)
    double sum = 0;
    int n = 0;
    for (const QString &cpu : QDir(path(u"/sys/devices/system/cpu"_s)).entryList({u"cpu[0-9]*"_s}, QDir::Dirs)) {
        const double khz = readNumber(path(u"/sys/devices/system/cpu/"_s) + cpu + u"/cpufreq/scaling_cur_freq"_s);
        if (khz > 0) {
            sum += khz;
            ++n;
        }
    }
    m_cpuClock = n > 0 ? sum / n / 1e6 : 0; // GHz
}

void Hardware::sampleDisks(double seconds)
{
    QSet<QString> names;
    QStringList order;
    for (const QString &d : QDir(path(u"/sys/block"_s)).entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System, QDir::Name)) {
        static const QRegularExpression skip(u"^(loop|ram|zram|dm-|sr|fd|md)"_s);
        if (skip.match(d).hasMatch()) continue;
        if (readNumber(path(u"/sys/block/"_s + d + u"/size"_s), 0) <= 0) continue;
        names.insert(d);
        order << d;
    }

    // the partitions of every disk (…/block/sda/sda1 with a "partition" file)
    QHash<QString, QStringList> partitions;
    QSet<QString> targets = names;
    for (const QString &d : std::as_const(order)) {
        const QString base = path(u"/sys/block/"_s + d);
        for (const QString &p : SysFs::entries(base, {d + u'*'})) {
            if (!QFileInfo::exists(base + u'/' + p + u"/partition"_s)) continue;
            partitions[d] << p;
            targets.insert(p);
        }
    }

    // where each disk and partition is mounted (first mount per device: a
    // btrfs volume is mounted several times)
    QHash<QString, QStringList> mounts;
    QHash<QString, QPair<QString, QString>> partMount; // partition → (mount, file system)
    const QStringList lines = readText(path(u"/proc/mounts"_s)).split(u'\n');
    for (const QString &l : lines) {
        const QStringList f = l.split(u' ');
        if (f.size() < 3 || !f.at(0).startsWith(u"/dev/"_s)) continue;
        QString mount = f.at(1);
        mount.replace(u"\\040"_s, u" "_s).replace(u"\\011"_s, u"\t"_s);
        if (mount.startsWith(u"/var/lib/"_s) || mount.startsWith(u"/snap"_s)) continue;
        for (const QString &t : disksOf(blockName(f.at(0)), targets)) {
            // the disk of a partition
            QString disk = t;
            for (auto it = partitions.cbegin(); it != partitions.cend(); ++it)
                if (it.value().contains(t)) disk = it.key();
            if (!mounts[disk].contains(mount)) mounts[disk] << mount;
            auto pm = partMount.find(t);
            // "/" wins over its subvolumes (/home on the same btrfs)
            if (pm == partMount.end() || mount.size() < pm->first.size()) partMount.insert(t, {mount, f.at(2)});
        }
    }

    // sectors read (field 6), written (10) and the time busy in ms (13)
    QHash<QString, Counter> now;
    for (const QString &l : readText(path(u"/proc/diskstats"_s)).split(u'\n')) {
        const QStringList f = l.simplified().split(u' ');
        if (f.size() < 13 || !names.contains(f.at(2))) continue;
        now.insert(f.at(2), {f.at(5).toULongLong() * 512, f.at(9).toULongLong() * 512, f.at(12).toULongLong()});
    }

    QVariantList out;
    for (const QString &d : std::as_const(order)) {
        const QString base = path(u"/sys/block/"_s + d);
        const QVariantMap old = byId(m_disks, d);
        const Counter c = now.value(d);
        const QString key = u"disk:"_s + d;
        double read = 0, write = 0, active = 0;
        if (m_last.contains(key)) {
            const Counter p = m_last.value(key);
            read = c.a >= p.a ? (c.a - p.a) / seconds : 0;
            write = c.b >= p.b ? (c.b - p.b) / seconds : 0;
            active = c.c >= p.c ? std::min(100.0, (c.c - p.c) / (seconds * 10.0)) : 0;
        }
        m_last.insert(key, c);

        QString kind = u"ssd"_s;
        if (d.startsWith(u"nvme"_s)) kind = u"nvme"_s;
        else if (QFileInfo(base).canonicalFilePath().contains(u"/usb"_s) || readNumber(base + u"/removable"_s, 0) > 0) kind = u"usb"_s;
        else if (readNumber(base + u"/queue/rotational"_s, 0) > 0) kind = u"hdd"_s;

        QVariantMap m;
        m[u"id"_s] = d;
        m[u"name"_s] = d;
        m[u"model"_s] = readText(base + u"/device/model"_s).simplified();
        m[u"kind"_s] = kind;
        m[u"size"_s] = readNumber(base + u"/size"_s, 0) * 512;
        m[u"mounts"_s] = mounts.value(d);
        // space of every partition (and of a disk that is mounted as a whole)
        QVariantList parts;
        double used = 0, free = 0, mountedSize = 0;
        bool system = false;
        QStringList pl = partitions.value(d);
        if (pl.isEmpty() && partMount.contains(d)) pl << d;
        for (const QString &p : std::as_const(pl)) {
            const QString pdir = p == d ? base : base + u'/' + p;
            QVariantMap part;
            part[u"name"_s] = p;
            part[u"size"_s] = readNumber(pdir + u"/size"_s, 0) * 512;
            part[u"mount"_s] = QString();
            part[u"fs"_s] = QString();
            part[u"used"_s] = -1.0;
            part[u"free"_s] = -1.0;
            if (partMount.contains(p)) {
                const auto [mount, fs] = partMount.value(p);
                part[u"mount"_s] = mount;
                part[u"fs"_s] = fs;
                if (mount == u"/"_s) system = true;
                const QStorageInfo info(path(mount));
                if (info.isValid() && info.bytesTotal() > 0) {
                    const double total = double(info.bytesTotal()), avail = double(info.bytesAvailable());
                    part[u"size"_s] = total;
                    part[u"used"_s] = total - double(info.bytesFree());
                    part[u"free"_s] = avail;
                    used += total - double(info.bytesFree());
                    free += avail;
                    mountedSize += total;
                }
            }
            parts << part;
        }
        m[u"partitions"_s] = parts;
        m[u"system"_s] = system;
        m[u"used"_s] = mountedSize > 0 ? used : -1.0;
        m[u"free"_s] = mountedSize > 0 ? free : -1.0;
        m[u"mountedSize"_s] = mountedSize;
        m[u"active"_s] = active;
        m[u"read"_s] = read;
        m[u"write"_s] = write;
        m[u"activeHistory"_s] = push(old, u"activeHistory"_s, active);
        m[u"readHistory"_s] = push(old, u"readHistory"_s, read);
        m[u"writeHistory"_s] = push(old, u"writeHistory"_s, write);
        out << m;
    }
    m_disks = out;
}

void Hardware::sampleNetworks(double seconds)
{
    QVariantList out;
    for (const QString &l : readText(path(u"/proc/net/dev"_s)).split(u'\n').mid(2)) {
        const QString name = l.section(u':', 0, 0).trimmed();
        const QStringList f = l.section(u':', 1).simplified().split(u' ');
        if (name.isEmpty() || f.size() < 9 || hiddenInterface(name)) continue;
        const QString base = path(u"/sys/class/net/"_s + name);
        const bool physical = QFileInfo::exists(base + u"/device"_s);
        const QString state = readText(base + u"/operstate"_s);
        // cables that are not plugged in and dead tunnels stay out
        if (state == u"down"_s || (!physical && state != u"up"_s && state != u"unknown"_s)) continue;

        const Counter c{f.at(8).toULongLong(), f.at(0).toULongLong(), 0}; // a: sent, b: received
        const QString key = u"net:"_s + name;
        double send = 0, receive = 0;
        if (m_last.contains(key)) {
            const Counter p = m_last.value(key);
            send = c.a >= p.a ? (c.a - p.a) / seconds : 0;
            receive = c.b >= p.b ? (c.b - p.b) / seconds : 0;
        }
        m_last.insert(key, c);

        QString address;
        const QNetworkInterface iface = QNetworkInterface::interfaceFromName(name);
        for (const QNetworkAddressEntry &e : iface.addressEntries()) {
            if (e.ip().protocol() == QAbstractSocket::IPv4Protocol) {
                address = e.ip().toString();
                break;
            }
        }
        const QVariantMap old = byId(m_networks, name);
        QVariantMap m;
        m[u"id"_s] = name;
        m[u"name"_s] = name;
        m[u"kind"_s] = QFileInfo::exists(base + u"/wireless"_s) ? u"wifi"_s : (physical ? u"ethernet"_s : u"vpn"_s);
        m[u"address"_s] = address;
        m[u"speed"_s] = readNumber(base + u"/speed"_s, -1); // Mbit/s
        m[u"send"_s] = send;
        m[u"receive"_s] = receive;
        m[u"sendHistory"_s] = push(old, u"sendHistory"_s, send);
        m[u"receiveHistory"_s] = push(old, u"receiveHistory"_s, receive);
        out << m;
    }
    m_networks = out;
}

void Hardware::readNvidia()
{
    QVariantList list;
    for (const QString &l : QString::fromUtf8(m_nvidia->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts)) {
        const QStringList f = l.split(u',');
        if (f.size() < 7) continue;
        auto num = [&](int i) {
            bool ok = false;
            const double v = f.at(i).trimmed().toDouble(&ok);
            return ok ? v : -1.0;
        };
        list << QVariantMap{{u"name"_s, f.at(1).trimmed()}, {u"usage"_s, num(2)}, {u"memUsed"_s, num(3) * 1024 * 1024},
                            {u"memTotal"_s, num(4) * 1024 * 1024}, {u"temperature"_s, num(5)}, {u"power"_s, num(6)}};
    }
    m_nvidiaGpus = list;
}

void Hardware::sampleGpus()
{
    // the next NVIDIA reading runs while the window waits (~50 ms)
    if (m_nvidia && m_nvidia->state() == QProcess::NotRunning) {
        m_nvidia->start(u"nvidia-smi"_s, {u"--query-gpu=index,name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw"_s,
                                          u"--format=csv,noheader,nounits"_s});
    }

    QVariantList out;
    int nvidiaIndex = 0;
    static const QRegularExpression card(u"^card[0-9]+$"_s);
    const QStringList cards = QDir(path(u"/sys/class/drm"_s)).entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System, QDir::Name);
    for (const QString &c : cards) {
        if (!card.match(c).hasMatch()) continue;
        const QString dev = path(u"/sys/class/drm/"_s + c + u"/device"_s);
        const QString vendor = readText(dev + u"/vendor"_s);
        QVariantMap m;
        m[u"id"_s] = c;
        m[u"usage"_s] = -1.0;
        m[u"memUsed"_s] = 0.0;
        m[u"memTotal"_s] = 0.0;
        m[u"temperature"_s] = -1.0;
        m[u"power"_s] = -1.0;
        if (vendor == u"0x10de"_s) {
            m[u"vendor"_s] = u"NVIDIA"_s;
            m[u"name"_s] = u"NVIDIA GPU"_s;
            const QVariantMap n = m_nvidiaGpus.value(nvidiaIndex++).toMap();
            for (auto it = n.cbegin(); it != n.cend(); ++it) m[it.key()] = it.value();
        } else if (vendor == u"0x1002"_s) {
            m[u"vendor"_s] = u"AMD"_s;
            QString product = readText(dev + u"/product_name"_s);
            if (product.isEmpty()) product = SysFs::pciName(vendor, readText(dev + u"/device"_s));
            m[u"name"_s] = product.isEmpty() ? u"AMD Radeon"_s : product;
            // memory taken from the main memory when needed (GTT)
            m[u"sharedUsed"_s] = readNumber(dev + u"/mem_info_gtt_used"_s);
            m[u"sharedTotal"_s] = readNumber(dev + u"/mem_info_gtt_total"_s);
            m[u"usage"_s] = readNumber(dev + u"/gpu_busy_percent"_s);
            m[u"memUsed"_s] = readNumber(dev + u"/mem_info_vram_used"_s, 0);
            m[u"memTotal"_s] = readNumber(dev + u"/mem_info_vram_total"_s, 0);
            const QStringList hw = QDir(dev + u"/hwmon"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
            if (!hw.isEmpty()) {
                const QString h = dev + u"/hwmon/"_s + hw.first();
                const double t = readNumber(h + u"/temp1_input"_s);
                m[u"temperature"_s] = t > 0 ? t / 1000.0 : -1.0;
                const double p = readNumber(h + u"/power1_average"_s);
                m[u"power"_s] = p > 0 ? p / 1e6 : -1.0;
            }
        } else if (vendor == u"0x8086"_s) {
            m[u"vendor"_s] = u"Intel"_s;
            const QString product = SysFs::pciName(vendor, readText(dev + u"/device"_s));
            m[u"name"_s] = product.isEmpty() ? i18n("Intel Graphics") : product.startsWith(u"Intel"_s) ? product : u"Intel "_s + product;
        } else {
            continue;
        }
        // the driver and its version: modules outside the kernel (nvidia)
        // have their own, the kernel's own drivers the kernel's
        const QString driver = SysFs::linkName(dev + u"/driver"_s);
        QString version = driver.isEmpty() ? QString() : readText(path(u"/sys/module/"_s + driver + u"/version"_s));
        m[u"driver"_s] = driver;
        m[u"driverVersion"_s] = version;
        m[u"kernel"_s] = readText(path(u"/proc/sys/kernel/osrelease"_s));
        if (!m.contains(u"sharedTotal"_s)) {
            m[u"sharedUsed"_s] = -1.0;
            m[u"sharedTotal"_s] = -1.0;
        }
        const QVariantMap old = byId(m_gpus, c);
        const double total = m.value(u"memTotal"_s).toDouble();
        m[u"usageHistory"_s] = push(old, u"usageHistory"_s, std::max(0.0, m.value(u"usage"_s).toDouble()));
        m[u"memHistory"_s] = push(old, u"memHistory"_s, total > 0 ? 100.0 * m.value(u"memUsed"_s).toDouble() / total : 0.0);
        out << m;
    }
    m_gpus = out;
}

QString Hardware::formatRate(double bytesPerSecond) const
{
    return i18nc("transfer rate", "%1/s", KFormat().formatByteSize(bytesPerSecond, 1, KFormat::JEDECBinaryDialect));
}

QString Hardware::formatBits(double bytesPerSecond) const
{
    double bits = bytesPerSecond * 8;
    const QStringList units = {i18n("bit/s"), i18n("Kbit/s"), i18n("Mbit/s"), i18n("Gbit/s")};
    int u = 0;
    while (bits >= 1000 && u < units.size() - 1) {
        bits /= 1000;
        ++u;
    }
    return QLocale().toString(bits, 'f', u == 0 ? 0 : 1) + u' ' + units.at(u);
}
