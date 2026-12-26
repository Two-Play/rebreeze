/*
    "Find in files": searches the text files of a folder (and the folders
    in it) in the background and lists every matching line. A list model
    for QML: one row per match, grouped by file.

    Hidden folders (.git …), files that are not text and files larger than
    the editor opens are skipped.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QPointer>
#include <QThread>

#include <atomic>
#include <memory>

class FindInFiles : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY stateChanged)
    // matches, and in how many files; files looked at
    Q_PROPERTY(int matchCount READ matchCount NOTIFY stateChanged)
    Q_PROPERTY(int fileCount READ fileCount NOTIFY stateChanged)
    Q_PROPERTY(int searchedFiles READ searchedFiles NOTIFY stateChanged)
    Q_PROPERTY(QString folder READ folder NOTIFY stateChanged)
    Q_PROPERTY(QString pattern READ pattern NOTIFY stateChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
    // the search stopped at the limit of matches
    Q_PROPERTY(bool truncated READ truncated NOTIFY stateChanged)

public:
    enum Roles {
        FilePathRole = Qt::UserRole + 1,
        RelativePathRole,
        LineRole,          // 1-based
        ColumnRole,        // 1-based, in characters
        LengthRole,
        PreviewRole,       // the line, shortened around the match
        PreviewStartRole,  // where the match is in the preview
    };

    explicit FindInFiles(QObject *parent = nullptr);
    ~FindInFiles() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool running() const { return m_running; }
    int matchCount() const { return int(m_rows.size()); }
    int fileCount() const { return m_fileCount; }
    int searchedFiles() const { return m_searched; }
    QString folder() const { return m_folder; }
    QString pattern() const { return m_pattern; }
    QString error() const { return m_error; }
    bool truncated() const { return m_truncated; }

    // flags as EditorView's find flags; filters: "*.cpp *.h" (empty: all)
    Q_INVOKABLE void start(const QString &folder, const QString &pattern, int flags, const QString &filters);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clear();
    // the row as a map (filePath, line, column, length …)
    Q_INVOKABLE QVariantMap get(int row) const;
    // waits until the search is done (tests)
    Q_INVOKABLE bool wait(int msecs);

    struct Row {
        QString path;
        int line;
        int column;
        int length;
        QString preview;
        int previewStart;
    };

Q_SIGNALS:
    void stateChanged();
    void finished();

private:
    void addRows(const QList<Row> &rows, int searched);
    void done(int searched, bool truncated);

    QList<Row> m_rows;
    QSet<QString> m_files;
    int m_fileCount = 0;
    int m_searched = 0;
    bool m_running = false;
    bool m_truncated = false;
    QString m_folder;
    QString m_pattern;
    QString m_error;
    QThread *m_thread = nullptr;
    std::shared_ptr<std::atomic<bool>> m_cancel;
    int m_generation = 0;
};
