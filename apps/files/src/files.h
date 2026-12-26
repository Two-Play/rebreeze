/*
    Everything the views do with files: open (with), copy, cut, paste,
    rename, trash and delete, new folders and documents, drag and drop,
    undo – all through KIO, so progress shows in the notifications and in
    the taskbar, and conflicts get KDE's usual dialogs. Also the app's own
    settings (view, sorting, hidden files, panes).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigGroup>

#include <QElapsedTimer>
#include <QObject>
#include <QSet>
#include <QWindow>
#include <QUrl>
#include <QVariant>

#include <functional>

class QQuickItem;
class KJob;

// folder path and a name: "/" + "x" is "/x", not "//x" (under a root)
inline QString joinPath(const QString &folder, const QString &name)
{
    return folder.endsWith(u'/') ? folder + name : folder + u'/' + name;
}

class Files : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool canPaste READ canPaste NOTIFY clipboardChanged)
    // what was cut, shown faded until it is pasted
    Q_PROPERTY(QStringList cutUrls READ cutUrls NOTIFY clipboardChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(QString undoText READ undoText NOTIFY undoChanged)
    Q_PROPERTY(bool singleClick READ singleClick NOTIFY settingsChanged)
    Q_PROPERTY(QUrl homeUrl READ homeUrl CONSTANT)
    // what a drag over a folder would do ("Move to “Music”"), "" without one
    Q_PROPERTY(QString dragHint READ dragHint NOTIFY dragHintChanged)
    // the last copies, moves and deletions, newest first:
    // {title, time, state: running/done/partial/failed/cancelled, error, done: [path], open: [path]}
    Q_PROPERTY(QVariantList operations READ operations NOTIFY operationsChanged)

    // the app's own settings, kept in rebreeze-filesrc
    Q_PROPERTY(QString viewMode READ viewMode WRITE setViewMode NOTIFY settingsChanged)  // details, icons, tiles
    Q_PROPERTY(int iconSize READ iconSize WRITE setIconSize NOTIFY settingsChanged)      // in the icon view
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY settingsChanged)
    Q_PROPERTY(bool showDetailsPane READ showDetailsPane WRITE setShowDetailsPane NOTIFY settingsChanged)
    // the app draws its own title bar with the tabs in it (client side)
    // instead of KWin's (server side)
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY settingsChanged)
    // start with the tabs the window was closed with
    Q_PROPERTY(bool restoreTabs READ restoreTabs WRITE setRestoreTabs NOTIFY settingsChanged)
    Q_PROPERTY(bool showExtensions READ showExtensions WRITE setShowExtensions NOTIFY settingsChanged)
    Q_PROPERTY(bool checkboxes READ checkboxes WRITE setCheckboxes NOTIFY settingsChanged)
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY settingsChanged)
    Q_PROPERTY(QString groupKey READ groupKey WRITE setGroupKey NOTIFY settingsChanged)
    Q_PROPERTY(bool descending READ descending WRITE setDescending NOTIFY settingsChanged)
    Q_PROPERTY(int sidebarWidth READ sidebarWidth WRITE setSidebarWidth NOTIFY settingsChanged)
    // widths of the detail columns, "date,type,size,folder" in grid units
    Q_PROPERTY(QString columnWidths READ columnWidths WRITE setColumnWidths NOTIFY settingsChanged)

public:
    explicit Files(QObject *parent = nullptr);

    bool canPaste() const;
    QStringList cutUrls() const;
    bool canUndo() const;
    QString undoText() const;
    bool singleClick() const;
    QUrl homeUrl() const;

    QString viewMode() const;
    void setViewMode(const QString &m);
    int iconSize() const;
    void setIconSize(int s);
    bool showHidden() const;
    void setShowHidden(bool s);
    bool showDetailsPane() const;
    void setShowDetailsPane(bool s);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool s);
    bool restoreTabs() const;
    void setRestoreTabs(bool s);
    // the window as it was closed: {tabs: [{url, split, splitUrl, ratio, side}], current, width, height, maximized}
    Q_INVOKABLE QVariantMap session() const;
    Q_INVOKABLE void saveSession(const QVariantMap &session);
    bool showExtensions() const;
    void setShowExtensions(bool s);
    bool checkboxes() const;
    void setCheckboxes(bool s);
    QString sortKey() const;
    QString groupKey() const;
    void setGroupKey(const QString &k);
    void setSortKey(const QString &k);
    bool descending() const;
    void setDescending(bool d);
    int sidebarWidth() const;
    void setSidebarWidth(int w);
    QString columnWidths() const;
    void setColumnWidths(QString w);

    // opening
    Q_INVOKABLE void open(const QList<QUrl> &urls);
    Q_INVOKABLE void openWith(const QList<QUrl> &urls, const QString &storageId);
    Q_INVOKABLE void openWithDialog(const QList<QUrl> &urls);
    // apps that can open all of these types: [{id, name, iconName}], the default first
    Q_INVOKABLE QVariantList appsFor(const QStringList &mimeTypes) const;
    Q_INVOKABLE void openTerminal(const QUrl &folder);
    // our own properties window (Main.qml opens it)
    Q_INVOKABLE void properties(const QList<QUrl> &urls);
    // KDE's dialog, for what ours does not show (checksums, sharing …)
    Q_INVOKABLE void classicProperties(const QList<QUrl> &urls);
    Q_INVOKABLE void newWindow(const QUrl &url);
    // gives up the window's surface: shown again it is a new one, with the
    // frame its flags ask for then
    Q_INVOKABLE void releaseWindow(QWindow *window);

    // clipboard
    Q_INVOKABLE void copy(const QList<QUrl> &urls);
    Q_INVOKABLE void cut(const QList<QUrl> &urls);
    Q_INVOKABLE void paste(const QUrl &folder);
    Q_INVOKABLE void copyPath(const QList<QUrl> &urls);

    // changes
    Q_INVOKABLE void trash(const QList<QUrl> &urls);
    Q_INVOKABLE void remove(const QList<QUrl> &urls);
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void restore(const QList<QUrl> &urls);
    // why this name cannot be used, "" when it can
    Q_INVOKABLE QString renameError(const QUrl &url, const QString &newName) const;
    // "" when it worked, otherwise why not
    Q_INVOKABLE QString rename(const QUrl &url, const QString &newName);
    // renaming many at once. rule: {mode: "number", name, start, digits, before}
    // or {mode: "replace", find, replace, matchCase}; the extensions stay.
    // Gives [{name, newName, error}] in the order of the urls, error "" when
    // it can be done; taken: the names in the folder (for remote places)
    Q_INVOKABLE QVariantList renamePreview(const QList<QUrl> &urls, const QVariantList &dirs, const QVariantMap &rule,
                                           const QStringList &taken) const;
    // does what the preview shows, as one step for Undo; "" or why not
    Q_INVOKABLE QString renameMany(const QList<QUrl> &urls, const QVariantList &dirs, const QVariantMap &rule,
                                   const QStringList &taken);
    Q_INVOKABLE QUrl newFolder(const QUrl &folder);
    Q_INVOKABLE QUrl newTextFile(const QUrl &folder);
    Q_INVOKABLE void undo();

    // drag and drop: action "copy", "move" or "" (Ctrl copies, Shift moves,
    // otherwise: move on the same drive, copy to another)
    Q_INVOKABLE void drop(const QList<QUrl> &urls, const QUrl &target, const QString &action);
    Q_INVOKABLE bool sameDevice(const QList<QUrl> &urls, const QUrl &target) const;
    Q_INVOKABLE void startDrag(QQuickItem *source, const QList<QUrl> &urls, const QString &iconName);

    // while files are dragged over a folder: keeps dragHint up to date
    Q_INVOKABLE void dragOver(const QList<QUrl> &urls, const QUrl &target);
    Q_INVOKABLE void dragEnd();
    Q_INVOKABLE void refreshDragHint();
    QString dragHint() const { return m_dragHint; }
    QVariantList operations() const { return m_operations; }

    // navigation helpers
    // why a typed local path cannot be opened, "" when it can
    Q_INVOKABLE QString pathError(const QUrl &url) const;
    Q_INVOKABLE QVariantList subfolders(const QUrl &url, bool hidden) const;
    Q_INVOKABLE QUrl urlFromText(const QString &text, const QUrl &base) const;
    Q_INVOKABLE QUrl searchUrl(const QUrl &folder, const QString &text) const;
    Q_INVOKABLE QUrl parentUrl(const QUrl &url) const;
    Q_INVOKABLE QString displayPath(const QUrl &url) const;
    Q_INVOKABLE bool isFolder(const QUrl &url) const;
    // a local file or folder of this name is there (the picker asks
    // before replacing it)
    Q_INVOKABLE bool exists(const QUrl &url) const;
    Q_INVOKABLE QString iconForUrl(const QUrl &url) const;
    // without extension: the name part that is selected when renaming
    Q_INVOKABLE int baseNameLength(const QString &name, bool isDir) const;

Q_SIGNALS:
    void clipboardChanged();
    void undoChanged();
    void settingsChanged();
    // after a paste or drop: the views select what arrived
    void arrived(const QUrl &folder, const QList<QUrl> &urls);
    void propertiesRequested(const QList<QUrl> &urls);
    void dragHintChanged();
    void operationsChanged();
    // an operation was cancelled, failed or left something out
    void operationProblem(const QString &message);

public:
    // jobs started through track() that have not finished (the portal does not
    // quit on its idle timer while there are any)
    static int runningJobs() { return s_running; }

private:
    inline static int s_running = 0;
    void clearCutClipboard(const QStringList &was);
    mutable QStringList m_cutUrls;
    mutable bool m_cutValid = false;
    mutable QElapsedTimer m_singleClickAge;
    mutable bool m_singleClick = false;
    // notes what a copy, move, trash or delete job really did
    void track(KJob *job, const QString &title, const QList<QUrl> &sources, bool keepsSources);
    void setOperation(int id, const QVariantMap &values);
    // renames several in one KIO job (one step for KIO's Undo)
    void renameStep(const QList<std::pair<QUrl, QUrl>> &steps, std::function<void(bool ok, const QList<QUrl> &)> then);

    // batch renames made of two steps: Undo takes both back
    QSet<quint64> m_twoSteps;

    QString m_dragHint;
    QList<QUrl> m_dragUrls;
    QUrl m_dragTarget;
    QVariantList m_operations;
    int m_nextOperation = 0;
    KConfigGroup m_config;
    KConfigGroup m_kde;
};
