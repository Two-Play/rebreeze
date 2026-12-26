/*
    The recordings: every sound file in the recordings folder, newest
    first, with name, date, length and size, filtered by a search (names
    and transcripts).

    What the files themselves do not keep – markers, the waveform, the
    length when known exactly, a transcript – is kept in
    ~/.local/share/rebreeze-recorder (recordings.json, peaks/), by path,
    and moves along when a recording is renamed or edited here.

    Renaming, moving to the trash (KIO), showing in the file manager and
    sharing (copy, e-mail) are here too.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QByteArray>
#include <QHash>
#include <QJsonObject>
#include <QSet>
#include <QVariant>

class QFileSystemWatcher;
class QProcess;
class QTimer;

struct Recording {
    QString path;
    QString name;
    qint64 modified = 0;
    qint64 size = 0;
    qint64 duration = -1;
};

class Library : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString folder READ folder NOTIFY folderChanged)
    Q_PROPERTY(QString search READ search WRITE setSearch NOTIFY searchChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // all recordings, also those the search hides
    Q_PROPERTY(int total READ total NOTIFY countChanged)

public:
    enum Roles {
        PathRole = Qt::UserRole + 1,
        NameRole,
        FileNameRole,
        ModifiedRole,
        SizeRole,
        DurationRole,
        MarkersRole,
        TranscriptRole,
        FormatRole,
    };

    explicit Library(QObject *parent = nullptr);
    static Library *instance();

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString folder() const { return m_folder; }
    void setFolder(const QString &folder);
    QString search() const { return m_search; }
    void setSearch(const QString &v);
    int count() const { return m_shown.size(); }
    int total() const { return m_all.size(); }

    Q_INVOKABLE void rescan();
    // one recording as a map (path, name, fileName, modified, size, duration, markers, transcript, format)
    Q_INVOKABLE QVariantMap get(const QString &path) const;
    Q_INVOKABLE int indexOf(const QString &path) const;
    Q_INVOKABLE QString pathAt(int row) const;

    // "1:05", "1:02:03"
    Q_INVOKABLE QString durationText(qint64 ms) const;
    // "2.4 MB"
    Q_INVOKABLE QString sizeText(qint64 bytes) const;
    // "Today, 14:03", "Yesterday, 9:12", "12 December 2026"
    Q_INVOKABLE QString dateText(qint64 ms) const;

    // the waveform (one peak per 50 ms); computes it when not yet known
    Q_INVOKABLE QByteArray peaks(const QString &path);
    Q_INVOKABLE QVariantList markers(const QString &path) const;
    Q_INVOKABLE void addMarker(const QString &path, qint64 ms);
    Q_INVOKABLE void removeMarker(const QString &path, int index);
    Q_INVOKABLE QString transcript(const QString &path) const;
    void setTranscript(const QString &path, const QString &text);

    // a new name (without the extension); the error, or empty when done
    Q_INVOKABLE QString rename(const QString &path, const QString &name);
    // to the trash; trashed(path) or failed(path, error) follows
    Q_INVOKABLE void trash(const QString &path);
    Q_INVOKABLE void showInFolder(const QString &path);
    Q_INVOKABLE void copyFile(const QString &path);
    Q_INVOKABLE void email(const QString &path);
    Q_INVOKABLE void openWith(const QString &path);
    // a text file next to the recording with the transcript; its path
    Q_INVOKABLE QString saveTranscript(const QString &path);

    // a recording that was just made or edited: what it keeps
    void adopt(const QString &path, qint64 duration, const QList<qint64> &markers, const QByteArray &peaks);
    // moves what is kept for one path to another (overwriting edits)
    void forget(const QString &path);
    QList<qint64> markerList(const QString &path) const;
    QByteArray storedPeaks(const QString &path) const;

    // tests: what would have been opened or sent instead of opening it
    Q_INVOKABLE QString lastRequest() const { return m_lastRequest; }

Q_SIGNALS:
    void folderChanged();
    void searchChanged();
    void countChanged();
    void peaksReady(const QString &path);
    void changedRecording(const QString &path);
    void trashed(const QString &path);
    void failed(const QString &path, const QString &error);
    void renamed(const QString &from, const QString &to);

private:
    void applyFilter();
    void loadIndex();
    void saveIndex();
    QJsonObject entry(const QString &path) const;
    void setEntry(const QString &path, const QJsonObject &e);
    QString peaksFile(const QString &path) const;
    void probeNext();
    void computePeaksNext();
    void updateRecording(const QString &path);

    QString m_folder;
    QString m_search;
    QList<Recording> m_all;
    QList<int> m_shown;
    QJsonObject m_index;
    QFileSystemWatcher *m_watcher;
    QTimer *m_rescan;
    QStringList m_probeQueue;
    QProcess *m_probe = nullptr;
    QStringList m_peaksQueue;
    QProcess *m_peaksProcess = nullptr;
    QByteArray m_peaksPcm;
    QSet<QString> m_peaksFailed;
    QString m_lastRequest;
    bool m_test;
    static Library *s_instance;
};
