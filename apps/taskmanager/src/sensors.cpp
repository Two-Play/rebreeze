/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "sensors.h"
#include "sysfs.h"

#include <KLocalizedString>

#include <QMap>
#include <QRegularExpression>
#include <QTextStream>

#include <cmath>

using namespace Qt::StringLiterals;
using namespace SysFs;

namespace
{
// "48K", "1280K", "32M" (cache sizes in sysfs) → bytes
double cacheBytes(const QString &s)
{
    static const QRegularExpression re(u"^([0-9]+)\\s*([KMG]?)"_s);
    const auto m = re.match(s);
    if (!m.hasMatch()) return -1;
    double v = m.captured(1).toDouble();
    const QString u = m.captured(2);
    if (u == u"K"_s) v *= 1024;
    else if (u == u"M"_s) v *= 1024 * 1024;
    else if (u == u"G"_s) v *= 1024.0 * 1024 * 1024;
    return v;
}

// a temperature file (m°C) → °C, -1 when missing or nonsense
double celsius(const QString &file)
{
    const double v = readNumber(file, -1e9);
    if (v <= -1e9) return -1;
    const double c = v / 1000.0;
    return c > -50 && c < 250 ? c : -1;
}

// the SMBIOS memory device form factor (type 17, offset 0x0E)
QString formFactor(int code)
{
    switch (code) {
    case 0x09: return u"DIMM"_s;
    case 0x0D: return u"SODIMM"_s;
    case 0x0B: return u"Row of chips"_s;
    case 0x0F: return u"FB-DIMM"_s;
    case 0x10: return u"Die"_s;
    case 0x11: return u"CAMM"_s;
    default: return {};
    }
}

// the SMBIOS memory type (type 17, offset 0x12)
QString memoryType(int code)
{
    switch (code) {
    case 0x12: return u"DDR"_s;
    case 0x13: return u"DDR2"_s;
    case 0x18: return u"DDR3"_s;
    case 0x1A: return u"DDR4"_s;
    case 0x1B: return u"LPDDR"_s;
    case 0x1C: return u"LPDDR2"_s;
    case 0x1D: return u"LPDDR3"_s;
    case 0x1E: return u"LPDDR4"_s;
    case 0x22: return u"DDR5"_s;
    case 0x23: return u"LPDDR5"_s;
    default: return {};
    }
}

int word(const QByteArray &b, int at)
{
    return at + 1 < b.size() ? (quint8(b.at(at)) | (quint8(b.at(at + 1)) << 8)) : -1;
}

qint64 dword(const QByteArray &b, int at)
{
    if (at + 3 >= b.size()) return -1;
    return qint64(quint8(b.at(at))) | (qint64(quint8(b.at(at + 1))) << 8) | (qint64(quint8(b.at(at + 2))) << 16) | (qint64(quint8(b.at(at + 3))) << 24);
}
}

QString SysFs::pciName(const QString &vendor, const QString &device)
{
    // the list is large: every device is looked up once
    static QHash<QString, QString> cache;
    const QString cacheKey = vendor + u':' + device;
    if (const auto it = cache.constFind(cacheKey); it != cache.cend()) return *it;
    const QString name = [&]() -> QString {
        // the tests bring their own list below the fake root
        const QStringList lists = root().isEmpty() ? QStringList{u"/usr/share/hwdata/pci.ids"_s, u"/usr/share/misc/pci.ids"_s}
                                                   : QStringList{path(u"/usr/share/hwdata/pci.ids"_s)};
        const QString v = vendor.toLower().remove(u"0x"_s), d = device.toLower().remove(u"0x"_s);
        if (v.size() != 4 || d.size() != 4) return {};
        for (const QString &l : lists) {
            QFile f(l);
            if (!f.open(QIODevice::ReadOnly)) continue;
            QTextStream in(&f);
            bool inVendor = false;
            QString line;
            while (in.readLineInto(&line)) {
                if (line.isEmpty() || line.startsWith(u'#')) continue;
                if (!line.startsWith(u'\t')) {
                    if (inVendor) return {};
                    inVendor = line.startsWith(v + u"  "_s);
                } else if (inVendor && !line.startsWith(u"\t\t"_s) && line.mid(1, 4) == d) {
                    QString name = line.mid(7).trimmed();
                    // "Meteor Lake-P [Intel Arc Graphics]": the part in brackets is the product
                    static const QRegularExpression bracket(u"\\[([^\\]]+)\\]\\s*$"_s);
                    const auto m = bracket.match(name);
                    return m.hasMatch() ? m.captured(1) : name;
                }
            }
            return {};
        }
        return {};
    }();
    cache.insert(cacheKey, name);
    return name;
}

