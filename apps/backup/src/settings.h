/*
    What to back up, where, how often and how long to keep it; kept in
    ~/.config/rebreeze-backuprc. The window and the background part
    (--scheduled, --watch) read the same file; a change in one reaches the
    other through KConfigWatcher.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "engine.h"
#include "retention.h"

#include <KConfigWatcher>
#include <KSharedConfig>

#include <QObject>
#include <QStringList>
#include <QVariantList>

#define BACKUP_SETTING(type, name, setter)                                                                                         \
    Q_PROPERTY(type name READ name WRITE setter NOTIFY changed)                                                                     \
public:                                                                                                                             \
    type name() const;                                                                                                              \
    void setter(const type &v);                                                                                                     \
                                                                                                                                    \
private:

class Settings : public QObject
{
    Q_OBJECT
    // the home folder, or chosen folders (sources)
    BACKUP_SETTING(bool, backupHome, setBackupHome)
    BACKUP_SETTING(QStringList, sources, setSources)
    // own exclusion patterns; the presets below come on top
    BACKUP_SETTING(QStringList, excludes, setExcludes)
    // the preset exclusions that are on: caches, trash, flatpak, downloads, build
    BACKUP_SETTING(QStringList, presets, setPresets)
    // drive (a USB disk, by its file system's UUID), folder or network
    BACKUP_SETTING(QString, targetKind, setTargetKind)
    BACKUP_SETTING(QString, targetPath, setTargetPath)
    BACKUP_SETTING(QString, targetDrive, setTargetDrive)
    BACKUP_SETTING(QString, targetName, setTargetName)
    // auto (restic if installed, else rsync), restic or rsync
    BACKUP_SETTING(QString, engine, setEngine)
    BACKUP_SETTING(bool, encrypted, setEncrypted)
    // the key of the password in the Secret Service
    BACKUP_SETTING(QString, repoId, setRepoId)
    // hourly, daily, weekly, plug (when the drive is plugged in) or manual
    BACKUP_SETTING(QString, schedule, setSchedule)
    BACKUP_SETTING(bool, pauseOnBattery, setPauseOnBattery)
    BACKUP_SETTING(bool, pauseOnMetered, setPauseOnMetered)
    BACKUP_SETTING(int, keepHourly, setKeepHourly)
    BACKUP_SETTING(int, keepDaily, setKeepDaily)
    BACKUP_SETTING(int, keepWeekly, setKeepWeekly)
    BACKUP_SETTING(int, keepMonthly, setKeepMonthly)
    // warn when the last backup is older than this many days (0: never)
    BACKUP_SETTING(int, warnDays, setWarnDays)
    // the window: system, light or dark
    BACKUP_SETTING(QString, theme, setTheme)
    BACKUP_SETTING(QString, page, setPage)

    // a target was chosen
    Q_PROPERTY(bool configured READ configured NOTIFY changed)
    // the engine in use: restic or rsync
    Q_PROPERTY(QString engineInUse READ engineInUse NOTIFY changed)
    // {id, name, patterns} of the presets
    Q_PROPERTY(QVariantList presetList READ presetList CONSTANT)

public:
    explicit Settings(QObject *parent = nullptr);

    bool configured() const;
    QString engineInUse() const;
    QVariantList presetList() const;

    // the folders a backup takes, the patterns it leaves out
    QStringList effectiveSources() const;
    QStringList effectiveExcludes() const;
    Backup::Policy policy() const;
    // the repository at a target folder (a drive's mount point, a folder,
    // a share), empty when the target is not there
    Backup::Repo repoAt(const QString &targetFolder) const;
    // the interval between scheduled backups in seconds (0: not by time)
    qint64 interval() const;

    Q_INVOKABLE void addSource(const QString &path);
    Q_INVOKABLE void removeSource(const QString &path);
    Q_INVOKABLE void addExclude(const QString &pattern);
    Q_INVOKABLE void removeExclude(const QString &pattern);
    Q_INVOKABLE void setPreset(const QString &id, bool on);
    // a new id for the password (a new encrypted backup)
    Q_INVOKABLE QString newRepoId();
    // re-read the file (tests, the other process wrote it)
    Q_INVOKABLE void reload();

Q_SIGNALS:
    void changed();

private:
    KConfigGroup group() const;
    void write(const char *key, const QVariant &value);

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
};
