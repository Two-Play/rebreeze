/*
    The backups: runs one (now, or when the schedule says so), cleans up
    after the retention rules, and keeps what the status page shows – the
    last and next backup, the space on the target, what each backup needed
    and would free, and the history. The window and the background part
    (--scheduled from the systemd timer, --watch for drives) share the
    state in $XDG_STATE_HOME/rebreeze-backup/state.json and a lock, so two
    never run at once.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "engine.h"
#include "retention.h"

#include <QDateTime>
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QJsonObject>
#include <QObject>
#include <QtConcurrentRun>

class Settings;
class System;
class Drives;

class Backups : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(QString currentFile READ currentFile NOTIFY progressChanged)
    // backup, cleanup or "" (what the running job does)
    Q_PROPERTY(QString phase READ phase NOTIFY runningChanged)

    Q_PROPERTY(QDateTime lastSuccess READ lastSuccess NOTIFY stateChanged)
    Q_PROPERTY(QDateTime lastAttempt READ lastAttempt NOTIFY stateChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY stateChanged)
    Q_PROPERTY(QString lastWarning READ lastWarning NOTIFY stateChanged)
    // {time, ok, error, added, seconds, removed}
    Q_PROPERTY(QVariantList history READ history NOTIFY stateChanged)
    // the next scheduled backup (invalid: on plug-in, manual, or not set up)
    Q_PROPERTY(QDateTime nextRun READ nextRun NOTIFY stateChanged)
    // the last backup is older than the setting's days
    Q_PROPERTY(bool stale READ stale NOTIFY stateChanged)
    // battery, metered or "": why a scheduled backup waits
    Q_PROPERTY(QString pausedReason READ pausedReason NOTIFY stateChanged)

    // the target: reachable, its free and total space, the backups' use
    Q_PROPERTY(bool targetReady READ targetReady NOTIFY targetChanged)
    Q_PROPERTY(QString targetFolder READ targetFolder NOTIFY targetChanged)
    Q_PROPERTY(qint64 targetFree READ targetFree NOTIFY targetChanged)
    Q_PROPERTY(qint64 targetTotal READ targetTotal NOTIFY targetChanged)
    Q_PROPERTY(qint64 repoSize READ repoSize NOTIFY targetChanged)
    // the backups at the target, oldest first: Snapshot::toMap() and
    // frees (bytes removing it would free, -1 unknown), kept (retention)
    Q_PROPERTY(QVariantList snapshots READ snapshots NOTIFY snapshotsChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY snapshotsChanged)
    Q_PROPERTY(QString snapshotsError READ snapshotsError NOTIFY snapshotsChanged)
    // how many backups the retention rules would remove now
    Q_PROPERTY(int pruneCount READ pruneCount NOTIFY snapshotsChanged)

    // the tools
    Q_PROPERTY(bool resticInstalled READ resticInstalled CONSTANT)
    Q_PROPERTY(QString resticVersion READ resticVersion CONSTANT)
    Q_PROPERTY(bool rsyncInstalled READ rsyncInstalled CONSTANT)
    Q_PROPERTY(bool secretsAvailable READ secretsAvailable CONSTANT)
    // the password of the encrypted backup is in the password store
    Q_PROPERTY(bool passwordStored READ passwordStored NOTIFY passwordChanged)

public:
    Backups(Settings *settings, System *system, Drives *drives, QObject *parent = nullptr);

    bool running() const { return m_running; }
    double progress() const { return m_progress; }
    QString currentFile() const { return m_currentFile; }
    QString phase() const { return m_phase; }
    QDateTime lastSuccess() const;
    QDateTime lastAttempt() const;
    QString lastError() const;
    QString lastWarning() const;
    QVariantList history() const;
    QDateTime nextRun() const;
    bool stale() const;
    QString pausedReason() const { return m_paused; }
    bool targetReady() const { return !m_targetFolder.isEmpty(); }
    QString targetFolder() const { return m_targetFolder; }
    qint64 targetFree() const { return m_free; }
    qint64 targetTotal() const { return m_total; }
    qint64 repoSize() const { return m_repoSize; }
    QVariantList snapshots() const { return m_snapshots; }
    bool loading() const { return m_loading; }
    QString snapshotsError() const { return m_snapshotsError; }
    int pruneCount() const;
    bool resticInstalled() const;
    QString resticVersion() const;
    bool rsyncInstalled() const;
    bool secretsAvailable() const;
    bool passwordStored() const { return m_passwordStored; }

    // the repository at the target as it is now; location empty when the
    // target is not there. mount: mount a plugged-in drive.
    Backup::Repo currentRepo(bool mount = false);
    // the target folder (or sftp: location); empty when not there
    QString resolveTarget(bool mount);

    Q_INVOKABLE void backupNow();
    // re-reads the target, its backups and the space
    Q_INVOKABLE void refresh();
    // applies the retention rules now
    Q_INVOKABLE void cleanUp();
    Q_INVOKABLE void removeSnapshot(const QString &id);
    // keeps the password of the encrypted backup (a new id if none)
    Q_INVOKABLE bool setPassword(const QString &password);
    Q_INVOKABLE void forgetPassword();
    // what the retention rules would keep with other numbers (preview)
    Q_INVOKABLE int wouldRemove(int hourly, int daily, int weekly, int monthly) const;

    // the background part: runs a backup if one is due and the computer
    // may (power, network); notifies on failure and when the last backup
    // is too old. Blocks. Returns the exit code for the program.
    int runScheduled(bool plugEvent);

Q_SIGNALS:
    void runningChanged();
    void progressChanged();
    void stateChanged();
    void targetChanged();
    void snapshotsChanged();
    void passwordChanged();
    // a backup ended (the window shows it)
    void finished(bool ok, const QString &message);

private:
    struct Outcome {
        Backup::Result result;
        QString id;
        int removed = 0;
        qint64 seconds = 0;
        qint64 added = -1;
    };
    Outcome work(const Backup::Repo &repo, const QStringList &sources, const QStringList &excludes, const QDateTime &time,
                 const Backup::Policy &policy);
    void record(const Outcome &o, const QDateTime &time);
    void loadState();
    void saveState();
    void setPaused(const QString &reason);
    void warnIfStale();
    void updateTarget();
    QStringList excludesFor(const QString &target) const;

    template<typename T>
    void async(std::function<T()> job, std::function<void(T)> done)
    {
        auto *w = new QFutureWatcher<T>(this);
        connect(w, &QFutureWatcherBase::finished, this, [w, done] {
            done(w->result());
            w->deleteLater();
        });
        w->setFuture(QtConcurrent::run(job));
    }

    Settings *m_settings;
    System *m_system;
    Drives *m_drives;
    QJsonObject m_state;
    QFileSystemWatcher m_watcher;
    bool m_running = false;
    double m_progress = 0;
    QString m_currentFile;
    QString m_phase;
    QString m_paused;
    QString m_targetFolder;
    qint64 m_free = -1;
    qint64 m_total = -1;
    qint64 m_repoSize = -1;
    QVariantList m_snapshots;
    bool m_loading = false;
    QString m_snapshotsError;
    bool m_passwordStored = false;
    int m_refreshes = 0;
};
