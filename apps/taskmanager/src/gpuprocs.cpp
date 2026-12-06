/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "gpuprocs.h"

#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>

#include <cerrno>
#include <dirent.h>
#include <fcntl.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
// the fd folder is listed again after this many updates (new render
// nodes); in between only the known fds are read
constexpr int kRelist = 5;
// nvidia-smi gets this long before it is given up
constexpr int kNvidiaTimeoutMs = 10000;

const QStringList kPmonArgs = {u"pmon"_s, u"-c"_s, u"1"_s, u"-s"_s, u"u"_s};

// the open DRM fds of a process; false if its fd folder cannot be read
bool drmFds(int pid, QList<int> &out)
{
    const QByteArray dir = "/proc/" + QByteArray::number(pid) + "/fd";
    DIR *d = opendir(dir.constData());
    if (!d) return false;
    char target[64];
    while (dirent *e = readdir(d)) {
        if (e->d_name[0] == '.') continue;
        const QByteArray link = dir + '/' + e->d_name;
        const ssize_t n = readlink(link.constData(), target, sizeof(target) - 1);
        if (n <= 0) continue;
        target[n] = 0;
        if (qstrncmp(target, "/dev/dri/", 9) == 0) out << atoi(e->d_name);
    }
    closedir(d);
    return true;
}

// the whole small file; false with errno set if it cannot be opened
bool readFile(const QByteArray &path, QByteArray &out)
{
    const int fd = ::open(path.constData(), O_RDONLY | O_CLOEXEC);
    if (fd < 0) return false;
    char buf[4096];
    ssize_t n;
    while ((n = ::read(fd, buf, sizeof(buf))) > 0) out.append(buf, n);
    ::close(fd);
    return true;
}

// a number in front of a unit: "123456 ns" → 123456
quint64 leadingNumber(const QByteArray &value)
{
    return value.trimmed().split(' ').value(0).toULongLong();
}
}

GpuProcesses::GpuProcesses(QObject *parent)
    : QObject(parent)
{
    m_clock.start();
    bool nvidiaCard = false;
    static const QRegularExpression card(u"^card[0-9]+$"_s);
    const QStringList cards = QDir(u"/sys/class/drm"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System);
    for (const QString &c : cards) {
        if (!card.match(c).hasMatch()) continue;
        const QString driver = QFileInfo(QFileInfo(u"/sys/class/drm/"_s + c + u"/device/driver"_s).symLinkTarget()).fileName();
        if (driver.isEmpty()) continue;
        if (driver == u"nvidia"_s) nvidiaCard = true;
        // firmware frame buffers have no engines
        else if (driver != u"simpledrm"_s && driver != u"ofdrm"_s && driver != u"vkms"_s) m_fdinfoDrivers = true;
    }
    if (nvidiaCard && !QStandardPaths::findExecutable(u"nvidia-smi"_s).isEmpty()) {
        m_nvidia = new QProcess(this);
        m_nvidia->setStandardErrorFile(QProcess::nullDevice());
        connect(m_nvidia, &QProcess::finished, this, &GpuProcesses::readNvidia);
        m_nvidia->start(u"nvidia-smi"_s, kPmonArgs);
        m_nvidiaStarted.start();
    }
}

GpuProcesses::FdInfo GpuProcesses::parseFdInfo(const QByteArray &text)
{
    FdInfo info;
    for (const QByteArray &line : text.split('\n')) {
        if (!line.startsWith("drm-")) continue;
        const int colon = line.indexOf(':');
        if (colon < 0) continue;
        const QByteArray key = line.left(colon);
        const QByteArray value = line.mid(colon + 1).trimmed();
        if (key == "drm-client-id") info.clientId = QString::fromLatin1(value);
        else if (key == "drm-pdev") info.pdev = QString::fromLatin1(value);
        else if (key.startsWith("drm-engine-capacity-")) info.capacity.insert(QString::fromLatin1(key.mid(20)), std::max(1, value.toInt()));
        else if (key.startsWith("drm-engine-")) info.engineNs.insert(QString::fromLatin1(key.mid(11)), leadingNumber(value));
        else if (key.startsWith("drm-total-cycles-")) info.totalCycles.insert(QString::fromLatin1(key.mid(17)), leadingNumber(value));
        else if (key.startsWith("drm-cycles-")) info.cycles.insert(QString::fromLatin1(key.mid(11)), leadingNumber(value));
    }
    return info;
}

