/*
    One backup like a folder: its entries, a search through it (or all
    backups), a preview of a file, the older versions of one file, and
    restoring a file or folder to its place or elsewhere.

    Restoring never writes over anything quietly: the backup goes into a
    hidden folder next to where it belongs and is then moved into place.
    "Keep both" gives it a new name ("report (restored 7 Dec).txt");
    "Replace" moves what is there to the trash first.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QFutureWatcher>
#include <QObject>
#include <QVariantList>
#include <QtConcurrentRun>

class Backups;

class Timeline : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString snapshot READ snapshot NOTIFY browsed)
    Q_PROPERTY(QString path READ path NOTIFY browsed)
    // Entry::toMap(), folders first
    Q_PROPERTY(QVariantList entries READ entries NOTIFY browsed)
    Q_PROPERTY(QString error READ error NOTIFY browsed)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

    Q_PROPERTY(QString searchText READ searchText NOTIFY searched)
    Q_PROPERTY(QVariantList results READ results NOTIFY searched)

    // text, image, folder, none (too big or not readable as text)
    Q_PROPERTY(QString previewKind READ previewKind NOTIFY previewed)
    Q_PROPERTY(QString previewText READ previewText NOTIFY previewed)
    Q_PROPERTY(QString previewImage READ previewImage NOTIFY previewed)
    Q_PROPERTY(QString previewPath READ previewPath NOTIFY previewed)

    // the versions of one file: Entry::toMap() and time (of the backup), newest first
    Q_PROPERTY(QString versionsPath READ versionsPath NOTIFY versionsChanged)
    Q_PROPERTY(QVariantList versions READ versions NOTIFY versionsChanged)

public:
    explicit Timeline(Backups *backups, QObject *parent = nullptr);

    QString snapshot() const { return m_snapshot; }
    QString path() const { return m_path; }
    QVariantList entries() const { return m_entries; }
    QString error() const { return m_error; }
    bool busy() const { return m_busy > 0; }
    QString searchText() const { return m_searchText; }
    QVariantList results() const { return m_results; }
    QString previewKind() const { return m_previewKind; }
    QString previewText() const { return m_previewText; }
    QString previewImage() const { return m_previewImage; }
    QString previewPath() const { return m_previewPath; }
    QString versionsPath() const { return m_versionsPath; }
    QVariantList versions() const { return m_versions; }

    Q_INVOKABLE void browse(const QString &snapshot, const QString &path);
    // the folder above, or nothing at the top of the backup's folders
    Q_INVOKABLE void up();
    // the topmost folder of the backup that has more than one entry (the
    // home folder, usually)
    Q_INVOKABLE void browseHome(const QString &snapshot);
    // empty snapshot: all backups
    Q_INVOKABLE void search(const QString &text, bool allBackups);
    Q_INVOKABLE void clearSearch();
    Q_INVOKABLE void preview(const QString &snapshot, const QString &path, bool dir);
    Q_INVOKABLE void findVersions(const QString &path);
    // destination: a folder, or empty for the original place; mode: keep or replace
    Q_INVOKABLE void restore(const QString &snapshot, const QString &path, const QString &destination, const QString &mode);
    // what is at the original place now: none, same or other
    Q_INVOKABLE bool existsNow(const QString &path) const;

Q_SIGNALS:
    void browsed();
    void busyChanged();
    void searched();
    void previewed();
    void versionsChanged();
    // where: the restored file or folder
    void restored(bool ok, const QString &where, const QString &message);

private:
    template<typename T>
    void async(std::function<T()> job, std::function<void(T)> done)
    {
        ++m_busy;
        Q_EMIT busyChanged();
        auto *w = new QFutureWatcher<T>(this);
        connect(w, &QFutureWatcherBase::finished, this, [this, w, done] {
            --m_busy;
            Q_EMIT busyChanged();
            done(w->result());
            w->deleteLater();
        });
        w->setFuture(QtConcurrent::run(job));
    }

    Backups *m_backups;
    QString m_snapshot;
    QString m_path;
    QVariantList m_entries;
    QString m_error;
    int m_busy = 0;
    int m_browseTicket = 0;
    int m_previewTicket = 0;
    QString m_searchText;
    QVariantList m_results;
    QString m_previewKind;
    QString m_previewText;
    QString m_previewImage;
    QString m_previewPath;
    QString m_versionsPath;
    QVariantList m_versions;
};

// restores into place from a stage folder (shared with the system
// snapshots): moves stage + path to destination (the original place when
// empty); returns the final path, or empty with error set
QString placeRestored(const QString &stagedItem, const QString &originalPath, const QString &destination, const QString &mode,
                      const QDateTime &backupTime, QString *error);
