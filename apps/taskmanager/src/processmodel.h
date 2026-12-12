/*
    The process list like in the Windows 11 task manager: three sections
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
    };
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
    // ends all processes of a group ("app:…", "unit:…", "root:…") or one process ("pid:…");
    // force: SIGKILL instead of SIGTERM. Returns false if not all could be ended.
    Q_INVOKABLE bool end(const QString &key, bool force);
    // pids of a key (for the confirmation text)
    Q_INVOKABLE int countOf(const QString &key) const;
    // row of a key, -1 if not shown
    Q_INVOKABLE int indexOf(const QString &key) const;

    // ---- signals ------------------------------------------------------------
    // the signals Linux knows: [{ number, name ("SIGTERM"), description }]
    Q_INVOKABLE QVariantList signalList() const;
    // what to ask before sending sig to a key:
    //   self: true when the key holds only the task manager itself
    //   protectedName: a process of the desktop (KWin, Plasma's shell, the
    //     compositor's Xwayland, the session's message bus) that a stop
    //     would freeze; "" when there is none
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
    static bool isStopping(int sig);
    static bool isDestructive(int sig);
    static QString signalName(int sig);

Q_SIGNALS:
    void filterChanged();
    void sortChanged();
    void countsChanged();
    // ok: every process got the signal; message: why not
    void signalResult(const QString &key, int sig, bool ok, const QString &message);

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
    };
    void rebuild();
    QList<int> pidsOfKey(const QString &key) const;
    // name (comm) and owner of a process, from the last scan or /proc
    bool procInfo(int pid, QString *name, uint *uid) const;
    bool isProtected(int pid, const QString &name, uint uid) const;
    void finish(const QString &key, int sig, bool ok, const QString &message);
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