Sensors::Sensors(int historyLength, QObject *parent)
    : QObject(parent)
    , m_length(historyLength)
{
    m_clock.start();
    m_cpuInfo = readCpuInfo();
    m_memoryInfo = readMemoryInfo();
}

QVariantMap Sensors::byId(const QVariantList &list, const QString &id)
{
    for (const QVariant &v : list) {
        const QVariantMap m = v.toMap();
        if (m.value(u"id"_s).toString() == id) return m;
    }
    return {};
}

QVariantList Sensors::push(const QVariantList &old, double value) const
{
    QVariantList list = old;
    // a new device starts with its first value all along: no climb from 0 °C
    while (list.size() < m_length) list.prepend(value < 0 ? 0.0 : value);
    list << std::max(0.0, value);
    while (list.size() > m_length) list.removeFirst();
    return list;
}

void Sensors::sample(const QVariantList &gpus)
{
    const double seconds = std::max(0.05, m_clock.restart() / 1000.0);
    sampleBatteries();
    sampleTemperatures(gpus);
    sampleFans();
    sampleNpus(seconds);
    Q_EMIT updated();
}

// ---- battery -------------------------------------------------------------------

void Sensors::sampleBatteries()
{
    QVariantList out;
    const QString base = path(u"/sys/class/power_supply"_s);
    for (const QString &name : entries(base)) {
        const QString dir = base + u'/' + name;
        if (readText(dir + u"/type"_s) != u"Battery"_s) continue;
        // a mouse, a headset, a pen: not the computer's battery
        if (readText(dir + u"/scope"_s) == u"Device"_s) continue;
        if (readNumber(dir + u"/present"_s, 1) == 0) continue;

        // energy (µWh, µW) or charge (µAh, µA) with the voltage (µV)
        const double voltage = readNumber(dir + u"/voltage_now"_s) / 1e6;
        const double designVoltage = [&] {
            const double v = readNumber(dir + u"/voltage_min_design"_s) / 1e6;
            return v > 0 ? v : voltage;
        }();
        auto wh = [&](const QString &energy, const QString &charge) {
            const double e = readNumber(dir + u'/' + energy);
            if (e >= 0) return e / 1e6;
            const double c = readNumber(dir + u'/' + charge);
            return c >= 0 && designVoltage > 0 ? c / 1e6 * designVoltage : -1.0;
        };
        const double now = wh(u"energy_now"_s, u"charge_now"_s);
        const double full = wh(u"energy_full"_s, u"charge_full"_s);
        const double design = wh(u"energy_full_design"_s, u"charge_full_design"_s);

        double power = readNumber(dir + u"/power_now"_s);
        if (power >= 0) power = std::abs(power) / 1e6;
        else {
            const double current = readNumber(dir + u"/current_now"_s, -1e18);
            power = current > -1e18 && voltage > 0 ? std::abs(current) / 1e6 * voltage : -1;
        }

        double percent = readNumber(dir + u"/capacity"_s);
        if (percent < 0 && now >= 0 && full > 0) percent = 100.0 * now / full;
        percent = std::min(100.0, percent);

        const QString status = readText(dir + u"/status"_s).toLower();
        QString state = u"unknown"_s;
        if (status == u"charging"_s) state = u"charging"_s;
        else if (status == u"discharging"_s) state = u"discharging"_s;
        else if (status == u"full"_s) state = u"full"_s;
        else if (status == u"not charging"_s) state = u"not-charging"_s;

        // time left: the driver's own estimate, else from energy and power
        double timeLeft = -1;
        if (state == u"discharging"_s) {
            timeLeft = readNumber(dir + u"/time_to_empty_now"_s);
            if (timeLeft <= 0 && power > 0.1 && now >= 0) timeLeft = now / power * 3600;
        } else if (state == u"charging"_s) {
            timeLeft = readNumber(dir + u"/time_to_full_now"_s);
            if (timeLeft <= 0 && power > 0.1 && now >= 0 && full > now) timeLeft = (full - now) / power * 3600;
        }
        if (timeLeft > 0) timeLeft = std::min(timeLeft, 100.0 * 3600);

        const QVariantMap old = byId(m_batteries, name);
        QVariantMap m;
        m[u"id"_s] = name;
        m[u"name"_s] = name;
        m[u"vendor"_s] = readText(dir + u"/manufacturer"_s);
        m[u"model"_s] = readText(dir + u"/model_name"_s);
        m[u"technology"_s] = readText(dir + u"/technology"_s);
        m[u"percent"_s] = percent;
        m[u"state"_s] = state;
        m[u"power"_s] = power;
        m[u"timeLeft"_s] = timeLeft;
        m[u"energyNow"_s] = now;
        m[u"energyFull"_s] = full;
        m[u"energyDesign"_s] = design;
        m[u"health"_s] = full > 0 && design > 0 ? std::min(100.0, 100.0 * full / design) : -1.0;
        m[u"cycles"_s] = readNumber(dir + u"/cycle_count"_s);
        m[u"voltage"_s] = voltage;
        m[u"percentHistory"_s] = push(old.value(u"percentHistory"_s).toList(), percent);
        m[u"powerHistory"_s] = push(old.value(u"powerHistory"_s).toList(), power);
        out << m;
    }
    m_batteries = out;
}

