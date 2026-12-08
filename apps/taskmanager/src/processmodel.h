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
    };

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

Q_SIGNALS:
    void filterChanged();
    void sortChanged();
    void countsChanged();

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
    bool lessThan(const Values &a, const Values &b) const;

    AppInfo m_apps;
    QList<Proc> m_procs;
    QHash<QString, QList<int>> m_pidsOf;
    QList<Row> m_rows;
    QSet<QString> m_expanded;
    QString m_filter;
    QString m_sortKey = QStringLiteral("name");
    bool m_descending = false;
    int m_processCount = 0;
    int m_appCount = 0;
    uint m_uid;
};
