/*
    The engines that do the actual work. The app writes no backup format
    of its own; it drives one of two proven tools:

    - restic (preferred): a repository of deduplicated, compressed and
      encrypted chunks. Every backup is a full snapshot that only stores
      what changed. It can check itself, and backups can be removed in any
      order. Without a password the repository is created with
      --insecure-no-password (restic 0.17 or later). The password never
      lands in a file: restic asks for it with --password-command, which
      reads it from the Secret Service (KWallet or GNOME Keyring).
    - rsync --link-dest (when restic is not installed): every backup is a
      plain folder <target>/rebreeze-backup-rsync/<host>/<time>/; files
      that did not change are hard links to the previous backup, so they
      take no space again. Readable without any tool, but not encrypted and
      without deduplication across files.

    Backups keep absolute paths in both: /home/test/Documents/a.txt is
    /home/test/Documents/a.txt in every backup.

    All calls block; the app runs them on a worker thread (Jobs). One
    engine object per job, made from a Repo (a plain value).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QString>
#include <QStringList>
#include <QVariantMap>

#include <functional>
#include <memory>

namespace Backup
{
struct Repo {
    QString engine;      // "restic" or "rsync"
    QString location;    // a folder, or for restic also sftp:user@host:/path
    bool encrypted = false;
    QString secretId;    // the key of the password in the Secret Service
    QString host;        // backups are tagged with this computer's name
};

struct Snapshot {
    QString id;          // restic's id; for rsync the folder name
    QString shortId;
    QDateTime time;
    QStringList paths;
    qint64 added = -1;   // bytes this backup needed on the target
    qint64 total = -1;   // bytes of all files in it
    qint64 files = -1;
    QVariantMap toMap() const;
};

struct Entry {
    QString name;
    QString path;        // absolute, as on the computer
    bool dir = false;
    qint64 size = 0;
    QDateTime mtime;
    QString snapshot;    // which backup (search results, versions)
    QVariantMap toMap() const;
};

struct Result {
    bool ok = true;
    QString error;       // one line for people
    QString detail;      // the tool's own output
    static Result fail(const QString &error, const QString &detail = {})
    {
        return {false, error, detail};
    }
};

using Progress = std::function<void(double fraction, const QString &current)>;

class Engine
{
public:
    virtual ~Engine() = default;
    static std::unique_ptr<Engine> create(const Repo &repo);
    // restic, if installed (an empty string if not)
    static QString resticPath();
    static QString resticVersion();
    static bool rsyncAvailable();

    virtual QString name() const = 0;
    virtual bool available() const = 0;
    // the repository is there and can be opened (with its password)
    virtual bool exists() = 0;
    // creates the repository (with its password from the Secret Service)
    virtual Result init() = 0;
    virtual Result backup(const QStringList &sources, const QStringList &excludes, const QDateTime &time, const Progress &progress,
                          QString *snapshotId) = 0;
    virtual QList<Snapshot> snapshots(Result *result) = 0;
    // the entries right inside a folder of a backup
    virtual QList<Entry> list(const QString &snapshot, const QString &dir, Result *result) = 0;
    // entries whose name contains text (case ignored), in one backup or all
    virtual QList<Entry> find(const QString &snapshot, const QString &text, Result *result) = 0;
    // the first bytes of a file in a backup
    virtual QByteArray read(const QString &snapshot, const QString &path, qint64 max, Result *result) = 0;
    // restores path (a file or folder) from a backup into stage, at
    // stage + path; the caller moves it to its place
    virtual Result restore(const QString &snapshot, const QString &path, const QString &stage) = 0;
    // removes backups and frees their space
    virtual Result remove(const QStringList &ids) = 0;
    // bytes the repository takes on the target (-1: unknown)
    virtual qint64 repoSize() = 0;
    // bytes removing this backup would free (-1: unknown)
    virtual qint64 freedBy(const QString &snapshot) = 0;

protected:
    // runs a program and waits; stdout into out, stderr into err
    static int run(const QString &program, const QStringList &args, const QStringList &env, QByteArray *out, QByteArray *err,
                   const std::function<void(const QByteArray &line)> &onLine = {}, int timeoutMs = -1, qint64 maxOut = -1);
};

// the exclusion rules in the engines' common form: a pattern with a slash
// is a path (absolute after ~ is expanded); one without matches that name
// anywhere
QStringList normalizedExcludes(const QStringList &patterns);
}
