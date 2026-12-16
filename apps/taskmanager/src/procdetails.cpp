/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "procdetails.h"
#include "procscan.h"

#include <KFormat>
#include <KLocalizedString>

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QSet>

#include <pwd.h>
#include <sched.h>
#include <sys/syscall.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
QByteArray readAll(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return f.readAll();
}

// the fields of /proc/<pid>/stat after "(comm)", numbered as in proc(5) (3 = state)
QList<QByteArray> statFields(int pid, QString *comm = nullptr)
{
    const QByteArray stat = readAll(u"/proc/%1/stat"_s.arg(pid));
    const int open = stat.indexOf('('), close = stat.lastIndexOf(')');
    if (open < 0 || close < open) return {};
    if (comm) *comm = QString::fromUtf8(stat.mid(open + 1, close - open - 1));
    return QList<QByteArray>{QByteArray(), QByteArray(), QByteArray()} + stat.mid(close + 2).trimmed().split(' ');
}

// "VmRSS:  1234 kB" → bytes, -1 if missing
qint64 statusBytes(const QList<QByteArray> &lines, const char *name)
{
    for (const QByteArray &l : lines) {
        if (l.startsWith(name)) return l.mid(qstrlen(name)).simplified().split(' ').value(0).toLongLong() * 1024;
    }
    return -1;
}

QString userName(uint uid)
{
    struct passwd pw;
    struct passwd *result = nullptr;
    char buf[1024];
    if (getpwuid_r(uid, &pw, buf, sizeof buf, &result) == 0 && result) return QString::fromLocal8Bit(pw.pw_name);
    return QString::number(uid);
}

QString stateText(char s)
{
    switch (s) {
    case 'R': return i18nc("process state", "Running");
    case 'S': return i18nc("process state", "Sleeping");
    case 'D': return i18nc("process state", "Waiting for the disk");
    case 'T': return i18nc("process state", "Stopped (paused)");
    case 't': return i18nc("process state", "Stopped by a debugger");
    case 'Z': return i18nc("process state", "Zombie (ended, not yet collected)");
    case 'I': return i18nc("process state", "Idle");
    case 'X': return i18nc("process state", "Dead");
    }
    return QString(QChar::fromLatin1(s));
}

int ioprioGet(int pid)
{
    // IOPRIO_WHO_PROCESS = 1
    return int(syscall(SYS_ioprio_get, 1, pid));
}

QVariantMap row(const QString &id, const QString &label, const QString &value)
{
    return {{u"id"_s, id}, {u"label"_s, label}, {u"value"_s, value}, {u"available"_s, !value.isEmpty()}};
}
}

namespace ProcDetails
{
int ioLevelOf(int nice)
{
    return std::clamp((nice + 20) / 5, 0, 7);
}

Priority priority(int pid)
{
    Priority p;
    const QList<QByteArray> f = statFields(pid);
    if (f.size() < 42) return p;
    p.valid = true;
    p.nice = f.at(19).toInt();
    p.policy = f.at(41).toInt();
    const int io = ioprioGet(pid);
    if (io >= 0) {
        p.ioClass = io >> 13;
        p.ioLevel = io & 0x1fff;
        if (p.ioClass == IoNone) p.ioLevel = ioLevelOf(p.nice);
    }
    return p;
}

QList<int> threads(int pid)
{
    QList<int> out;
    const QStringList tasks = QDir(u"/proc/%1/task"_s.arg(pid)).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &t : tasks) {
        bool ok = false;
        const int tid = t.toInt(&ok);
        if (ok) out << tid;
    }
    if (!out.contains(pid)) out.prepend(pid);
    return out;
}

