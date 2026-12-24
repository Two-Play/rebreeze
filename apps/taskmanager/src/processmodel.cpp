/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "processmodel.h"
#include "procdetails.h"
#include "testhooks.h"

#include <KLazyLocalizedString>
#include <KLocalizedString>

#include <QCollator>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>

#include <cerrno>
#include <csignal>
#include <sched.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QStringList kSections = {u"apps"_s, u"background"_s, u"system"_s};

// for sorting by priority: the nice value; the idle policy below all, batch a little lower
double rankOf(const Proc &p)
{
    if (p.policy == SCHED_IDLE) return 100;
    if (p.policy == SCHED_FIFO || p.policy == SCHED_RR) return -100;
    return p.nice + (p.policy == SCHED_BATCH ? 0.5 : 0);
}

// units that hold unrelated processes: every process stands on its own
bool looseUnit(const QString &unit)
{
    return unit.isEmpty() || unit == u"init.scope"_s || unit.startsWith(u"session-"_s) || unit.endsWith(u".slice"_s)
        || unit == u"user@"_s || unit.startsWith(u"user@"_s);
}
}

ProcessModel::ProcessModel(QObject *parent)
    : QAbstractListModel(parent)
    , m_uid(getuid())
{
    // other users' processes start folded away
    m_expanded.insert(u"section:apps"_s);
    m_expanded.insert(u"section:background"_s);
}

int ProcessModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant ProcessModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size()) return {};
    const Row &r = m_rows.at(index.row());
    switch (role) {
    case KindRole: return r.kind;
    case KeyRole: return r.key;
    case NameRole: return r.name;
    case IconRole: return r.icon;
    case CpuRole: return r.cpu;
    case MemoryRole: return double(r.memory);
    case CountRole: return r.count;
    case ExpandedRole: return r.expanded;
    case DepthRole: return r.depth;
    case OwnRole: return r.own;
    case DetailRole: return r.detail;
    case PidRole: return r.pid;
    case SectionRole: return r.section;
    case DiskRole: return r.disk;
    case GpuRole: return r.gpu;
    case StoppedRole: return r.stopped;
    case NiceRole: return r.nice;
    case PriorityRole: return r.priority;
    }
    return {};
}

QHash<int, QByteArray> ProcessModel::roleNames() const
{
    return {{KindRole, "kind"}, {KeyRole, "key"}, {NameRole, "name"}, {IconRole, "iconName"}, {CpuRole, "cpu"},
            {MemoryRole, "memory"}, {CountRole, "count"}, {ExpandedRole, "expanded"}, {DepthRole, "depth"},
            {OwnRole, "own"}, {DetailRole, "detail"}, {PidRole, "pid"}, {SectionRole, "section"},
            {DiskRole, "disk"}, {GpuRole, "gpu"}, {StoppedRole, "stopped"}, {NiceRole, "nice"}, {PriorityRole, "priority"}};
}

void ProcessModel::setFilter(const QString &f)
{
    if (m_filter == f) return;
    m_filter = f;
    Q_EMIT filterChanged();
    rebuild();
}

void ProcessModel::setSortKey(const QString &k)
{
    if (m_sortKey == k) return;
    m_sortKey = k;
    // numbers: largest first, names: A to Z
    m_descending = k != u"name"_s;
    Q_EMIT sortChanged();
    rebuild();
}

void ProcessModel::setDescending(bool d)
{
    if (m_descending == d) return;
    m_descending = d;
    Q_EMIT sortChanged();
    rebuild();
}

void ProcessModel::update(const QList<Proc> &procs)
{
    m_procs = procs;
    m_index.clear();
    for (int i = 0; i < m_procs.size(); ++i) m_index.insert(m_procs.at(i).pid, i);
    rebuild();
}

void ProcessModel::toggleExpanded(const QString &key)
{
    if (!m_expanded.remove(key)) m_expanded.insert(key);
    rebuild();
}

int ProcessModel::countOf(const QString &key) const
{
    if (key.startsWith(u"pid:"_s)) return QFileInfo::exists(u"/proc/"_s + key.mid(4)) ? 1 : 0;
    return m_pidsOf.value(key).size();
}

