/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "procscan.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace
{
QByteArray readAll(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return f.readAll();
}

// "MemTotal:  65630000 kB" → bytes
qint64 kbValue(const QByteArray &line)
{
    const QList<QByteArray> parts = line.simplified().split(' ');
    return parts.size() >= 2 ? parts.at(1).toLongLong() * 1024 : 0;
}

// systemd escapes characters in unit names: "a\x2db" → "a-b"
QString unescape(const QString &unit)
{
    if (!unit.contains(u"\\x"_s)) return unit;
    QByteArray out;
    const QByteArray in = unit.toUtf8();
    for (int i = 0; i < in.size(); ++i) {
        if (in.at(i) == '\\' && i + 3 < in.size() && in.at(i + 1) == 'x') {
            bool ok = false;
            const int c = in.mid(i + 2, 2).toInt(&ok, 16);
            if (ok) {
                out += char(c);
                i += 3;
                continue;
            }
        }
        out += in.at(i);
    }
    return QString::fromUtf8(out);
}

// the innermost "app-…" part of the cgroup path, else its last part
QString unitFromCgroup(const QByteArray &cgroup)
{
    const QString path = QString::fromUtf8(cgroup.trimmed()).section(u':', 2);
    const QStringList parts = path.split(u'/', Qt::SkipEmptyParts);
    for (auto it = parts.crbegin(); it != parts.crend(); ++it) {
        if (it->startsWith(u"app-"_s)) return unescape(*it);
    }
    return parts.isEmpty() ? QString() : unescape(parts.last());
}


// read_bytes + write_bytes of /proc/<pid>/io, -1 if it cannot be read
qint64 readIo(const QString &path)
{
    const QByteArray io = readAll(path);
    if (io.isEmpty()) return -1;
    qint64 sum = 0;
    int found = 0;
    for (const QByteArray &l : io.split('\n')) {
        if (l.startsWith("read_bytes:") || l.startsWith("write_bytes:")) {
            sum += l.mid(l.indexOf(':') + 1).trimmed().toLongLong();
            ++found;
        }
    }
    return found == 2 ? sum : -1;
}
}

MemInfo readMemInfo()
{
    MemInfo m;
    const QList<QByteArray> lines = readAll(u"/proc/meminfo"_s).split('\n');
    for (const QByteArray &l : lines) {
        if (l.startsWith("MemTotal:")) m.total = kbValue(l);
        else if (l.startsWith("MemAvailable:")) m.available = kbValue(l);
        else if (l.startsWith("SwapTotal:")) m.swapTotal = kbValue(l);
        else if (l.startsWith("SwapFree:")) m.swapFree = kbValue(l);
        else if (l.startsWith("Cached:")) m.cached = kbValue(l);
    }
    return m;
}

QString appIdFromUnit(const QString &unit)
{
    if (!unit.startsWith(u"app-"_s)) return {};
    QString id = unit.mid(4);
    if (id.startsWith(u"flatpak-"_s)) id = id.mid(8);
    // "name@random.service", "name-12345.scope", "name.service"
    static const QRegularExpression tail(u"(@[^.]*)?(-[0-9]+)?\\.(scope|service)$"_s);
    id.remove(tail);
    // a launcher in front ("app-dbus-:1.2-org.kde.foo") is not part of the id
    static const QRegularExpression launcher(u"^(dbus-:[0-9.]+-|gnome-|kde-)"_s);
    id.remove(launcher);
    // "ai.example.desktop-123.scope": the id sometimes keeps ".desktop"
    if (id.endsWith(u".desktop"_s)) id.chop(8);
    return id;
}

ProcScanner::ProcScanner()
{
    quint64 d = 0;
    readCpu(d);
}

void ProcScanner::readCpu(quint64 &allDelta)
{
    const QList<QByteArray> lines = readAll(u"/proc/stat"_s).split('\n');
    QList<quint64> totals, idles;
    for (const QByteArray &l : lines) {
        if (!l.startsWith("cpu")) break;
        const QList<QByteArray> f = l.simplified().split(' ');
        quint64 total = 0;
        for (int i = 1; i < f.size() && i <= 8; ++i) total += f.at(i).toULongLong(); // without guest time (already in user)
        const quint64 idle = f.value(4).toULongLong() + f.value(5).toULongLong();
        totals << total;
        idles << idle;
    }
    if (totals.isEmpty()) return;
    m_cores = std::max<int>(1, totals.size() - 1);
    if (m_lastTotal.size() == totals.size()) {
        allDelta = totals.at(0) - m_lastTotal.at(0);
        auto load = [&](int i) {
            const quint64 dt = totals.at(i) - m_lastTotal.at(i);
            const quint64 di = idles.at(i) - m_lastIdle.at(i);
            return dt > 0 ? std::clamp(100.0 * double(dt - std::min(di, dt)) / double(dt), 0.0, 100.0) : 0.0;
        };
        m_cpuTotal = load(0);
        m_cpuCores.clear();
        for (int i = 1; i < totals.size(); ++i) m_cpuCores << load(i);
    }
    m_lastTotal = totals;
    m_lastIdle = idles;
}

