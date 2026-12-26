/*
    All notes, one Markdown file each in ~/.local/share/rebreeze-notes
    (see markdown.h for the format). Deleted notes wait 30 days in the
    folder .trash before they go for good; pictures are in images.

    Changes are written a moment later (autosave), and changes from
    outside (another editor, a sync folder) are read back in: the folder
    is watched.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "markdown.h"

#include <QAbstractListModel>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QImage>
#include <QSet>
#include <QSortFilterProxyModel>
#include <QTimer>
#include <QUrl>

struct Note {
    QString id;
    QString path;
    Markdown::File file;  // the front matter as read (other programs' keys stay)
    QString body;
    QString color;
    int x = -1, y = -1, width = 0, height = 0;
    QDateTime created, modified, deleted;
    bool pinned = false, archived = false, open = false, collapsed = false, above = false;
    // for the overview
    QString title, preview, progress, search;
    // the file as last written or read, to tell own changes from others'
    QByteArray written;
    QDateTime fileTime;
    qint64 fileSize = -1;
};

class NoteStore : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString folder READ folder CONSTANT)
    Q_PROPERTY(QUrl folderUrl READ folderUrl CONSTANT)
    Q_PROPERTY(int count READ activeCount NOTIFY countsChanged)
    Q_PROPERTY(int trashCount READ trashCount NOTIFY countsChanged)
    Q_PROPERTY(int openCount READ openCount NOTIFY countsChanged)
    // KNotes' notes exist and can be imported
    Q_PROPERTY(bool knotesAvailable READ knotesAvailable NOTIFY countsChanged)
    Q_PROPERTY(QStringList colors READ colors CONSTANT)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        TitleRole,
        PreviewRole,
        ProgressRole,
        MarkdownRole,
        ColorRole,
        XRole,
        YRole,
        WidthRole,
        HeightRole,
        CreatedRole,
        ModifiedRole,
        DeletedRole,
        PinnedRole,
        ArchivedRole,
        OpenRole,
        CollapsedRole,
        AboveRole,
        SearchRole,
    };
    Q_ENUM(Roles)

    static constexpr int TrashDays = 30;

    // folder: empty for the usual one (REBREEZE_NOTES_DIR overrides it)
    explicit NoteStore(const QString &folder = QString(), QObject *parent = nullptr);
    ~NoteStore() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString folder() const { return m_folder; }
    QUrl folderUrl() const { return QUrl::fromLocalFile(m_folder + u'/'); }
    int activeCount() const;
    int trashCount() const;
    int openCount() const;
    bool knotesAvailable() const;
    QStringList colors() const;

    const Note *note(const QString &id) const;

    // a new note, open on the desktop; its id
    // x, y: where (-1: where KWin puts it)
    Q_INVOKABLE QString create(const QString &color = QString(), const QString &markdown = QString(), int x = -1, int y = -1);
    Q_INVOKABLE QVariantMap get(const QString &id) const;
    Q_INVOKABLE QString markdown(const QString &id) const;
    Q_INVOKABLE bool exists(const QString &id) const { return note(id) != nullptr; }
    Q_INVOKABLE QString path(const QString &id) const;
    Q_INVOKABLE QString title(const QString &id) const;

    Q_INVOKABLE void setMarkdown(const QString &id, const QString &markdown);
    Q_INVOKABLE void setColor(const QString &id, const QString &color);
    Q_INVOKABLE void setPosition(const QString &id, int x, int y);
    Q_INVOKABLE void setSize(const QString &id, int width, int height);
    Q_INVOKABLE void setPinned(const QString &id, bool pinned);
    Q_INVOKABLE void setArchived(const QString &id, bool archived);
    Q_INVOKABLE void setOpen(const QString &id, bool open);
    Q_INVOKABLE void setCollapsed(const QString &id, bool collapsed);
    Q_INVOKABLE void setAbove(const QString &id, bool above);
    // all notes that are not archived on the desktop, or none
    Q_INVOKABLE void showAll();
    Q_INVOKABLE void hideAll();

    // into "Recently deleted", back, and for good
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void restore(const QString &id);
    Q_INVOKABLE void purge(const QString &id);
    Q_INVOKABLE void emptyTrash();
    // notes deleted more than 30 days ago go for good; how many
    Q_INVOKABLE int purgeOld();
    // days until a deleted note goes for good
    Q_INVOKABLE int daysLeft(const QString &id) const;

    // a picture for a note: saved in images, its name for the text
    QString saveImage(const QString &id, const QImage &image);
    QString imagePath(const QString &name) const;

    // one note as a Markdown file (pictures in a folder beside it)
    Q_INVOKABLE bool exportNote(const QString &id, const QUrl &file);
    // a Markdown or text file as a new note; its id, empty on failure
    Q_INVOKABLE QString importFile(const QUrl &file);
    // KNotes' notes (not imported before); how many
    Q_INVOKABLE int importKNotes();

    // write what is waiting now (before quitting)
    Q_INVOKABLE void flush();
    // read the folder again now instead of waiting for the watcher
    Q_INVOKABLE void rescan();

Q_SIGNALS:
    void countsChanged();
    // a note's text was changed by another program
    void bodyReplaced(const QString &id);
    // a note was added (new, imported, restored, or by another program)
    void added(const QString &id);
    // something about a note changed (the window follows)
    void noteChanged(const QString &id);

private:
    int indexOf(const QString &id) const;
    Note *find(const QString &id);
    QString newId() const;
    void loadAll();
    bool readFile(const QString &path, Note &n);
    void apply(Note &n, const Markdown::File &f);
    void refreshText(Note &n);
    void touch(int row, const QList<int> &roles = {});
    void schedule(const QString &id);
    void save(Note &n);
    QString trashFolder() const { return m_folder + QStringLiteral("/.trash"); }
    void watch();
    void scheduleScan();
    void scan();
    int addNote(Note n);
    void removeRow(int row);
    QString importMarkdown(const QString &body, const QString &baseDir, const QString &color, const QList<QPair<QString, QString>> &extra);
    QStringList knotesFiles() const;

    QString m_folder;
    QList<Note> m_notes;
    QSet<QString> m_dirty;
    QTimer m_saveTimer;
    QTimer m_scanTimer;
    QFileSystemWatcher m_watcher;
};

// the notes for a view: the desktop's, the overview's (search, colour),
// the archive's or the recently deleted
class NoteFilter : public QSortFilterProxyModel
{
    Q_OBJECT
    Q_PROPERTY(QObject *store READ store WRITE setStore NOTIFY storeChanged)
    // notes (not archived), archive, trash or desktop (the open ones)
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY modeChanged)
    Q_PROPERTY(QString search READ search WRITE setSearch NOTIFY searchChanged)
    // one colour, or empty for all
    Q_PROPERTY(QString color READ color WRITE setColor NOTIFY colorChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    explicit NoteFilter(QObject *parent = nullptr);

    QObject *store() const { return sourceModel(); }
    void setStore(QObject *store);
    QString mode() const { return m_mode; }
    void setMode(const QString &mode);
    QString search() const { return m_search; }
    void setSearch(const QString &search);
    QString color() const { return m_color; }
    void setColor(const QString &color);
    int count() const { return rowCount(); }

    Q_INVOKABLE QString idAt(int row) const;
    Q_INVOKABLE QStringList ids() const;

Q_SIGNALS:
    void storeChanged();
    void modeChanged();
    void searchChanged();
    void colorChanged();
    void countChanged();

protected:
    bool filterAcceptsRow(int row, const QModelIndex &parent) const override;
    bool lessThan(const QModelIndex &a, const QModelIndex &b) const override;

private:
    void refilter();
    QString m_mode = QStringLiteral("notes");
    QString m_search;
    QString m_color;
};
