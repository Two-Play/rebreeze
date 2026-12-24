/*
    The process list: three sections
    (apps, background processes, processes of other users), within them
    groups (all processes of one app or one service together) that can be
    opened to show their single processes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "appinfo.h"
#include "procscan.h"

#include <QAbstractListModel>
#include <QSet>
#include <QVariantList>
#include <QVariantMap>

#include <functional>

class QProcess;

class ProcessModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    // "name", "cpu", "memory", "disk", "gpu"
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortChanged)
    Q_PROPERTY(bool descending READ descending WRITE setDescending NOTIFY sortChanged)
    Q_PROPERTY(int processCount READ processCount NOTIFY countsChanged)
    Q_PROPERTY(int appCount READ appCount NOTIFY countsChanged)
public:
    enum Roles {
        KindRole = Qt::UserRole + 1, // "section", "group", "process"
        KeyRole,
        NameRole,
        IconRole,
        CpuRole,
        MemoryRole,
        CountRole,
        ExpandedRole,
        DepthRole,
        OwnRole, // belongs to the user, so it can be ended
        DetailRole,
        PidRole,
        SectionRole,
        DiskRole, // bytes per second, -1: not known
        GpuRole,  // percent, -1: not known
        StoppedRole, // how many of its processes are stopped (paused, state T)
        NiceRole,     // nice value, or kMixed when the processes of a group differ
        PriorityRole, // "Normal", "Low (batch)", "Idle", "Mixed"
    };
    static constexpr int kMixed = -100;
    Q_ENUM(Roles)

    explicit ProcessModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString filter() const { return m_filter; }
    void setFilter(const QString &f);
    QString sortKey() const { return m_sortKey; }
    void setSortKey(const QString &k);
    bool descending() const { return m_descending; }
    void setDescending(bool d);
    int processCount() const { return m_processCount; }
    int appCount() const { return m_appCount; }

    // new readings from the scanner
    void update(const QList<Proc> &procs);

    Q_INVOKABLE void toggleExpanded(const QString &key);
    // pids of a key (for the confirmation text)
    Q_INVOKABLE int countOf(const QString &key) const;
    // of those, the ones still running right now: not ended, not a zombie,
    // not this program, and not a new process with a reused number
    Q_INVOKABLE int aliveCount(const QString &key) const;
    // row of a key, -1 if not shown
    Q_INVOKABLE int indexOf(const QString &key) const;

    // ---- signals ------------------------------------------------------------
    // the signals Linux knows: [{ number, name ("SIGTERM"), description }]
    Q_INVOKABLE QVariantList signalList() const;
    // what to ask before sending sig to a key:
    //   self: true when the key holds only the task manager itself
    //   protectedName: a process of the desktop (KWin, Plasma's shell, the
    //     compositor's Xwayland, the session's message bus and manager) that
    //     a stop would freeze or an end would end the session; "" when there is none
    //   destructive: the signal ends the program abruptly (Kill, Abort, …)
    //   stopping: the signal pauses it
    //   elevated: some processes belong to another user or to the system
    //   name: "SIGKILL"
    Q_INVOKABLE QVariantMap signalCheck(const QString &key, int sig) const;
    // sends sig to all processes of a key, never to the task manager itself.
    // Processes of other users go through pkexec (polkit asks for the
    // password). The result comes as signalResult(); false when nothing
    // was sent at all.
    Q_INVOKABLE bool sendSignal(const QString &key, int sig);
    // ---- details and priority -----------------------------------------------
    // everything /proc tells about a process (see ProcDetails::read)
    Q_INVOKABLE QVariantMap details(int pid) const;
    // its environment, "" when it may not be read
    Q_INVOKABLE QString environment(int pid) const;
    // the processes of a key: [{ pid, name }]
    Q_INVOKABLE QVariantList processesOf(const QString &key) const;
    // the priority of a key's processes: { nice, policy, ioClass, ioLevel }
    // (each -100 when they differ), valid
    Q_INVOKABLE QVariantMap priorityOf(const QString &key) const;
    // for all processes of a key (all their threads). Lowering the priority
    // of own processes needs no rights; raising it, and other users'
    // processes, go through pkexec. The result comes as priorityResult().
    Q_INVOKABLE bool setNice(const QString &key, int nice);
    // policy: SCHED_OTHER (0), SCHED_BATCH (3) or SCHED_IDLE (5)
    Q_INVOKABLE bool setPolicy(const QString &key, int policy);
    // ioClass: 1 realtime, 2 best effort (level 0–7), 3 idle
    Q_INVOKABLE bool setIoPriority(const QString &key, int ioClass, int level);
    // where programs run with the administrator's rights come from: only these folders
    static QStringList systemDirs();
    // what runs the program as root: in a test the helper of the environment
    // (REBREEZE_TASKMANAGER_ELEVATE, may be empty), else pkexec found only in dirs
    static QString elevationHelper(bool test, const QString &fromEnvironment, const QStringList &dirs);
    static bool isStopping(int sig);
    static bool isDestructive(int sig);
    static QString signalName(int sig);

Q_SIGNALS:
    void filterChanged();
    void sortChanged();
    void countsChanged();
    // ok: every process got the signal; message: why not
    void signalResult(const QString &key, int sig, bool ok, const QString &message);
    void priorityResult(const QString &key, bool ok, const QString &message);

private:
    struct Row {
        QString kind, key, name, icon, detail, section;
        double cpu = 0;
        qint64 memory = 0;
        double disk = -1;
        double gpu = -1;
        int count = 0;
        int depth = 0;
        int pid = 0;
        int stopped = 0;
        int nice = 0;
        QString priority;
        bool own = false;
        bool expanded = false;
    };
    struct Group {
        QString key, section, name, icon, detail;
        QList<Proc> procs;
        double cpu = 0;
        qint64 memory = 0;
        double disk = -1;
        double gpu = -1;
        bool own = false;
    };
    // what a row is sorted by
    struct Values {
        QString name;
        double cpu, memory, disk, gpu;
        double rank = 0; // priority: nice, idle policy last, batch a bit lower
    };
    void rebuild();
    void applyRows(const QList<Row> &rows);
    QList<int> pidsOfKey(const QString &key) const;
    // name (comm) and owner of a process, from the last scan or /proc
    bool procInfo(int pid, QString *name, uint *uid) const;
    // still the process of the last reading (same start time), not a reused number
    bool samePid(int pid) const;
    bool isProtected(int pid, const QString &name, uint uid) const;
    void finish(const QString &key, int sig, bool ok, const QString &message);
    enum class Elevated { Ok, Cancelled, NotAuthorized, Failed, CannotStart, TestMode, Missing };
    // runs program (found in PATH, given with its full path) through pkexec
    bool runElevated(const QString &program, const QStringList &arguments, const std::function<void(Elevated, const QString &)> &done);
    // own processes: try(tid) for every thread, 0 or an errno; what fails
    // with EPERM/EACCES, and other users' processes, go to elevated(pids)
    bool changePriority(const QString &key, const QString &what, const std::function<int(int tid)> &tryOne,
                        const std::function<bool(const QList<int> &pids, const std::function<void(Elevated, const QString &)> &)> &elevated);
    bool lessThan(const Values &a, const Values &b) const;

    AppInfo m_apps;
    QList<Proc> m_procs;
    QHash<QString, QList<int>> m_pidsOf;
    QHash<int, int> m_index; // pid → place in m_procs
    QList<Row> m_rows;
    QSet<QString> m_expanded;
    QString m_filter;
    QString m_sortKey = QStringLiteral("name");
    bool m_descending = false;
    int m_processCount = 0;
    int m_appCount = 0;
    uint m_uid;
};
