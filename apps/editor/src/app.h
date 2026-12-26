/*
    What the window needs from outside QML: files and folders, the comment
    marks of a language, the session of open tabs (with the unsaved text,
    kept in the state folder), the folder tree of the side panel, and one
    window for all: a second start hands its files to the first over D-Bus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QFileSystemModel>
#include <QObject>
#include <QUrl>
#include <QVariant>

class QWindow;

class App : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.editor")
    // the files of the command line (absolute paths), and a line to go to
    Q_PROPERTY(QStringList startFiles READ startFiles CONSTANT)
    Q_PROPERTY(int startLine READ startLine CONSTANT)
    Q_PROPERTY(QString homePath READ homePath CONSTANT)
    // only the first editor keeps the session; others (--new-instance) leave it alone
    Q_PROPERTY(bool ownsSession READ ownsSession CONSTANT)

public:
    explicit App(const QStringList &files, int line, QObject *parent = nullptr);

    QStringList startFiles() const { return m_files; }
    int startLine() const { return m_line; }
    QString homePath() const;
    bool ownsSession() const { return m_ownsSession; }
    void setOwnsSession(bool owns) { m_ownsSession = owns; }

    // a running editor takes the files: true if it did (this one may end)
    static bool handOver(const QStringList &files);
    // this one is the editor others hand their files to
    bool registerService();

    Q_INVOKABLE bool exists(const QString &path) const;
    Q_INVOKABLE bool isDir(const QString &path) const;
    Q_INVOKABLE QString absolutePath(const QString &path) const;
    // the real file behind links, to tell that two paths are one file
    Q_INVOKABLE QString canonicalPath(const QString &path) const;
    Q_INVOKABLE QString fileName(const QString &path) const;
    Q_INVOKABLE QString folderOf(const QString &path) const;
    Q_INVOKABLE QString toLocalFile(const QUrl &url) const;
    Q_INVOKABLE QUrl toUrl(const QString &path) const;
    Q_INVOKABLE QString formatSize(qint64 bytes) const;
    // the icon name of a file's type
    Q_INVOKABLE QString iconFor(const QString &path) const;
    // {line, blockStart, blockEnd} for a KSyntaxHighlighting language name
    Q_INVOKABLE QVariantMap commentMarks(const QString &language) const;
    // the language for a first line like "#!/usr/bin/env python3", or ""
    Q_INVOKABLE QString languageFromContent(const QString &firstLine) const;

    // the session: [{path, untitled, encoding, lineEnding, language,
    // cursor, contentY, modified, text}], the text only for unsaved ones
    Q_INVOKABLE bool saveSession(const QVariantList &tabs, int current);
    Q_INVOKABLE QVariantMap loadSession() const;
    Q_INVOKABLE void clearSession();
    QString sessionFolder() const;

    // brings the window to the front (with the token of the starter)
    Q_INVOKABLE void activate(QWindow *window, const QString &token);

    // while a menu of the menu bar is open: where the pointer moves (also
    // outside the menu, which holds the pointer) and Left/Right in the
    // menu, so the bar can go over to the next menu like a menu bar does
    Q_INVOKABLE void trackMenuBar(bool on);

public Q_SLOTS:
    // over D-Bus: another start's files
    Q_SCRIPTABLE void open(const QStringList &files, const QString &activationToken);

Q_SIGNALS:
    void openRequested(const QStringList &files, const QString &activationToken);
    void menuPointerMoved(const QPointF &globalPosition);
    void menuStepRequested(int step);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    QStringList m_files;
    int m_line = 0;
    bool m_ownsSession = true;
    bool m_trackMenuBar = false;
    QPointF m_menuPointer;
};

// the folder tree of the side panel: the workspace folder, folders first,
// hidden files left out
class WorkspaceModel : public QFileSystemModel
{
    Q_OBJECT
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(QModelIndex folderIndex READ folderIndex NOTIFY folderChanged)

public:
    enum { IconNameRole = Qt::UserRole + 100, PathRole, IsFolderRole };
    explicit WorkspaceModel(QObject *parent = nullptr);

    QString folder() const { return m_folder; }
    void setFolder(const QString &f);
    QModelIndex folderIndex() const;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    int columnCount(const QModelIndex &parent = QModelIndex()) const override;
    Q_INVOKABLE QModelIndex indexFor(const QString &path) const;

Q_SIGNALS:
    void folderChanged();

private:
    QString m_folder;
};

#ifdef REBREEZE_TEST_HOOKS
// development only: pictures, the clipboard and files for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE void setClipboardText(const QString &text);
    Q_INVOKABLE QString env(const QString &name) const;
    // bytes as hexadecimal text ("efbbbf41…"), to check encodings exactly
    Q_INVOKABLE QString readHex(const QString &path) const;
    Q_INVOKABLE bool writeHex(const QString &path, const QString &hex);
    Q_INVOKABLE QString readUtf8(const QString &path) const;
    Q_INVOKABLE bool writeUtf8(const QString &path, const QString &text);
    Q_INVOKABLE bool remove(const QString &path);
    Q_INVOKABLE qint64 elapsed() const;
};
#endif
