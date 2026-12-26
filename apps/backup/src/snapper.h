/*
    The system's own snapshots: Btrfs snapshots that snapper takes of /
    (config "conf" or "root") and /home (config "home"). Shown read-only:
    the list with the space each holds, the disk's free space with a
    warning before snapshots fill it, browsing one like a folder, and
    copying files out of it.

    Everything that changes snapper (timeline limits, removing snapshots,
    a clean-up) needs the administrator: it runs as "pkexec snapper …",
    so polkit asks for the password, and the window says so on the button.
    In test mode these commands are only recorded (rootCommands), never
    run, and snapper itself is the test's fake (REBREEZE_BACKUP_SNAPPER) –
    never the real one.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QFutureWatcher>
#include <QObject>
#include <QVariantList>
#include <QtConcurrentRun>

class Snapper : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    // {name, subvolume}
    Q_PROPERTY(QVariantList configs READ configs NOTIFY changed)
    Q_PROPERTY(QString config READ config WRITE setConfig NOTIFY changed)
    // {number, date, type, description, cleanup, used (bytes, -1 unknown), userdata}
    Q_PROPERTY(QVariantList snapshots READ snapshots NOTIFY changed)
    // TIMELINE_LIMIT_HOURLY … and other settings of the config
    Q_PROPERTY(QVariantMap settings READ settings NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(bool loading READ loading NOTIFY changed)
    // the file system of the config's subvolume
    Q_PROPERTY(qint64 diskTotal READ diskTotal NOTIFY changed)
    Q_PROPERTY(qint64 diskFree READ diskFree NOTIFY changed)
    // what all snapshots of the config hold alone (-1: quotas are off)
    Q_PROPERTY(qint64 snapshotsUsed READ snapshotsUsed NOTIFY changed)
    // the disk is nearly full (under 10 % or 5 GB free)
    Q_PROPERTY(bool diskLow READ diskLow NOTIFY changed)

    // browsing one snapshot
    Q_PROPERTY(int browsing READ browsing NOTIFY browsed)
    Q_PROPERTY(QString browsePath READ browsePath NOTIFY browsed)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY browsed)
    Q_PROPERTY(QString browseError READ browseError NOTIFY browsed)

    // tests: the administrator commands that would have run
    Q_PROPERTY(QStringList rootCommands READ rootCommands NOTIFY rootCommandsChanged)
    Q_PROPERTY(bool rootBusy READ rootBusy NOTIFY rootCommandsChanged)

public:
    explicit Snapper(QObject *parent = nullptr);

    bool available() const;
    QVariantList configs() const { return m_configs; }
    QString config() const { return m_config; }
    void setConfig(const QString &c);
    QVariantList snapshots() const { return m_snapshots; }
    QVariantMap settings() const { return m_settings; }
    QString error() const { return m_error; }
    bool loading() const { return m_loading; }
    qint64 diskTotal() const { return m_total; }
    qint64 diskFree() const { return m_free; }
    qint64 snapshotsUsed() const;
    bool diskLow() const;
    int browsing() const { return m_browsing; }
    QString browsePath() const { return m_browsePath; }
    QVariantList entries() const { return m_entries; }
    QString browseError() const { return m_browseError; }
    QStringList rootCommands() const { return m_rootCommands; }
    bool rootBusy() const { return m_rootBusy; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void browse(int number, const QString &path);
    Q_INVOKABLE void closeBrowse();
    // the subvolume of the config (/ or /home)
    Q_INVOKABLE QString subvolume() const;
    // copies a file or folder out of a snapshot: to destination, or to its
    // place when empty (only where the user may write)
    Q_INVOKABLE void restore(int number, const QString &path, const QString &destination, const QString &mode);
    Q_INVOKABLE bool canRestoreInPlace(const QString &path) const;

    // as the administrator (polkit)
    Q_INVOKABLE void setLimits(int hourly, int daily, int weekly, int monthly, int yearly);
    Q_INVOKABLE void removeSnapshots(const QList<int> &numbers);
    Q_INVOKABLE void cleanUp();

Q_SIGNALS:
    void changed();
    void browsed();
    void rootCommandsChanged();
    void restored(bool ok, const QString &where, const QString &message);
    void rootDone(bool ok, const QString &message);

private:
    QString snapper() const;
    QString snapshotRoot(int number) const;
    void runAsRoot(const QStringList &args);

    QVariantList m_configs;
    QString m_config;
    QVariantList m_snapshots;
    QVariantMap m_settings;
    QString m_error;
    bool m_loading = false;
    qint64 m_total = -1;
    qint64 m_free = -1;
    int m_browsing = -1;
    QString m_browsePath;
    QVariantList m_entries;
    QString m_browseError;
    QStringList m_rootCommands;
    bool m_rootBusy = false;
    int m_ticket = 0;
};