QString policyName(int policy)
{
    switch (policy) {
    case SCHED_OTHER: return i18nc("CPU scheduling policy", "Normal");
    case SCHED_BATCH: return i18nc("CPU scheduling policy", "Batch");
    case SCHED_IDLE: return i18nc("CPU scheduling policy", "Idle");
    case SCHED_FIFO: return i18nc("CPU scheduling policy", "Realtime (first in, first out)");
    case SCHED_RR: return i18nc("CPU scheduling policy", "Realtime (round robin)");
    }
    return QString::number(policy);
}

QString priorityText(int nice, int policy)
{
    if (policy == SCHED_IDLE) return i18nc("process priority", "Idle");
    if (policy == SCHED_FIFO || policy == SCHED_RR) return i18nc("process priority", "Realtime");
    QString t;
    if (nice <= -15) t = i18nc("process priority", "Very high");
    else if (nice <= -5) t = i18nc("process priority", "High");
    else if (nice < 0) t = i18nc("process priority", "Above normal");
    else if (nice == 0) t = i18nc("process priority", "Normal");
    else if (nice < 10) t = i18nc("process priority", "Below normal");
    else if (nice < 19) t = i18nc("process priority", "Low");
    else t = i18nc("process priority", "Lowest");
    if (policy == SCHED_BATCH) t = i18nc("priority and the batch policy", "%1 (batch)", t);
    return t;
}

QString ioText(int ioClass, int ioLevel)
{
    switch (ioClass) {
    case IoNone: return i18nc("I/O priority", "Best effort %1 (from the nice value)", ioLevel);
    case IoRealtime: return i18nc("I/O priority", "Realtime %1", ioLevel);
    case IoBestEffort: return i18nc("I/O priority", "Best effort %1", ioLevel);
    case IoIdle: return i18nc("I/O priority", "Idle");
    }
    return {};
}