QList<Proc> ProcScanner::scan()
{
    quint64 allDelta = 0;
    readCpu(allDelta);
    const double seconds = m_clock.isValid() ? m_clock.restart() / 1000.0 : 0;
    if (!m_clock.isValid()) m_clock.start();

    QList<Proc> out;
    QHash<int, Prev> next;
    const QStringList pids = QDir(u"/proc"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    out.reserve(pids.size());
    for (const QString &p : pids) {
        bool ok = false;
        const int pid = p.toInt(&ok);
        if (!ok) continue;
        const QString base = u"/proc/"_s + p;
        const QByteArray stat = readAll(base + u"/stat"_s);
        // "pid (comm) state ppid …": comm may contain spaces and parentheses
        const int open = stat.indexOf('('), close = stat.lastIndexOf(')');
        if (open < 0 || close < open) continue;
        const QList<QByteArray> f = stat.mid(close + 2).split(' ');
        if (f.size() < 20) continue;
        Proc pr;
        pr.pid = pid;
        pr.ppid = f.at(1).toInt();
        pr.state = f.at(0).isEmpty() ? 0 : f.at(0).at(0);
        // kernel threads are not programs
        if (pid == 2 || pr.ppid == 2) continue;
        const QString comm = QString::fromUtf8(stat.mid(open + 1, close - open - 1));
        const quint64 ticks = f.at(11).toULongLong() + f.at(12).toULongLong();
        const quint64 start = f.at(19).toULongLong();
        pr.threads = f.at(17).toInt();
        pr.nice = f.at(16).toInt();
        pr.policy = f.value(38).toInt();
        pr.start = start;

        const auto it = m_prev.constFind(pid);
        if (it != m_prev.cend() && it->start == start && allDelta > 0 && ticks >= it->ticks) {
            // share of the whole machine (all cores together = 100 %)
            pr.cpu = std::min(100.0, 100.0 * double(ticks - it->ticks) / double(allDelta));
        }
        Prev now{ticks, start, -1};
        if (m_diskRates) {
            // bytes that really went to or came from storage, not rchar/wchar:
            // those also count pipes, sockets and reads served from the page
            // cache, so they would show a busy "disk" for a chat app. Only
            // the owner (or root) may read the file; otherwise it stays -1.
            now.io = readIo(base + u"/io"_s);
            if (now.io >= 0 && it != m_prev.cend() && it->start == start && it->io >= 0 && seconds > 0) {
                pr.disk = double(std::max<qint64>(0, now.io - it->io)) / seconds;
            }
        }
        next.insert(pid, now);

        const QList<QByteArray> status = readAll(base + u"/status"_s).split('\n');
        for (const QByteArray &l : status) {
            if (l.startsWith("Uid:")) pr.uid = l.simplified().split(' ').value(1).toUInt();
            else if (l.startsWith("RssAnon:")) pr.memory = kbValue(l);
        }

        QByteArray cmd = readAll(base + u"/cmdline"_s);
        if (cmd.endsWith('\0')) cmd.chop(1);
        const QList<QByteArray> args = cmd.split('\0');
        pr.command = QString::fromUtf8(cmd).replace(QChar(0), u' ');
        // comm is cut to 15 characters; argv[0] has the full name
        const QString arg0 = QFileInfo(QString::fromUtf8(args.value(0))).fileName();
        pr.name = !arg0.isEmpty() && arg0.startsWith(comm) ? arg0 : comm;

        const QByteArray cgroup = readAll(base + u"/cgroup"_s);
        auto cached = m_unitCache.constFind(QString::fromUtf8(cgroup));
        if (cached == m_unitCache.cend()) {
            cached = m_unitCache.insert(QString::fromUtf8(cgroup), unitFromCgroup(cgroup));
        }
        pr.unit = *cached;
        pr.appId = appIdFromUnit(pr.unit);
        out << pr;
    }
    m_prev = next;
    if (m_unitCache.size() > 4000) m_unitCache.clear();
    return out;
}
