/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "processmodel.h"

#include <QCollator>
#include <QFileInfo>

#include <csignal>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QStringList kSections = {u"apps"_s, u"background"_s, u"system"_s};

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
    }
    return {};
}

QHash<int, QByteArray> ProcessModel::roleNames() const
{
    return {{KindRole, "kind"}, {KeyRole, "key"}, {NameRole, "name"}, {IconRole, "iconName"}, {CpuRole, "cpu"},
            {MemoryRole, "memory"}, {CountRole, "count"}, {ExpandedRole, "expanded"}, {DepthRole, "depth"},
            {OwnRole, "own"}, {DetailRole, "detail"}, {PidRole, "pid"}, {SectionRole, "section"},
            {DiskRole, "disk"}, {GpuRole, "gpu"}};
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

int ProcessModel::indexOf(const QString &key) const
{
    for (int i = 0; i < m_rows.size(); ++i) {
        if (m_rows.at(i).key == key) return i;
    }
    return -1;
}

bool ProcessModel::end(const QString &key, bool force)
{
    QList<int> pids;
    if (key.startsWith(u"pid:"_s)) pids << key.mid(4).toInt();
    else pids = m_pidsOf.value(key);
    bool ok = !pids.isEmpty();
    for (int pid : pids) {
        if (pid <= 1 || pid == getpid()) continue;
        if (::kill(pid, force ? SIGKILL : SIGTERM) != 0) ok = false;
    }
    return ok;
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
        std::sort(list.begin(), list.end(), [this](const Group *a, const Group *b) {
            return lessThan({a->name, a->cpu, double(a->memory), a->disk, a->gpu}, {b->name, b->cpu, double(b->memory), b->disk, b->gpu});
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
            r.expanded = r.count > 1 && m_expanded.contains(g->key);
            rows << r;
            if (!r.expanded) continue;
            QList<Proc> procs = g->procs;
            std::sort(procs.begin(), procs.end(), [this](const Proc &a, const Proc &b) {
                return lessThan({a.name, a.cpu, double(a.memory), a.disk, a.gpu}, {b.name, b.cpu, double(b.memory), b.disk, b.gpu});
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
                c.own = g->own;
                rows << c;
            }
        }
    }

    // ---- hand over: same rows → only the values change ------------------------
    bool same = rows.size() == m_rows.size();
    for (int i = 0; same && i < rows.size(); ++i) same = rows.at(i).key == m_rows.at(i).key;
    if (same) {
        m_rows = rows;
        if (!m_rows.isEmpty()) Q_EMIT dataChanged(index(0), index(m_rows.size() - 1));
    } else {
        beginResetModel();
        m_rows = rows;
        endResetModel();
    }
    m_pidsOf = pidsOf;
    if (m_processCount != m_procs.size() || m_appCount != apps) {
        m_processCount = m_procs.size();
        m_appCount = apps;
        Q_EMIT countsChanged();
    }
}