QHash<QString, double> GpuProcesses::engineShares(const FdInfo &before, const FdInfo &after, double wallNs)
{
    QHash<QString, double> out;
    // busy nanoseconds over the time that passed (per engine instance)
    if (wallNs > 0) {
        for (auto it = after.engineNs.cbegin(); it != after.engineNs.cend(); ++it) {
            const auto old = before.engineNs.constFind(it.key());
            if (old == before.engineNs.cend() || it.value() < *old) continue;
            const double capacity = after.capacity.value(it.key(), 1);
            out.insert(it.key(), std::clamp(double(it.value() - *old) / (wallNs * capacity), 0.0, 1.0));
        }
    }
    // xe: busy cycles over all cycles of the engine
    for (auto it = after.cycles.cbegin(); it != after.cycles.cend(); ++it) {
        const auto old = before.cycles.constFind(it.key());
        const auto total = after.totalCycles.constFind(it.key());
        const auto oldTotal = before.totalCycles.constFind(it.key());
        if (old == before.cycles.cend() || total == after.totalCycles.cend() || oldTotal == before.totalCycles.cend()) continue;
        if (it.value() < *old || *total <= *oldTotal) continue;
        out.insert(it.key(), std::clamp(double(it.value() - *old) / double(*total - *oldTotal), 0.0, 1.0));
    }
    return out;
}

QHash<int, double> GpuProcesses::parsePmon(const QByteArray &text, bool *ok)
{
    // # gpu         pid   type     sm    mem    enc    dec    jpg    ofa    command
    // # Idx           #    C/G      %      %      %      %      %      %    name
    //     0    1327701   C+G      5      1      -      -      -      -    kwin_wayland
    QHash<int, double> out;
    int pidColumn = -1;
    QList<int> engines;
    for (const QByteArray &raw : text.split('\n')) {
        const QByteArray line = raw.simplified();
        if (line.isEmpty()) continue;
        if (line.startsWith('#')) {
            const QList<QByteArray> head = line.mid(1).trimmed().split(' ');
            if (pidColumn < 0 && head.contains("pid")) {
                pidColumn = head.indexOf("pid");
                // the engines; "mem" is the memory bandwidth, not an engine
                for (const char *e : {"sm", "enc", "dec", "jpg", "ofa"}) {
                    if (head.contains(e)) engines << head.indexOf(e);
                }
            }
            continue;
        }
        if (pidColumn < 0) continue;
        const QList<QByteArray> f = line.split(' ');
        bool pidOk = false;
        const int pid = f.value(pidColumn).toInt(&pidOk);
        if (!pidOk || pid <= 0) continue;
        // "-": no sample in this period, i.e. idle
        double busiest = 0;
        for (int c : std::as_const(engines)) busiest = std::max(busiest, f.value(c).toDouble());
        // one line per card: the busiest card counts
        out[pid] = std::max(out.value(pid, 0.0), std::min(100.0, busiest));
    }
    if (ok) *ok = pidColumn >= 0 && !engines.isEmpty();
    return out;
}

double GpuProcesses::fromFdinfo(const Proc &p, QHash<QString, Client> &clients, QSet<QString> &seen, bool &sawCounters)
{
    Fds &f = m_fds[p.pid];
    if (f.start != p.start || f.age >= kRelist) {
        f.start = p.start;
        f.age = 0;
        f.fds.clear();
        f.readable = drmFds(p.pid, f.fds);
    }
    ++f.age;
    if (!f.readable) return -1;

    const QByteArray base = "/proc/" + QByteArray::number(p.pid) + "/fdinfo/";
    QHash<QString, double> busy; // "pdev/engine" → share, all clients together
    bool firstReading = false;
    for (int fd : std::as_const(f.fds)) {
        QByteArray text;
        if (!readFile(base + QByteArray::number(fd), text)) {
            if (errno == ENOENT) continue; // closed since
            return -1;
        }
        const qint64 now = m_clock.nsecsElapsed();
        const FdInfo info = parseFdInfo(text);
        if (info.clientId.isEmpty() || !info.hasCounters()) continue;
        sawCounters = true;
        // dup()ed and inherited fds: the same client, counted once
        const QString client = info.pdev + u'/' + info.clientId;
        if (seen.contains(client)) continue;
        seen.insert(client);
        const QString key = u"%1/%2/"_s.arg(p.pid).arg(p.start) + client;
        const auto prev = m_clients.constFind(key);
        clients.insert(key, {info, now});
        if (prev == m_clients.cend()) {
            firstReading = true;
            continue;
        }
        const QHash<QString, double> shares = engineShares(prev->info, info, double(now - prev->time));
        for (auto it = shares.cbegin(); it != shares.cend(); ++it) busy[info.pdev + u'/' + it.key()] += it.value();
    }
    if (firstReading) return -1;
    double busiest = 0;
    for (double b : std::as_const(busy)) busiest = std::max(busiest, b);
    return std::min(100.0, busiest * 100.0);
}

