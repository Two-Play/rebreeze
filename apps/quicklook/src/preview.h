/*
    The quick preview's state: the files it walks through, the one shown
    and what it is (which previewer shows it), and what the header can do
    with it (open it in its app, copy it, show it in its folder).

    It is also the app's D-Bus face (org.kde.rebreeze.quicklook,
    /QuickLook, org.kde.rebreeze.QuickLook): the next "rebreeze-quicklook
    <file>" and the file manager's Space reuse the window through it.

      show(files, index, token)    show files[index], the others by the arrow keys
      toggle(files, index, token)  the same, or close it when it is open
      update(files, index)         only when it is open: the selection moved
      hide()                       close it
      isShown()
      signal fileChanged(url)      the arrow keys moved to another file
      signal shownChanged(shown)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KJob>

#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QUrl>
#include <QVariant>

class QWindow;

class Preview : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.QuickLook")
    Q_PROPERTY(QStringList files READ files NOTIFY filesChanged)
    Q_PROPERTY(int count READ count NOTIFY filesChanged)
    Q_PROPERTY(int index READ index WRITE setIndex NOTIFY currentChanged)
    // url, path, name, folder, mime, typeName, icon, kind, size, sizeText,
    // modified, created, isDir, exists, animated, appName, appIcon, local
    Q_PROPERTY(QVariantMap current READ current NOTIFY currentChanged)
    Q_PROPERTY(bool shown READ shown WRITE setShown NOTIFY shownChanged)
    // the files of an archive: [{ path, name, dir, size, sizeText, icon }]
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged)
    // { count, files, folders, size, sizeText, error } of an archive
    Q_PROPERTY(QVariantMap entriesInfo READ entriesInfo NOTIFY entriesChanged)
    Q_PROPERTY(bool entriesLoading READ entriesLoading NOTIFY entriesChanged)
    // a folder: { items, files, folders, size, sizeText, counting }
    Q_PROPERTY(QVariantMap folder READ folder NOTIFY folderChanged)

public:
    explicit Preview(QObject *parent = nullptr);

    QStringList files() const { return m_files; }
    int count() const { return int(m_files.size()); }
    int index() const { return m_index; }
    void setIndex(int index);
    QVariantMap current() const { return m_current; }
    bool shown() const { return m_shown; }
    void setShown(bool shown);
    QVariantList entries() const { return m_entries; }
    QVariantMap entriesInfo() const { return m_entriesInfo; }
    bool entriesLoading() const { return m_entriesJob; }
    QVariantMap folder() const { return m_folder; }

    // the file the command line names, and the others (--list)
    void setFiles(const QStringList &files, int index);

    // what previews a file: image, video, audio, pdf, text, markdown,
    // archive, font, model, folder, missing or other
    Q_INVOKABLE QVariantMap describe(const QUrl &url) const;
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    // the shown file in its app, or the open-with dialog when it has none
    Q_INVOKABLE void openDefault();
    // the file to the clipboard, to paste it elsewhere
    Q_INVOKABLE void copy();
    Q_INVOKABLE void showLocation();
    // the beginning of a text file: { text, truncated, binary }
    Q_INVOKABLE QVariantMap readText(int maxBytes) const;
    // brings the window up with the token the last request brought
    Q_INVOKABLE void activate(QWindow *window);
    // the clipboard's files (for tests)
    Q_INVOKABLE QStringList clipboardUrls() const;

public Q_SLOTS:
    Q_SCRIPTABLE void show(const QStringList &files, int index, const QString &token);
    Q_SCRIPTABLE void toggle(const QStringList &files, int index, const QString &token);
    Q_SCRIPTABLE void update(const QStringList &files, int index);
    Q_SCRIPTABLE void hide();
    Q_SCRIPTABLE bool isShown() const { return m_shown; }

Q_SIGNALS:
    void filesChanged();
    void currentChanged();
    void entriesChanged();
    void folderChanged();
    // over D-Bus too
    Q_SCRIPTABLE void shownChanged(bool shown);
    Q_SCRIPTABLE void fileChanged(const QString &url);
    // the app should open (to close the preview after it)
    void opened();
    void activateRequested();

private:
    void describeCurrent();
    void loadEntries();
    void loadFolder();
    void stopJobs();

    QStringList m_files;
    int m_index = -1;
    QVariantMap m_current;
    bool m_shown = false;
    QString m_token;
    QVariantList m_entries;
    QVariantMap m_entriesInfo;
    QPointer<KJob> m_entriesJob;
    QVariantMap m_folder;
    QPointer<KJob> m_folderJob;
};