// ---- temperatures --------------------------------------------------------------

void Sensors::sampleTemperatures(const QVariantList &gpus)
{
    struct Group {
        QString id, kind, name;
        double value = -1, value2 = -1, high = -1, critical = -1;
        QVariantList sensors;
    };
    QList<Group> groups;
    auto groupFor = [&](const QString &id, const QString &kind, const QString &name) -> Group & {
        for (Group &g : groups)
            if (g.id == id) return g;
        groups.append(Group{id, kind, name});
        return groups.last();
    };

    static const QSet<QString> cpuChips = {u"coretemp"_s, u"k10temp"_s, u"zenpower"_s, u"cpu_thermal"_s, u"k8temp"_s, u"via_cputemp"_s};
    static const QSet<QString> gpuChips = {u"amdgpu"_s, u"radeon"_s, u"nouveau"_s, u"i915"_s, u"xe"_s};
    static const QSet<QString> diskChips = {u"nvme"_s, u"drivetemp"_s};
    static const QRegularExpression tempInput(u"^temp([0-9]+)_input$"_s);
    static const QRegularExpression coreLabel(u"^(Core|Tccd)\\s*[0-9]+"_s, QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression packageLabel(u"^(Package|Tctl|Tdie|CPU)"_s, QRegularExpression::CaseInsensitiveOption);
    bool cpuFound = false;

    const QString hwmon = path(u"/sys/class/hwmon"_s);
    for (const QString &h : entries(hwmon)) {
        const QString dir = hwmon + u'/' + h;
        const QString chip = readText(dir + u"/name"_s);
        if (chip.isEmpty() || chip == u"acpitz"_s) continue; // acpitz: under the thermal zones
        // older drivers keep the files in device/
        QString files = dir;
        if (entries(dir, {u"temp*_input"_s}).isEmpty() && !entries(dir + u"/device"_s, {u"temp*_input"_s}).isEmpty()) files = dir + u"/device"_s;

        QString kind = u"other"_s, id = u"other"_s, name;
        if (cpuChips.contains(chip)) {
            kind = id = u"cpu"_s;
        } else if (gpuChips.contains(chip)) {
            kind = u"gpu"_s;
            // the drm card of this chip: device/drm/cardN
            const QStringList cards = entries(dir + u"/device/drm"_s, {u"card*"_s});
            id = u"gpu:"_s + (cards.isEmpty() ? h : cards.first());
            name = readText(dir + u"/device/product_name"_s);
            if (name.isEmpty()) name = pciName(readText(dir + u"/device/vendor"_s), readText(dir + u"/device/device"_s));
        } else if (diskChips.contains(chip)) {
            kind = u"disk"_s;
            id = u"disk:"_s + h;
            name = readText(dir + u"/device/model"_s).simplified();
        }

        for (const QString &f : entries(files, {u"temp*_input"_s})) {
            const auto m = tempInput.match(f);
            if (!m.hasMatch()) continue;
            const QString n = m.captured(1);
            const double c = celsius(files + u'/' + f);
            if (c < 0) continue;
            QString label = readText(files + u"/temp"_s + n + u"_label"_s);
            Group &g = groupFor(id, kind, name);
            if (kind == u"other"_s && label.isEmpty()) label = chip + (n == u"1"_s ? QString() : u' ' + n);
            else if (kind == u"other"_s) label = chip + u": "_s + label;
            else if (label.isEmpty()) label = n == u"1"_s ? QString() : i18n("Sensor %1", n);
            g.sensors << QVariantMap{{u"label"_s, label}, {u"value"_s, c}};

            const bool core = coreLabel.match(label).hasMatch();
            if (core) g.value2 = std::max(g.value2, c);
            // the package sensor is the main one; else the first (nvme: "Composite")
            if (!core && (g.value < 0 || (kind == u"cpu"_s && packageLabel.match(label).hasMatch()))) {
                g.value = c;
                g.high = celsius(files + u"/temp"_s + n + u"_max"_s);
                g.critical = celsius(files + u"/temp"_s + n + u"_crit"_s);
            }
            if (kind == u"cpu"_s) cpuFound = true;
        }
    }
    // a processor with cores only (no package sensor): the hottest core
    for (Group &g : groups) {
        if (g.value < 0) g.value = g.value2;
    }

    // thermal zones: the processor if no hwmon chip had it, the rest as "other"
    const QString thermal = path(u"/sys/class/thermal"_s);
    static const QSet<QString> cpuZones = {u"x86_pkg_temp"_s, u"cpu-thermal"_s, u"cpu_thermal"_s, u"soc_thermal"_s, u"cpu"_s};
    for (const QString &z : entries(thermal, {u"thermal_zone*"_s})) {
        const QString dir = thermal + u'/' + z;
        const QString type = readText(dir + u"/type"_s);
        const double c = celsius(dir + u"/temp"_s);
        if (c <= 0) continue;
        if (cpuZones.contains(type)) {
            if (cpuFound) continue;
            Group &g = groupFor(u"cpu"_s, u"cpu"_s, QString());
            g.sensors << QVariantMap{{u"label"_s, type}, {u"value"_s, c}};
            if (g.value < 0) g.value = c;
            cpuFound = true;
            continue;
        }
        // x86_pkg_temp with coretemp present, INT3400 (no reading of its own)
        if (type.startsWith(u"INT3400"_s)) continue;
        Group &g = groupFor(u"other"_s, u"other"_s, QString());
        g.sensors << QVariantMap{{u"label"_s, type.isEmpty() ? z : type}, {u"value"_s, c}};
        g.value = std::max(g.value, c);
    }

    // graphics cards that only nvidia-smi reads
    for (const QVariant &v : gpus) {
        const QVariantMap gpu = v.toMap();
        const double t = gpu.value(u"temperature"_s).toDouble();
        const QString id = u"gpu:"_s + gpu.value(u"id"_s).toString();
        bool known = false;
        for (const Group &g : std::as_const(groups)) known = known || g.id == id;
        if (t <= 0 || known) continue;
        Group &g = groupFor(id, u"gpu"_s, gpu.value(u"name"_s).toString());
        g.value = t;
        g.sensors << QVariantMap{{u"label"_s, QString()}, {u"value"_s, t}};
    }

    // order: processor, graphics cards, drives, the rest
    auto rank = [](const QString &kind) { return kind == u"cpu"_s ? 0 : kind == u"gpu"_s ? 1 : kind == u"disk"_s ? 2 : 3; };
    std::stable_sort(groups.begin(), groups.end(), [&](const Group &a, const Group &b) { return rank(a.kind) < rank(b.kind); });

    QVariantList out;
    for (const Group &g : std::as_const(groups)) {
        if (g.value < 0) continue;
        const QVariantMap old = byId(m_temperatures, g.id);
        QVariantMap m;
        m[u"id"_s] = g.id;
        m[u"kind"_s] = g.kind;
        m[u"name"_s] = g.name;
        m[u"value"_s] = g.value;
        m[u"value2"_s] = g.value2;
        m[u"high"_s] = g.high;
        m[u"critical"_s] = g.critical;
        m[u"sensors"_s] = g.sensors;
        m[u"history"_s] = push(old.value(u"history"_s).toList(), g.value);
        m[u"history2"_s] = g.value2 >= 0 ? push(old.value(u"history2"_s).toList(), g.value2) : QVariantList();
        out << m;
    }
    m_temperatures = out;
}

// ---- fans ----------------------------------------------------------------------

void Sensors::sampleFans()
{
    static const QRegularExpression fanInput(u"^fan([0-9]+)_input$"_s);
    QVariantList out;
    const QString hwmon = path(u"/sys/class/hwmon"_s);
    for (const QString &h : entries(hwmon)) {
        const QString dir = hwmon + u'/' + h;
        const QString chip = readText(dir + u"/name"_s);
        QString files = dir;
        if (entries(dir, {u"fan*_input"_s}).isEmpty()) files = dir + u"/device"_s;
        for (const QString &f : entries(files, {u"fan*_input"_s})) {
            const auto m = fanInput.match(f);
            if (!m.hasMatch()) continue;
            const QString n = m.captured(1);
            const double rpm = readNumber(files + u'/' + f);
            if (rpm < 0 || rpm > 50000) continue;
            const QString label = readText(files + u"/fan"_s + n + u"_label"_s);
            const QString id = h + u':' + n;
            // mainboards list fan headers with nothing plugged in (always 0):
            // a fan shows once it has turned, or when the chip names it
            if (rpm > 0) m_fansSeen.insert(id);
            if (!m_fansSeen.contains(id) && label.isEmpty()) continue;
            const QVariantMap old = byId(m_fans, id);
            out << QVariantMap{{u"id"_s, id},
                               {u"name"_s, label.isEmpty() ? i18n("Fan %1", n) : label},
                               {u"chip"_s, chip},
                               {u"rpm"_s, rpm},
                               {u"history"_s, push(old.value(u"history"_s).toList(), rpm)}};
        }
    }
    m_fans = out;
}

// ---- NPU -----------------------------------------------------------------------

void Sensors::sampleNpus(double seconds)
{
    QVariantList out;
    const QString accel = path(u"/sys/class/accel"_s);
    for (const QString &a : entries(accel, {u"accel*"_s})) {
        const QString dev = accel + u'/' + a + u"/device"_s;
        const QString driver = linkName(dev + u"/driver"_s);
        const QString vendorId = readText(dev + u"/vendor"_s);
        QString vendor, name = pciName(vendorId, readText(dev + u"/device"_s));
        if (driver == u"intel_vpu"_s || vendorId == u"0x8086"_s) {
            vendor = u"Intel"_s;
            if (name.isEmpty()) name = i18n("Intel NPU");
        } else if (driver == u"amdxdna"_s || vendorId == u"0x1022"_s || vendorId == u"0x1002"_s) {
            vendor = u"AMD"_s;
            if (name.isEmpty()) name = i18n("AMD NPU");
        } else if (name.isEmpty()) {
            name = driver.isEmpty() ? a : driver;
        }

        // intel_vpu: the time the NPU was busy since boot (µs)
        double usage = -1;
        const double busy = readNumber(dev + u"/npu_busy_time_us"_s);
        if (busy >= 0) {
            if (m_npuBusy.contains(a)) usage = std::clamp((busy - m_npuBusy.value(a)) / (seconds * 1e6) * 100.0, 0.0, 100.0);
            else usage = 0;
            m_npuBusy.insert(a, busy);
        }
        const QVariantMap old = byId(m_npus, a);
        out << QVariantMap{{u"id"_s, a},
                           {u"name"_s, name},
                           {u"driver"_s, driver},
                           {u"vendor"_s, vendor},
                           {u"usage"_s, usage},
                           {u"frequency"_s, readNumber(dev + u"/npu_current_frequency_mhz"_s)},
                           {u"maxFrequency"_s, readNumber(dev + u"/npu_max_frequency_mhz"_s)},
                           {u"memory"_s, readNumber(dev + u"/npu_memory_utilization"_s)},
                           {u"usageHistory"_s, push(old.value(u"usageHistory"_s).toList(), std::max(0.0, usage))}};
    }
    m_npus = out;
}

// ---- processor facts -------------------------------------------------------------

QVariantMap Sensors::readCpuInfo()
{
    QVariantMap out;
    QString model, flags;
    double mhzFromName = -1;
    for (const QString &l : readText(path(u"/proc/cpuinfo"_s)).split(u'\n')) {
        const QString key = l.section(u':', 0, 0).trimmed(), value = l.section(u':', 1).simplified();
        if (model.isEmpty() && (key == u"model name"_s || key == u"Model"_s || key == u"Hardware"_s)) model = value;
        else if (flags.isEmpty() && (key == u"flags"_s || key == u"Features"_s)) flags = u' ' + value + u' ';
    }
    // "… CPU @ 2.60GHz": the base speed is in the name
    static const QRegularExpression at(u"@\\s*([0-9.]+)\\s*GHz"_s);
    if (const auto m = at.match(model); m.hasMatch()) mhzFromName = m.captured(1).toDouble() * 1000;
    out[u"model"_s] = model;

    const QString cpus = path(u"/sys/devices/system/cpu"_s);
    static const QRegularExpression cpuDir(u"^cpu[0-9]+$"_s);
    QSet<QString> packages, cores, caches;
    double l1 = 0, l2 = 0, l3 = 0;
    bool cacheKnown = false;
    int logical = 0;
    for (const QString &c : entries(cpus, {u"cpu[0-9]*"_s})) {
        if (!cpuDir.match(c).hasMatch()) continue;
        const QString dir = cpus + u'/' + c;
        if (readNumber(dir + u"/online"_s, 1) == 0) continue;
        ++logical;
        const QString package = readText(dir + u"/topology/physical_package_id"_s);
        if (!package.isEmpty()) packages.insert(package);
        QString siblings = readText(dir + u"/topology/core_cpus_list"_s);
        if (siblings.isEmpty()) siblings = readText(dir + u"/topology/thread_siblings_list"_s);
        if (!siblings.isEmpty()) cores.insert(siblings);
        // every cache once: the same level, type and processors share it
        for (const QString &i : entries(dir + u"/cache"_s, {u"index*"_s})) {
            const QString cd = dir + u"/cache/"_s + i;
            const QString level = readText(cd + u"/level"_s), type = readText(cd + u"/type"_s);
            const QString key = level + u'/' + type + u'/' + readText(cd + u"/shared_cpu_list"_s);
            if (level.isEmpty() || caches.contains(key)) continue;
            caches.insert(key);
            const double bytes = cacheBytes(readText(cd + u"/size"_s));
            if (bytes <= 0) continue;
            cacheKnown = true;
            if (level == u"1"_s) l1 += bytes;
            else if (level == u"2"_s) l2 += bytes;
            else if (level == u"3"_s) l3 += bytes;
        }
    }
    out[u"logical"_s] = logical > 0 ? logical : -1;
    out[u"sockets"_s] = packages.isEmpty() ? -1 : int(packages.size());
    out[u"cores"_s] = cores.isEmpty() ? -1 : int(cores.size());
    out[u"l1"_s] = cacheKnown && l1 > 0 ? l1 : -1.0;
    out[u"l2"_s] = cacheKnown && l2 > 0 ? l2 : -1.0;
    out[u"l3"_s] = cacheKnown && l3 > 0 ? l3 : -1.0;

    // base speed: intel_pstate has it; else the model name; maximum: cpufreq
    double base = readNumber(cpus + u"/cpu0/cpufreq/base_frequency"_s) / 1000.0; // kHz → MHz
    if (base <= 0) base = mhzFromName;
    const double max = readNumber(cpus + u"/cpu0/cpufreq/cpuinfo_max_freq"_s) / 1000.0;
    out[u"baseSpeed"_s] = base > 0 ? base / 1000.0 : -1.0; // GHz
    out[u"maxSpeed"_s] = max > 0 ? max / 1000.0 : -1.0;

    QString virt;
    if (!flags.isEmpty()) {
        if (flags.contains(u" vmx "_s)) virt = u"vt-x"_s;
        else if (flags.contains(u" svm "_s)) virt = u"amd-v"_s;
        else virt = u"none"_s;
    }
    out[u"virtualization"_s] = virt;
    out[u"virtualMachine"_s] = flags.contains(u" hypervisor "_s);
    return out;
}

// ---- memory facts ----------------------------------------------------------------

QVariantMap Sensors::readMemoryInfo()
{
    QVariantMap out;
    double memTotal = -1;
    for (const QString &l : readText(path(u"/proc/meminfo"_s)).split(u'\n')) {
        if (l.startsWith(u"MemTotal:"_s)) memTotal = l.section(u':', 1).simplified().section(u' ', 0, 0).toDouble() * 1024;
    }

    // the memory modules: udev's copy of the SMBIOS table (readable by
    // everyone), else the SMBIOS entries themselves (usually root only)
    struct Module {
        double size = 0;
        int speed = -1;
        QString form, type;
    };
    QList<Module> modules;
    int slotCount = -1;
    QMap<int, Module> byIndex;
    for (const QString &l : readText(path(u"/run/udev/data/+dmi:id"_s)).split(u'\n')) {
        static const QRegularExpression re(u"^E:MEMORY_DEVICE_([0-9]+)_([A-Z_]+)=(.*)$"_s);
        if (l.startsWith(u"E:MEMORY_ARRAY_NUM_DEVICES="_s)) {
            slotCount = l.section(u'=', 1).toInt();
            continue;
        }
        const auto m = re.match(l);
        if (!m.hasMatch()) continue;
        Module &mod = byIndex[m.captured(1).toInt()];
        const QString key = m.captured(2), value = m.captured(3).trimmed();
        if (key == u"SIZE"_s) mod.size = value.toDouble();
        else if (key == u"SPEED_MTS"_s && mod.speed < 0) mod.speed = value.toInt();
        else if (key == u"CONFIGURED_SPEED_MTS"_s) mod.speed = value.toInt();
        else if (key == u"FORM_FACTOR"_s) mod.form = value;
        else if (key == u"TYPE"_s) mod.type = value;
    }
    modules = byIndex.values();
    if (modules.isEmpty()) {
        const QString dmi = path(u"/sys/firmware/dmi/entries"_s);
        int count = 0;
        for (const QString &e : entries(dmi, {u"17-*"_s})) {
            const QByteArray raw = readBytes(dmi + u'/' + e + u"/raw"_s);
            if (raw.size() < 0x15) continue; // not readable (root only) or too short
            ++count;
            Module mod;
            const int size = word(raw, 0x0C);
            if (size == 0x7FFF) mod.size = double(dword(raw, 0x1C) & 0x7FFFFFFF) * 1024 * 1024;
            else if (size > 0 && size != 0xFFFF) mod.size = (size & 0x8000) ? double(size & 0x7FFF) * 1024 : double(size) * 1024 * 1024;
            mod.form = formFactor(quint8(raw.at(0x0E)));
            mod.type = memoryType(quint8(raw.at(0x12)));
            int speed = word(raw, 0x20) > 0 && word(raw, 0x20) != 0xFFFF ? word(raw, 0x20) : word(raw, 0x15);
            if (speed == 0xFFFF) speed = int(dword(raw, 0x54));
            mod.speed = speed > 0 ? speed : -1;
            modules << mod;
        }
        if (count > 0) slotCount = count;
    }

    double installed = 0;
    int used = 0, speed = -1;
    QString form, type;
    for (const Module &m : std::as_const(modules)) {
        if (m.size <= 0) continue;
        ++used;
        installed += m.size;
        if (m.speed > 0) speed = speed < 0 ? m.speed : std::min(speed, m.speed);
        if (form.isEmpty()) form = m.form;
        if (type.isEmpty()) type = m.type;
    }
    if (slotCount < 0 && !modules.isEmpty()) slotCount = int(modules.size());

    // without module data: the memory blocks the kernel knows (hot-plug)
    if (installed <= 0) {
        const QString mem = path(u"/sys/devices/system/memory"_s);
        bool ok = false;
        const double block = readText(mem + u"/block_size_bytes"_s).toULongLong(&ok, 16);
        const int blocks = int(entries(mem, {u"memory[0-9]*"_s}).size());
        if (ok && block > 0 && blocks > 0) installed = block * blocks;
    }
    out[u"installed"_s] = installed > 0 ? installed : -1.0;
    out[u"reserved"_s] = installed > 0 && memTotal > 0 && installed >= memTotal ? installed - memTotal : -1.0;
    out[u"speed"_s] = speed;
    out[u"slotsUsed"_s] = used > 0 ? used : -1;
    out[u"slotsTotal"_s] = slotCount > 0 ? slotCount : -1;
    out[u"formFactor"_s] = form == u"Unknown"_s ? QString() : form;
    out[u"type"_s] = type == u"Unknown"_s ? QString() : type;
    return out;
}