QVariantMap read(int pid)
{
    QVariantMap out;
    QString comm;
    const QList<QByteArray> f = statFields(pid, &comm);
    out[u"pid"_s] = pid;
    if (f.size() < 42) {
        out[u"gone"_s] = true;
        return out;
    }
    const QString base = u"/proc/%1"_s.arg(pid);
    const QList<QByteArray> status = readAll(base + u"/status"_s).split('\n');
    uint uid = 0;
    for (const QByteArray &l : status) {
        if (l.startsWith("Uid:")) uid = l.simplified().split(' ').value(1).toUInt();
    }
    const KFormat format;
    const QLocale locale;
    const long tick = sysconf(_SC_CLK_TCK);
    auto bytes = [&](qint64 b) { return b < 0 ? QString() : format.formatByteSize(double(b)); };

    // ---- the process ----
    QByteArray cmd = readAll(base + u"/cmdline"_s);
    if (cmd.endsWith('\0')) cmd.chop(1);
    const QString command = QString::fromUtf8(cmd).replace(QChar(0), u' ');
    const QString exe = QFileInfo(base + u"/exe"_s).symLinkTarget();
    const QString cwd = QFileInfo(base + u"/cwd"_s).symLinkTarget();
    const int ppid = f.at(4).toInt();
    QString parentName;
    if (ppid > 0) statFields(ppid, &parentName);

    // started: boot time + start ticks
    qint64 btime = 0;
    for (const QByteArray &l : readAll(u"/proc/stat"_s).split('\n')) {
        if (l.startsWith("btime ")) btime = l.mid(6).trimmed().toLongLong();
    }
    const QDateTime started = QDateTime::fromSecsSinceEpoch(btime + qint64(f.at(22).toULongLong() / quint64(tick)));
    const qint64 runMs = std::max<qint64>(0, started.msecsTo(QDateTime::currentDateTime()));

    out[u"ppid"_s] = ppid;
    out[u"name"_s] = comm;
    out[u"command"_s] = command;
    out[u"exe"_s] = exe;
    out[u"cwd"_s] = cwd;
    out[u"uid"_s] = uid;

    QVariantList proc;
    proc << row(u"pid"_s, i18n("Process ID"), QString::number(pid));
    proc << row(u"ppid"_s, i18n("Parent process"),
                ppid > 0 ? i18nc("parent process: name and id", "%1 (%2)", parentName, QString::number(ppid)) : i18nc("no parent process", "None (started by the kernel)"));
    proc << row(u"user"_s, i18n("User"), userName(uid));
    proc << row(u"command"_s, i18n("Command line"), command.isEmpty() ? QString() : command);
    proc << row(u"exe"_s, i18n("Program file"), exe);
    proc << row(u"cwd"_s, i18n("Working folder"), cwd);
    proc << row(u"start"_s, i18n("Started"), locale.toString(started, QLocale::ShortFormat));
    proc << row(u"runtime"_s, i18n("Running for"), format.formatSpelloutDuration(quint64(runMs)));

    // ---- state and priority ----
    const Priority pr = priority(pid);
    QVariantList state;
    state << row(u"state"_s, i18n("State"), stateText(f.at(3).isEmpty() ? '?' : f.at(3).at(0)));
    state << row(u"threads"_s, i18n("Threads"), QString::number(f.at(20).toInt()));
    state << row(u"nice"_s, i18n("Nice value"), QString::number(pr.nice));
    state << row(u"priority"_s, i18n("Priority"), i18nc("priority name and kernel value", "%1 (kernel %2)", priorityText(pr.nice, pr.policy), f.at(18).toInt()));
    state << row(u"policy"_s, i18n("CPU scheduling"), policyName(pr.policy));
    state << row(u"io"_s, i18n("I/O priority"), pr.ioClass < 0 ? QString() : ioText(pr.ioClass, pr.ioLevel));

    // ---- resources ----
    const quint64 cpuTicks = f.at(14).toULongLong() + f.at(15).toULongLong();
    const QList<QByteArray> rollup = readAll(base + u"/smaps_rollup"_s).split('\n');
    const qint64 shared = [&] {
        const qint64 file = statusBytes(status, "RssFile:"), shmem = statusBytes(status, "RssShmem:");
        return file < 0 && shmem < 0 ? qint64(-1) : std::max<qint64>(0, file) + std::max<qint64>(0, shmem);
    }();
    QString readText, writeText;
    for (const QByteArray &l : readAll(base + u"/io"_s).split('\n')) {
        if (l.startsWith("read_bytes:")) readText = bytes(l.mid(11).trimmed().toLongLong());
        else if (l.startsWith("write_bytes:")) writeText = bytes(l.mid(12).trimmed().toLongLong());
    }
    // open files and network connections: the sockets of the process that
    // its network namespace lists as TCP or UDP
    QString filesText, socketsText;
    // (only the owner may list them)
    const QString fdPath = base + u"/fd"_s;
    if (::access(QFile::encodeName(fdPath).constData(), R_OK | X_OK) == 0) {
        const QStringList fds = QDir(fdPath).entryList(QDir::AllEntries | QDir::System | QDir::Hidden | QDir::NoDotAndDotDot);
        QSet<QByteArray> inodes;
        for (const QString &fd : fds) {
            char target[256];
            const ssize_t n = ::readlink(QFile::encodeName(fdPath + u'/' + fd).constData(), target, sizeof target - 1);
            if (n <= 0) continue;
            const QByteArray t(target, int(n));
            if (t.startsWith("socket:[")) inodes.insert(t.mid(8, t.size() - 9));
        }
        int connections = 0;
        for (const char *table : {"tcp", "tcp6", "udp", "udp6"}) {
            const QList<QByteArray> lines = readAll(base + u"/net/"_s + QLatin1String(table)).split('\n');
            for (int i = 1; i < lines.size(); ++i) {
                const QList<QByteArray> c = lines.at(i).simplified().split(' ');
                if (c.size() > 9 && inodes.contains(c.at(9))) ++connections;
            }
        }
        filesText = QString::number(fds.size());
        socketsText = QString::number(connections);
    }
    QVariantList res;
    res << row(u"cputime"_s, i18n("Processor time"), format.formatDuration(quint64(cpuTicks * 1000 / quint64(tick))));
    res << row(u"rss"_s, i18n("Memory in use (RSS)"), bytes(statusBytes(status, "VmRSS:")));
    res << row(u"pss"_s, i18n("Its share of shared memory (PSS)"), bytes(statusBytes(rollup, "Pss:")));
    res << row(u"shared"_s, i18n("Shared memory"), bytes(shared));
    res << row(u"swap"_s, i18n("Swap"), bytes(statusBytes(status, "VmSwap:")));
    res << row(u"read"_s, i18n("Read from disk"), readText);
    res << row(u"write"_s, i18n("Written to disk"), writeText);
    res << row(u"files"_s, i18n("Open files"), filesText);
    res << row(u"sockets"_s, i18n("Network connections"), socketsText);

    // ---- where it belongs ----
    const QByteArray cgroup = readAll(base + u"/cgroup"_s).trimmed();
    const QString cgroupPath = QString::fromUtf8(cgroup).section(u':', 2);
    QString unit;
    for (const QString &part : cgroupPath.split(u'/', Qt::SkipEmptyParts)) {
        if (part.endsWith(u".service"_s) || part.endsWith(u".scope"_s)) unit = part;
    }
    QString flatpak;
    for (const QByteArray &l : readAll(base + u"/root/.flatpak-info"_s).split('\n')) {
        if (l.startsWith("name=")) {
            flatpak = QString::fromUtf8(l.mid(5));
            break;
        }
    }
    if (flatpak.isEmpty() && unit.startsWith(u"app-flatpak-"_s)) flatpak = appIdFromUnit(unit);
    QString container;
    for (const QByteArray &l : readAll(base + u"/root/run/.containerenv"_s).split('\n')) {
        if (l.startsWith("name=")) container = QString::fromUtf8(l.mid(5)).remove(u'"');
    }
    if (container.isEmpty()) {
        if (cgroupPath.contains(u"libpod-"_s)) container = i18nc("container kind", "Podman container");
        else if (cgroupPath.contains(u"docker-"_s)) container = i18nc("container kind", "Docker container");
        else if (cgroupPath.contains(u"machine.slice"_s)) container = i18nc("container kind", "Virtual machine or container");
    }
    const QString none = i18nc("does not belong to one", "None");
    QVariantList belongs;
    belongs << row(u"cgroup"_s, i18n("Control group"), cgroupPath);
    belongs << row(u"unit"_s, i18n("Systemd unit"), unit);
    // a Flatpak app or container: "None" is known for sure only when the
    // root of the process may be read
    const bool rootReadable = QFileInfo(base + u"/root/."_s).isReadable();
    belongs << row(u"flatpak"_s, i18n("Flatpak app"), !flatpak.isEmpty() ? flatpak : rootReadable ? none : QString());
    belongs << row(u"container"_s, i18n("Container"), !container.isEmpty() ? container : rootReadable ? none : QString());

    out[u"sections"_s] = QVariantList{
        QVariantMap{{u"title"_s, i18nc("details section", "Process")}, {u"rows"_s, proc}},
        QVariantMap{{u"title"_s, i18nc("details section", "State and priority")}, {u"rows"_s, state}},
        QVariantMap{{u"title"_s, i18nc("details section", "Resources")}, {u"rows"_s, res}},
        QVariantMap{{u"title"_s, i18nc("details section", "Belongs to")}, {u"rows"_s, belongs}},
    };
    return out;
}

QString environment(int pid)
{
    QByteArray env = readAll(u"/proc/%1/environ"_s.arg(pid));
    if (env.endsWith('\0')) env.chop(1);
    QStringList lines = QString::fromLocal8Bit(env).split(QChar(0), Qt::SkipEmptyParts);
    lines.sort();
    return lines.join(u'\n');
}
}