void GpuProcesses::update(QList<Proc> &procs, int intervalMs)
{
    QHash<int, double> fdinfo;
    bool fdinfoOk = false;
    if (m_fdinfoDrivers) {
        QHash<QString, Client> clients;
        QSet<QString> seen;
        QSet<int> alive;
        for (const Proc &p : std::as_const(procs)) {
            alive.insert(p.pid);
            fdinfo.insert(p.pid, fromFdinfo(p, clients, seen, fdinfoOk));
        }
        m_clients = clients;
        for (auto it = m_fds.begin(); it != m_fds.end();) {
            if (alive.contains(it.key())) ++it;
            else it = m_fds.erase(it);
        }
        // no client anywhere had counters: the driver (or kernel) does not
        // report them, so a 0 would be invented
        m_fdinfoWorks = fdinfoOk;
    }

    if (m_nvidia) startNvidia(intervalMs);
    // an answer stays valid until the next one is due, plus some slack
    const bool nvidiaOk = m_nvidia && m_nvidiaOk && m_nvidiaAnswered.isValid()
        && m_nvidiaAnswered.elapsed() < nvidiaGap(intervalMs) + m_nvidiaDuration + 2LL * intervalMs + 1000;

    for (Proc &p : procs) {
        if (!available()) {
            p.gpu = -1;
            continue;
        }
        double usage = 0;
        bool known = true;
        if (m_fdinfoDrivers) {
            const double f = fdinfo.value(p.pid, -1);
            if (!m_fdinfoWorks || f < 0) known = false;
            else usage = std::max(usage, f);
        }
        if (m_nvidia) {
            // pmon lists every process with a context on the card; one
            // that is not listed does not use it
            if (!nvidiaOk) known = false;
            else usage = std::max(usage, m_nvidiaUsage.value(p.pid, 0.0));
        }
        p.gpu = known ? usage : -1;
    }
}

qint64 GpuProcesses::nvidiaGap(int intervalMs) const
{
    // not more often than the updates, and rarely when it is slow (the
    // first call takes seconds while the driver starts up, a sleeping card
    // wakes up), but at least every 10 s
    return std::clamp<qint64>(4 * m_nvidiaDuration, intervalMs - 100, std::max(intervalMs, 10000));
}

void GpuProcesses::startNvidia(int intervalMs)
{
    if (m_nvidia->state() != QProcess::NotRunning) {
        if (m_nvidiaStarted.elapsed() > kNvidiaTimeoutMs) {
            m_nvidia->kill();
            m_nvidiaOk = false;
        }
        return;
    }
    if (m_nvidiaStarted.isValid() && m_nvidiaStarted.elapsed() < nvidiaGap(intervalMs)) return;
    m_nvidia->start(u"nvidia-smi"_s, kPmonArgs);
    m_nvidiaStarted.start();
}

void GpuProcesses::readNvidia()
{
    m_nvidiaDuration = m_nvidiaStarted.elapsed();
    bool ok = false;
    const QHash<int, double> usage = parsePmon(m_nvidia->readAllStandardOutput(), &ok);
    m_nvidiaOk = ok && m_nvidia->exitStatus() == QProcess::NormalExit && m_nvidia->exitCode() == 0;
    if (m_nvidiaOk) {
        m_nvidiaUsage = usage;
        m_nvidiaAnswered.start();
    }
}