// state letter and start time of /proc/<pid>/stat, read now; false: no such process
static bool statNow(int pid, char *state, quint64 *start)
{
    QFile f(u"/proc/%1/stat"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return false;
    const QByteArray stat = f.readAll();
    const int close = stat.lastIndexOf(')'); // the name may hold blanks and brackets
    if (close < 0) return false;
    const QList<QByteArray> fields = stat.mid(close + 2).split(' ');
    if (fields.size() < 20) return false;
    *state = fields.at(0).isEmpty() ? 0 : fields.at(0).at(0);
    *start = fields.at(19).toULongLong(); // field 22: starttime
    return true;
}

bool ProcessModel::samePid(int pid) const
{
    char state = 0;
    quint64 start = 0;
    if (!statNow(pid, &state, &start)) return false;
    const auto it = m_index.constFind(pid);
    // not in the last reading: nothing to compare with
    if (it == m_index.cend() || m_procs.at(*it).start == 0) return true;
    return m_procs.at(*it).start == start;
}

int ProcessModel::aliveCount(const QString &key) const
{
    int alive = 0;
    for (int pid : pidsOfKey(key)) {
        if (pid == getpid()) continue;
        char state = 0;
        quint64 start = 0;
        // gone, or only waiting for its parent to collect it (zombie, dead)
        if (!statNow(pid, &state, &start) || state == 'Z' || state == 'X') continue;
        // the number went to another process since: the one asked about has ended
        if (!samePid(pid)) continue;
        ++alive;
    }
    return alive;
}

int ProcessModel::indexOf(const QString &key) const
{
    for (int i = 0; i < m_rows.size(); ++i) {
        if (m_rows.at(i).key == key) return i;
    }
    return -1;
}

QList<int> ProcessModel::pidsOfKey(const QString &key) const
{
    if (key.startsWith(u"pid:"_s)) {
        bool ok = false;
        const int pid = key.mid(4).toInt(&ok);
        return ok && pid > 0 ? QList<int>{pid} : QList<int>{};
    }
    return m_pidsOf.value(key);
}

void ProcessModel::applyRows(const QList<Row> &rows)
{
    QHash<QString, int> wanted; // key → new place
    wanted.reserve(rows.size());
    for (int i = 0; i < rows.size(); ++i) wanted.insert(rows.at(i).key, i);

    // 1. remove what is gone, from the end, in runs
    for (int i = m_rows.size() - 1; i >= 0;) {
        if (wanted.contains(m_rows.at(i).key)) {
            --i;
            continue;
        }
        int first = i;
        while (first > 0 && !wanted.contains(m_rows.at(first - 1).key)) --first;
        beginRemoveRows({}, first, i);
        m_rows.remove(first, i - first + 1);
        endRemoveRows();
        i = first - 1;
    }

    // 2. the rows that stay, in their new order: moved one by one. Not as a
    // layout change: the QML views (QQmlDelegateModel) take a layoutChanged
    // without a sort hint for a reset, and the list jumps to the top and
    // forgets its items (the selected line could not be kept in place)
    QHash<QString, int> have;
    for (int i = 0; i < m_rows.size(); ++i) have.insert(m_rows.at(i).key, i);
    QList<QString> keptKeys;
    keptKeys.reserve(m_rows.size());
    for (const Row &r : std::as_const(rows)) {
        if (have.contains(r.key)) keptKeys << r.key;
    }
    for (int i = 0; i < keptKeys.size(); ++i) {
        if (m_rows.at(i).key == keptKeys.at(i)) continue;
        int from = i + 1;
        while (m_rows.at(from).key != keptKeys.at(i)) ++from;
        beginMoveRows({}, from, from, {}, i);
        m_rows.move(from, i);
        endMoveRows();
    }

    // 3. insert the new rows at their places, in runs
    for (int i = 0; i < rows.size();) {
        if (i < m_rows.size() && m_rows.at(i).key == rows.at(i).key) {
            ++i;
            continue;
        }
        int last = i;
        while (last + 1 < rows.size() && !have.contains(rows.at(last + 1).key)) ++last;
        beginInsertRows({}, i, last);
        for (int k = i; k <= last; ++k) m_rows.insert(k, rows.at(k));
        endInsertRows();
        i = last + 1;
    }

    // 4. the new values
    m_rows = rows;
    if (!m_rows.isEmpty()) Q_EMIT dataChanged(index(0), index(m_rows.size() - 1));
}

bool ProcessModel::lessThan(const Values &a, const Values &b) const
{
    static QCollator collator = [] {
        QCollator c;
        c.setCaseSensitivity(Qt::CaseInsensitive);
        c.setNumericMode(true);
        return c;
    }();
    auto compare = [](double x, double y) { return x < y ? -1 : (x > y ? 1 : 0); };
    int cmp = 0;
    // not known (-1) counts as less than 0, so it ends up below the idle ones
    if (m_sortKey == u"cpu"_s) cmp = compare(a.cpu, b.cpu);
    else if (m_sortKey == u"memory"_s) cmp = compare(a.memory, b.memory);
    else if (m_sortKey == u"disk"_s) cmp = compare(a.disk, b.disk);
    else if (m_sortKey == u"gpu"_s) cmp = compare(a.gpu, b.gpu);
    // highest priority first when "descending": a low rank is a high priority
    else if (m_sortKey == u"nice"_s || m_sortKey == u"priority"_s) cmp = compare(b.rank, a.rank);
    if (cmp == 0) {
        // equal numbers: always by name, A to Z
        return collator.compare(a.name, b.name) < 0;
    }
    return m_descending ? cmp > 0 : cmp < 0;
}

void ProcessModel::rebuild()
{
    // ---- group the processes ------------------------------------------------
    QHash<QString, Group> groups;
    QList<QString> order;
    for (const Proc &p : std::as_const(m_procs)) {
        const bool own = p.uid == m_uid;
        QString section, key;
        if (!own) {
            section = u"system"_s;
            // a unit may hold processes of the user and of others (dbus-broker,
            // uresourced): not one group, or "End task" and the disk rate mix
            // them (the prefix is as long as "unit:")
            key = looseUnit(p.unit) ? u"pid:%1"_s.arg(p.pid) : u"root:"_s + p.unit;
        } else if (!p.appId.isEmpty()) {
            section = u"apps"_s;
            key = u"app:"_s + p.appId;
        } else {
            section = u"background"_s;
            key = looseUnit(p.unit) ? u"pid:%1"_s.arg(p.pid) : u"unit:"_s + p.unit;
        }
        auto it = groups.find(key);
        if (it == groups.end()) {
            Group g;
            g.key = key;
            g.section = section;
            g.own = own;
            if (section == u"apps"_s) {
                const AppInfo::Entry &e = m_apps.lookup(p.appId, p.name);
                g.name = e.name;
                g.icon = e.icon;
                g.detail = p.appId;
            }
            it = groups.insert(key, g);
            order << key;
        }
        it->procs << p;
        it->cpu += p.cpu;
        it->memory += p.memory;
        // the sum of the processes that could be measured; not known only
        // when none could
        if (p.disk >= 0) it->disk = std::max(0.0, it->disk) + p.disk;
        if (p.gpu >= 0) it->gpu = std::min(100.0, std::max(0.0, it->gpu) + p.gpu);
    }

    // names of services and single processes: the first (oldest) process
    for (Group &g : groups) {
        std::sort(g.procs.begin(), g.procs.end(), [](const Proc &a, const Proc &b) { return a.pid < b.pid; });
        if (g.name.isEmpty()) {
            const Proc &first = g.procs.first();
            g.name = first.name;
            g.icon = m_apps.programIcon(first.name.toLower());
            g.detail = g.procs.size() > 1 ? g.key.mid(5) : first.command;
        }
    }

    // ---- filter -------------------------------------------------------------
    const QString needle = m_filter.trimmed();
    auto matches = [&](const Group &g) {
        if (needle.isEmpty()) return true;
        if (g.name.contains(needle, Qt::CaseInsensitive) || g.detail.contains(needle, Qt::CaseInsensitive)) return true;
        for (const Proc &p : g.procs) {
            if (p.name.contains(needle, Qt::CaseInsensitive) || QString::number(p.pid) == needle
                || p.command.contains(needle, Qt::CaseInsensitive))
                return true;
        }
        return false;
    };

    // a search that only a child matches opens its group, so the hit is seen
    auto onlyChildMatches = [&](const Group &g) {
        return !needle.isEmpty() && !g.name.contains(needle, Qt::CaseInsensitive) && !g.detail.contains(needle, Qt::CaseInsensitive);
    };

    // ---- rows -----------------------------------------------------------------
    QList<Row> rows;
    QHash<QString, QList<int>> pidsOf;
    int apps = 0;
    for (const QString &section : kSections) {
        QList<const Group *> list;
        for (const QString &k : std::as_const(order)) {
            const Group &g = groups[k];
            if (g.section != section) continue;
            QList<int> pids;
            for (const Proc &p : g.procs) pids << p.pid;
            pidsOf.insert(g.key, pids);
            if (section == u"apps"_s) ++apps;
            if (matches(g)) list << &g;
        }
        if (list.isEmpty()) continue;
        // stable: equal ones (many "cc1plus" or "bash") keep the order of
        // their numbers, instead of swapping places at every reading
        std::stable_sort(list.begin(), list.end(), [this](const Group *a, const Group *b) {
            return lessThan({a->name, a->cpu, double(a->memory), a->disk, a->gpu, rankOf(a->procs.first())},
                            {b->name, b->cpu, double(b->memory), b->disk, b->gpu, rankOf(b->procs.first())});
        });

        Row head;
        head.kind = u"section"_s;
        head.key = u"section:"_s + section;
        head.section = section;
        head.count = list.size();
        // searching opens every section
        head.expanded = !needle.isEmpty() || m_expanded.contains(head.key);
        for (const Group *g : std::as_const(list)) {
            head.cpu += g->cpu;
            head.memory += g->memory;
            if (g->disk >= 0) head.disk = std::max(0.0, head.disk) + g->disk;
            if (g->gpu >= 0) head.gpu = std::min(100.0, std::max(0.0, head.gpu) + g->gpu);
        }
        rows << head;
        if (!head.expanded) continue;

        for (const Group *g : std::as_const(list)) {
            Row r;
            r.kind = u"group"_s;
            r.key = g->key;
            r.section = section;
            r.name = g->name;
            r.icon = g->icon;
            r.detail = g->detail;
            r.cpu = g->cpu;
            r.memory = g->memory;
            r.disk = g->disk;
            r.gpu = g->gpu;
            r.count = g->procs.size();
            r.own = g->own;
            r.pid = g->procs.first().pid;
            bool samePriority = true;
            for (const Proc &p : g->procs) {
                if (p.state == 'T') ++r.stopped;
                samePriority = samePriority && p.nice == g->procs.first().nice && p.policy == g->procs.first().policy;
            }
            r.nice = samePriority ? g->procs.first().nice : kMixed;
            r.priority = samePriority ? ProcDetails::priorityText(g->procs.first().nice, g->procs.first().policy)
                                      : i18nc("processes of a group have different priorities", "Mixed");
            r.expanded = r.count > 1 && (m_expanded.contains(g->key) || onlyChildMatches(*g));
            rows << r;
            if (!r.expanded) continue;
            QList<Proc> procs = g->procs;
            std::stable_sort(procs.begin(), procs.end(), [this](const Proc &a, const Proc &b) {
                return lessThan({a.name, a.cpu, double(a.memory), a.disk, a.gpu, rankOf(a)}, {b.name, b.cpu, double(b.memory), b.disk, b.gpu, rankOf(b)});
            });
            for (const Proc &p : std::as_const(procs)) {
                Row c;
                c.kind = u"process"_s;
                c.key = u"pid:%1"_s.arg(p.pid);
                c.section = section;
                c.name = p.name;
                c.icon = r.icon;
                c.detail = p.command;
                c.cpu = p.cpu;
                c.memory = p.memory;
                c.disk = p.disk;
                c.gpu = p.gpu;
                c.count = 1;
                c.depth = 1;
                c.pid = p.pid;
                c.stopped = p.state == 'T' ? 1 : 0;
                c.nice = p.nice;
                c.priority = ProcDetails::priorityText(p.nice, p.policy);
                c.own = g->own;
                rows << c;
            }
        }
    }

    // ---- hand over without a reset ---------------------------------------------
    // A reset makes the list forget where it was (it jumps to the top when a
    // group opens): rows that went away are removed, new ones inserted, a
    // new order is a layout change, and the rest only changes its values.
    applyRows(rows);
    m_pidsOf = pidsOf;
    if (m_processCount != m_procs.size() || m_appCount != apps) {
        m_processCount = m_procs.size();
        m_appCount = apps;
        Q_EMIT countsChanged();
    }
}

// ---- signals ----------------------------------------------------------------

namespace
{
struct SignalInfo {
    int number;
    const char *name;
    KLazyLocalizedString description;
};

// the standard signals of Linux with what they usually do
const QList<SignalInfo> &signalTable()
{
    static const QList<SignalInfo> table = {
        {SIGHUP, "SIGHUP", kli18n("Hangup: the terminal closed; many services reload their settings")},
        {SIGINT, "SIGINT", kli18n("Interrupt, like Ctrl+C in a terminal")},
        {SIGQUIT, "SIGQUIT", kli18n("Quit and write a core dump")},
        {SIGILL, "SIGILL", kli18n("Illegal instruction: ends at once with a core dump")},
        {SIGTRAP, "SIGTRAP", kli18n("Trap for debuggers: ends with a core dump")},
        {SIGABRT, "SIGABRT", kli18n("Abort: ends at once with a core dump")},
        {SIGBUS, "SIGBUS", kli18n("Bus error: ends at once with a core dump")},
        {SIGFPE, "SIGFPE", kli18n("Arithmetic error: ends at once with a core dump")},
        {SIGKILL, "SIGKILL", kli18n("Kill: ends at once, cannot be caught")},
        {SIGUSR1, "SIGUSR1", kli18n("User signal 1: meaning depends on the program")},
        {SIGSEGV, "SIGSEGV", kli18n("Memory access error: ends at once with a core dump")},
        {SIGUSR2, "SIGUSR2", kli18n("User signal 2: meaning depends on the program")},
        {SIGPIPE, "SIGPIPE", kli18n("Broken pipe: nobody reads what it writes")},
        {SIGALRM, "SIGALRM", kli18n("Alarm clock timer")},
        {SIGTERM, "SIGTERM", kli18n("Terminate: asks the program to close")},
        {SIGSTKFLT, "SIGSTKFLT", kli18n("Coprocessor stack fault (unused)")},
        {SIGCHLD, "SIGCHLD", kli18n("A child process stopped or ended")},
        {SIGCONT, "SIGCONT", kli18n("Continue: resumes a paused process")},
        {SIGSTOP, "SIGSTOP", kli18n("Stop: pauses the process, cannot be caught")},
        {SIGTSTP, "SIGTSTP", kli18n("Stop from the terminal, like Ctrl+Z")},
        {SIGTTIN, "SIGTTIN", kli18n("Background process wants to read from the terminal: pauses")},
        {SIGTTOU, "SIGTTOU", kli18n("Background process wants to write to the terminal: pauses")},
        {SIGURG, "SIGURG", kli18n("Urgent data on a socket")},
        {SIGXCPU, "SIGXCPU", kli18n("Processor time limit reached: ends with a core dump")},
        {SIGXFSZ, "SIGXFSZ", kli18n("File size limit reached: ends with a core dump")},
        {SIGVTALRM, "SIGVTALRM", kli18n("Virtual timer")},
        {SIGPROF, "SIGPROF", kli18n("Profiling timer")},
        {SIGWINCH, "SIGWINCH", kli18n("The terminal window changed its size")},
        {SIGIO, "SIGIO", kli18n("Input or output is possible")},
        {SIGPWR, "SIGPWR", kli18n("Power failure")},
        {SIGSYS, "SIGSYS", kli18n("Bad system call: ends with a core dump")},
    };
    return table;
}

// processes whose pause would freeze the desktop, or whose end would end the
// session (as the owner runs them; "systemd" is the user's own manager)
bool desktopProgram(const QString &name)
{
    static const QStringList names = {u"kwin_wayland"_s, u"kwin_wayland_wrapper"_s, u"kwin_x11"_s, u"plasmashell"_s,
                                      u"Xwayland"_s, u"dbus-daemon"_s, u"dbus-broker"_s, u"dbus-broker-launch"_s,
                                      u"systemd"_s, u"plasma_session"_s, u"ksmserver"_s, u"kded6"_s};
    return names.contains(name);
}
}

QVariantList ProcessModel::signalList() const
{
    QVariantList out;
    for (const SignalInfo &s : signalTable()) {
        out << QVariantMap{{u"number"_s, s.number},
                           {u"name"_s, QString::fromLatin1(s.name)},
                           {u"description"_s, s.description.toString()},
                           {u"destructive"_s, isDestructive(s.number)}};
    }
    return out;
}

bool ProcessModel::isStopping(int sig)
{
    return sig == SIGSTOP || sig == SIGTSTP || sig == SIGTTIN || sig == SIGTTOU;
}

bool ProcessModel::isDestructive(int sig)
{
    // ends the program at once (Kill), or does so unless the program
    // handles it; Terminate, Interrupt and Hangup are the polite ways to
    // close and are sent without asking, like "End task"
    switch (sig) {
    case SIGTERM: case SIGINT: case SIGHUP:
    case SIGCONT: case SIGSTOP: case SIGTSTP: case SIGTTIN: case SIGTTOU:
    case SIGCHLD: case SIGURG: case SIGWINCH:
        return false;
    default:
        return sig > 0 && sig < SIGRTMIN;
    }
}

QString ProcessModel::signalName(int sig)
{
    for (const SignalInfo &s : signalTable()) {
        if (s.number == sig) return QString::fromLatin1(s.name);
    }
    return QString::number(sig);
}

bool ProcessModel::procInfo(int pid, QString *name, uint *uid) const
{
    const auto it = m_index.constFind(pid);
    // the process the list showed has ended and its number belongs to another
    // one now: as good as gone, nothing is sent or changed
    if (it != m_index.cend() && !samePid(pid)) return false;
    if (it != m_index.cend()) {
        const Proc &p = m_procs.at(*it);
        // the kernel's short name (comm), not argv[0], which a program may change
        QFile comm(u"/proc/%1/comm"_s.arg(pid));
        *name = comm.open(QIODevice::ReadOnly) ? QString::fromUtf8(comm.readAll().trimmed()) : p.name;
        *uid = p.uid;
        return true;
    }
    QFile comm(u"/proc/%1/comm"_s.arg(pid)), status(u"/proc/%1/status"_s.arg(pid));
    if (!comm.open(QIODevice::ReadOnly) || !status.open(QIODevice::ReadOnly)) return false;
    *name = QString::fromUtf8(comm.readAll().trimmed());
    *uid = 0;
    for (const QByteArray &l : status.readAll().split('\n')) {
        if (l.startsWith("Uid:")) *uid = l.simplified().split(' ').value(1).toUInt();
    }
    return true;
}

bool ProcessModel::isProtected(int, const QString &name, uint uid) const
{
    // the user's own desktop; the system's message bus runs as another user
    return uid == m_uid && desktopProgram(name);
}

QVariantMap ProcessModel::signalCheck(const QString &key, int sig) const
{
    QVariantMap out;
    const QList<int> pids = pidsOfKey(key);
    bool onlySelf = !pids.isEmpty();
    bool elevated = false;
    QString protectedName;
    for (int pid : pids) {
        if (pid == getpid()) continue;
        onlySelf = false;
        QString name;
        uint uid = 0;
        if (!procInfo(pid, &name, &uid)) continue;
        if (uid != m_uid) elevated = true;
        if (protectedName.isEmpty() && isProtected(pid, name, uid)) protectedName = name;
    }
    out[u"self"_s] = onlySelf;
    out[u"protectedName"_s] = protectedName;
    out[u"destructive"_s] = isDestructive(sig);
    out[u"stopping"_s] = isStopping(sig);
    out[u"elevated"_s] = elevated;
    out[u"name"_s] = signalName(sig);
    return out;
}

void ProcessModel::finish(const QString &key, int sig, bool ok, const QString &message)
{
    // always later, the way the elevated path reports
    QMetaObject::invokeMethod(this, [this, key, sig, ok, message] { Q_EMIT signalResult(key, sig, ok, message); }, Qt::QueuedConnection);
}

bool ProcessModel::sendSignal(const QString &key, int sig)
{
    if (sig <= 0 || sig >= SIGRTMIN) {
        finish(key, sig, false, i18n("%1 is not a signal.", sig));
        return false;
    }
    const QList<int> pids = pidsOfKey(key);
    QList<int> others; // need the administrator's rights
    int sent = 0, gone = 0, self = 0;
    QStringList errors;
    for (int pid : pids) {
        // never the task manager itself, and never init
        if (pid == getpid()) {
            ++self;
            continue;
        }
        if (pid <= 1) continue;
        QString name;
        uint uid = 0;
        if (!procInfo(pid, &name, &uid)) {
            ++gone;
            continue;
        }
        // another user's process: not even tried as this user
        if (uid != m_uid) {
            others << pid;
            continue;
        }
        if (::kill(pid, sig) == 0) {
            ++sent;
        } else if (errno == ESRCH) {
            ++gone;
        } else if (errno == EPERM) {
            others << pid; // e.g. a program that changed its user
        } else {
            errors << QString::fromLocal8Bit(strerror(errno));
        }
    }
    const QString name = signalName(sig);

    if (others.isEmpty()) {
        if (sent == 0 && errors.isEmpty()) {
            finish(key, sig, false, self > 0 ? i18n("The task manager does not send signals to itself.")
                                             : i18n("The process has already ended."));
            return false;
        }
        finish(key, sig, errors.isEmpty(), errors.isEmpty() ? QString() : i18n("Could not send %1: %2", name, errors.join(u"; "_s)));
        return sent > 0;
    }

    // ---- with the administrator's rights: pkexec kill (polkit asks) -------------
    QStringList args = {u"-%1"_s.arg(sig), u"--"_s};
    for (int pid : std::as_const(others)) args << QString::number(pid);
    return runElevated(u"kill"_s, args, [this, key, sig, name, errors](Elevated result, const QString &output) {
        switch (result) {
        case Elevated::Ok:
            if (errors.isEmpty()) {
                Q_EMIT signalResult(key, sig, true, QString());
                return;
            }
            Q_EMIT signalResult(key, sig, false, i18n("Could not send %1: %2", name, errors.join(u"; "_s)));
            return;
        case Elevated::Cancelled:
            Q_EMIT signalResult(key, sig, false, i18n("The authorization was cancelled, so %1 was not sent.", name));
            return;
        case Elevated::NotAuthorized:
            Q_EMIT signalResult(key, sig, false, i18n("Not authorized to send %1 to processes of other users.", name));
            return;
        case Elevated::TestMode:
            Q_EMIT signalResult(key, sig, false, i18n("Could not send %1: no administrator rights in the test.", name));
            return;
        case Elevated::Missing:
            Q_EMIT signalResult(key, sig, false, i18n("Could not send %1: the processes belong to another user, and pkexec is not installed.", name));
            return;
        case Elevated::CannotStart:
            Q_EMIT signalResult(key, sig, false, i18n("Could not send %1: pkexec could not be started.", name));
            return;
        case Elevated::Failed: {
            QStringList why = errors;
            if (!output.isEmpty()) why << output;
            Q_EMIT signalResult(key, sig, false, why.isEmpty() ? i18n("Could not send %1.", name) : i18n("Could not send %1: %2", name, why.join(u"; "_s)));
            return;
        }
        }
    }) || sent > 0;
}

QStringList ProcessModel::systemDirs()
{
    return {u"/usr/bin"_s, u"/bin"_s};
}

QString ProcessModel::elevationHelper(bool test, const QString &fromEnvironment, const QStringList &dirs)
{
    // the replacement counts in a test only; otherwise pkexec of a system folder
    if (test) return fromEnvironment;
    return QStandardPaths::findExecutable(u"pkexec"_s, dirs);
}

bool ProcessModel::runElevated(const QString &program, const QStringList &arguments, const std::function<void(Elevated, const QString &)> &done)
{
    auto later = [this, done](Elevated e) { QMetaObject::invokeMethod(this, [done, e] { done(e, QString()); }, Qt::QueuedConnection); };
    // the helper may only be replaced in a test; programs and pkexec are only
    // looked for in the system folders, never in the user's $PATH
    const bool test = !TEST_ENV("REBREEZE_TASKMANAGER_TEST").isEmpty();
    const QStringList dirs = systemDirs();
    QString helper = elevationHelper(test, TEST_ENV("REBREEZE_TASKMANAGER_ELEVATE"), dirs);
    // tests never get a real password prompt
    if (test && helper.isEmpty()) {
        later(Elevated::TestMode);
        return false;
    }
    // the program with its full path: pkexec runs it as root
    const QString path = QStandardPaths::findExecutable(program, dirs);
    if (helper.isEmpty() || path.isEmpty()) {
        later(Elevated::Missing);
        return false;
    }
    auto *proc = new QProcess(this);
    proc->setProcessChannelMode(QProcess::MergedChannels);
    connect(proc, &QProcess::finished, this, [proc, done](int code, QProcess::ExitStatus status) {
        proc->deleteLater();
        const QString output = QString::fromLocal8Bit(proc->readAll()).trimmed();
        if (status == QProcess::NormalExit && code == 0) done(Elevated::Ok, output);
        else if (status == QProcess::NormalExit && code == 126) done(Elevated::Cancelled, output); // the password dialog was closed
        else if (status == QProcess::NormalExit && code == 127) done(Elevated::NotAuthorized, output);
        else done(Elevated::Failed, output);
    });
    connect(proc, &QProcess::errorOccurred, this, [proc, done](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        proc->deleteLater();
        done(Elevated::CannotStart, QString());
    });
    proc->start(helper, QStringList{path} + arguments);
    return true;
}

// ---- details and priority -----------------------------------------------------

QVariantMap ProcessModel::details(int pid) const
{
    return ProcDetails::read(pid);
}

QString ProcessModel::environment(int pid) const
{
    return ProcDetails::environment(pid);
}

QVariantList ProcessModel::processesOf(const QString &key) const
{
    QVariantList out;
    for (int pid : pidsOfKey(key)) {
        QString name;
        uint uid = 0;
        if (!procInfo(pid, &name, &uid)) continue;
        out << QVariantMap{{u"pid"_s, pid}, {u"name"_s, name}};
    }
    return out;
}

QVariantMap ProcessModel::priorityOf(const QString &key) const
{
    QVariantMap out{{u"valid"_s, false}};
    bool first = true;
    int nice = 0, policy = 0, ioClass = 0, ioLevel = 0;
    for (int pid : pidsOfKey(key)) {
        const ProcDetails::Priority p = ProcDetails::priority(pid);
        if (!p.valid) continue;
        // the class when none was set is best effort, from the nice value
        const int cls = p.ioClass == ProcDetails::IoNone ? int(ProcDetails::IoBestEffort) : p.ioClass;
        if (first) {
            nice = p.nice, policy = p.policy, ioClass = cls, ioLevel = p.ioLevel;
            first = false;
            continue;
        }
        if (nice != p.nice) nice = kMixed;
        if (policy != p.policy) policy = kMixed;
        if (ioClass != cls) ioClass = kMixed;
        if (ioLevel != p.ioLevel) ioLevel = kMixed;
    }
    if (first) return out;
    return {{u"valid"_s, true}, {u"nice"_s, nice}, {u"policy"_s, policy}, {u"ioClass"_s, ioClass}, {u"ioLevel"_s, ioLevel}};
}

bool ProcessModel::changePriority(const QString &key, const QString &what, const std::function<int(int)> &tryOne,
                                  const std::function<bool(const QList<int> &, const std::function<void(Elevated, const QString &)> &)> &elevated)
{
    QList<int> others;
    QStringList errors;
    int changed = 0;
    for (int pid : pidsOfKey(key)) {
        if (pid <= 1) continue;
        QString name;
        uint uid = 0;
        if (!procInfo(pid, &name, &uid)) continue;
        if (uid != m_uid) {
            others << pid;
            continue;
        }
        bool needsRights = false;
        for (int tid : ProcDetails::threads(pid)) {
            const int err = tryOne(tid);
            if (err == 0 || err == ESRCH) continue; // (a thread that just ended)
            if (err == EPERM || err == EACCES) needsRights = true;
            else errors << QString::fromLocal8Bit(strerror(err));
        }
        if (needsRights) others << pid;
        else ++changed;
    }
    auto report = [this, key, what](bool ok, const QString &message) {
        QMetaObject::invokeMethod(this, [this, key, ok, message] { Q_EMIT priorityResult(key, ok, message); }, Qt::QueuedConnection);
    };
    if (others.isEmpty()) {
        if (changed == 0 && errors.isEmpty()) {
            report(false, i18n("The process has already ended."));
            return false;
        }
        errors.removeDuplicates();
        report(errors.isEmpty(), errors.isEmpty() ? QString() : i18n("Could not change %1: %2", what, errors.join(u"; "_s)));
        return true;
    }
    return elevated(others, [this, key, what, errors](Elevated result, const QString &output) {
        QString message;
        switch (result) {
        case Elevated::Ok:
            if (errors.isEmpty()) {
                Q_EMIT priorityResult(key, true, QString());
                return;
            }
            message = i18n("Could not change %1: %2", what, errors.join(u"; "_s));
            break;
        case Elevated::Cancelled: message = i18n("The authorization was cancelled, so %1 was not changed.", what); break;
        case Elevated::NotAuthorized: message = i18n("Not authorized to change %1 of these processes.", what); break;
        case Elevated::TestMode: message = i18n("Could not change %1: no administrator rights in the test.", what); break;
        case Elevated::Missing: message = i18n("Could not change %1: this needs administrator rights, and pkexec is not installed.", what); break;
        case Elevated::CannotStart: message = i18n("Could not change %1: pkexec could not be started.", what); break;
        case Elevated::Failed: {
            QStringList why = errors;
            if (!output.isEmpty()) why << output;
            message = why.isEmpty() ? i18n("Could not change %1.", what) : i18n("Could not change %1: %2", what, why.join(u"; "_s));
            break;
        }
        }
        Q_EMIT priorityResult(key, false, message);
    }) || changed > 0;
}

namespace
{
QStringList allThreads(const QList<int> &pids)
{
    QStringList out;
    for (int pid : pids) {
        for (int tid : ProcDetails::threads(pid)) out << QString::number(tid);
    }
    return out;
}
}

bool ProcessModel::setNice(const QString &key, int nice)
{
    nice = std::clamp(nice, -20, 19);
    return changePriority(
        key, i18nc("what is changed", "the priority"),
        [nice](int tid) { return ::setpriority(PRIO_PROCESS, id_t(tid), nice) == 0 ? 0 : errno; },
        [this, nice](const QList<int> &pids, const std::function<void(Elevated, const QString &)> &done) {
            return runElevated(u"renice"_s, QStringList{u"-n"_s, QString::number(nice), u"-p"_s} + allThreads(pids), done);
        });
}

bool ProcessModel::setPolicy(const QString &key, int policy)
{
    QString flag;
    if (policy == SCHED_OTHER) flag = u"--other"_s;
    else if (policy == SCHED_BATCH) flag = u"--batch"_s;
    else if (policy == SCHED_IDLE) flag = u"--idle"_s;
    else return false;
    return changePriority(
        key, i18nc("what is changed", "the CPU scheduling"),
        [policy](int tid) {
            struct sched_param param = {};
            return ::sched_setscheduler(tid, policy, &param) == 0 ? 0 : errno;
        },
        [this, flag](const QList<int> &pids, const std::function<void(Elevated, const QString &)> &done) {
            // chrt takes one process at a time (with -a all its threads):
            // one password prompt for all of them through a small loop
            QStringList args = {u"-c"_s, u"f=$1; shift; for p; do chrt -a \"$f\" -p 0 \"$p\" || e=1; done; exit ${e:-0}"_s, u"sh"_s, flag};
            for (int pid : pids) args << QString::number(pid);
            return runElevated(u"sh"_s, args, done);
        });
}

bool ProcessModel::setIoPriority(const QString &key, int ioClass, int level)
{
    if (ioClass < ProcDetails::IoRealtime || ioClass > ProcDetails::IoIdle) return false;
    level = ioClass == ProcDetails::IoIdle ? 0 : std::clamp(level, 0, 7);
    const int value = (ioClass << 13) | level;
    return changePriority(
        key, i18nc("what is changed", "the I/O priority"),
        [value](int tid) { return ::syscall(SYS_ioprio_set, 1 /* IOPRIO_WHO_PROCESS */, tid, value) == 0 ? 0 : errno; },
        [this, ioClass, level](const QList<int> &pids, const std::function<void(Elevated, const QString &)> &done) {
            QStringList args = {u"-c"_s, QString::number(ioClass)};
            if (ioClass != ProcDetails::IoIdle) args << u"-n"_s << QString::number(level);
            args << u"-p"_s;
            return runElevated(u"ionice"_s, args + allThreads(pids), done);
        });
}
