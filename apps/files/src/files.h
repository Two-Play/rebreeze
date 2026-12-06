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

#include <QObject>
#include <QWindow>
#include <QUrl>
#include <QVariant>

class QQuickItem;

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

    // the app's own settings, kept in rebreeze-filesrc
    Q_PROPERTY(QString viewMode READ viewMode WRITE setViewMode NOTIFY settingsChanged)  // details, icons, tiles
    Q_PROPERTY(int iconSize READ iconSize WRITE setIconSize NOTIFY settingsChanged)      // in the icon view
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY settingsChanged)
    Q_PROPERTY(bool showDetailsPane READ showDetailsPane WRITE setShowDetailsPane NOTIFY settingsChanged)
    // see-through window, and the compositor blurring what is behind it
    Q_PROPERTY(bool transparency READ transparency WRITE setTransparency NOTIFY settingsChanged)
    Q_PROPERTY(bool blur READ blur WRITE setBlur NOTIFY settingsChanged)
    Q_PROPERTY(bool blurAvailable READ blurAvailable CONSTANT)
    // the app draws its own title bar with the tabs in it (client side)
    // instead of KWin's (server side)
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY settingsChanged)
    Q_PROPERTY(bool showExtensions READ showExtensions WRITE setShowExtensions NOTIFY settingsChanged)
    Q_PROPERTY(bool checkboxes READ checkboxes WRITE setCheckboxes NOTIFY settingsChanged)
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY settingsChanged)
    Q_PROPERTY(QString groupKey READ groupKey WRITE setGroupKey NOTIFY settingsChanged)
    Q_PROPERTY(bool descending READ descending WRITE setDescending NOTIFY settingsChanged)
    Q_PROPERTY(int sidebarWidth READ sidebarWidth WRITE setSidebarWidth NOTIFY settingsChanged)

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
    bool transparency() const;
    void setTransparency(bool s);
    bool blur() const;
    void setBlur(bool s);
    bool blurAvailable() const;
    bool ownTitleBar() const;
    void setOwnTitleBar(bool s);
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

    // opening
    Q_INVOKABLE void open(const QList<QUrl> &urls);
    Q_INVOKABLE void openWith(const QList<QUrl> &urls, const QString &storageId);
    Q_INVOKABLE void openWithDialog(const QList<QUrl> &urls);
    // apps that can open all of these types: [{id, name, iconName}], the default first
    Q_INVOKABLE QVariantList appsFor(const QStringList &mimeTypes) const;
    Q_INVOKABLE void openTerminal(const QUrl &folder);
    // asks the compositor to blur what is behind the window
    Q_INVOKABLE void blurBehind(QWindow *window, bool on);
    // our own properties window (Main.qml opens it)
    Q_INVOKABLE void properties(const QList<QUrl> &urls);
    // KDE's dialog, for what ours does not show (checksums, sharing …)
    Q_INVOKABLE void classicProperties(const QList<QUrl> &urls);
    Q_INVOKABLE void newWindow(const QUrl &url);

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
    // "" when it worked, otherwise why not
    Q_INVOKABLE QString rename(const QUrl &url, const QString &newName);
    Q_INVOKABLE QUrl newFolder(const QUrl &folder);
    Q_INVOKABLE QUrl newTextFile(const QUrl &folder);
    Q_INVOKABLE void undo();

    // drag and drop: action "copy", "move" or "" (Ctrl copies, Shift moves,
    // otherwise the Explorer rule: move on the same drive, copy to another)
    Q_INVOKABLE void drop(const QList<QUrl> &urls, const QUrl &target, const QString &action);
    Q_INVOKABLE bool sameDevice(const QList<QUrl> &urls, const QUrl &target) const;
    Q_INVOKABLE void startDrag(QQuickItem *source, const QList<QUrl> &urls, const QString &iconName);

    // navigation helpers
    Q_INVOKABLE QVariantList subfolders(const QUrl &url, bool hidden) const;
    Q_INVOKABLE QUrl urlFromText(const QString &text, const QUrl &base) const;
    Q_INVOKABLE QUrl searchUrl(const QUrl &folder, const QString &text) const;
    Q_INVOKABLE QUrl parentUrl(const QUrl &url) const;
    Q_INVOKABLE QString displayPath(const QUrl &url) const;
    Q_INVOKABLE bool isFolder(const QUrl &url) const;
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

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    KConfigGroup m_config;
    KConfigGroup m_kde;
};
