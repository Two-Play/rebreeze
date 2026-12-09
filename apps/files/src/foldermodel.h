/*
    The items of one folder, read through KIO (so trash:/, sftp://,
    filenamesearch:/ and the like work the same as local folders): sorted
    with folders first, filtered by a search text, with the selection kept
    in the model so it survives sorting and new items.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KFileItem>

#include <QAbstractListModel>
#include <QCollator>
#include <QPointer>
#include <QRegularExpression>
#include <QUrl>

class KCoreDirLister;

class FolderModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QUrl url READ url WRITE setUrl NOTIFY urlChanged)
    // what the folder is called in the title and the tab
    Q_PROPERTY(QString title READ title NOTIFY titleChanged)
    Q_PROPERTY(QString iconName READ iconName NOTIFY titleChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    // name, modified, type, size
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortChanged)
    Q_PROPERTY(bool descending READ descending WRITE setDescending NOTIFY sortChanged)
    // "" none, or name, modified, type, size: items in groups like the
    // Explorer's "Group by" (Today, Yesterday, …), the group in the group role
    Q_PROPERTY(QString groupKey READ groupKey WRITE setGroupKey NOTIFY sortChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(int selectionCount READ selectionCount NOTIFY selectionChanged)
    Q_PROPERTY(QString selectionSize READ selectionSize NOTIFY selectionChanged)
    // the folder is a search result (a "folder" column is useful then)
    Q_PROPERTY(bool isSearch READ isSearch NOTIFY urlChanged)
    Q_PROPERTY(bool isTrash READ isTrash NOTIFY urlChanged)
    Q_PROPERTY(bool writable READ writable NOTIFY writableChanged)
    // the file picker: only files of the chosen type (shell globs like
    // "*.png" and MIME types like "image/png" or "image/*", either matches;
    // folders always show), only folders, or at most one selected item
    Q_PROPERTY(QStringList nameFilters READ nameFilters WRITE setNameFilters NOTIFY typeFilterChanged)
    Q_PROPERTY(QStringList mimeFilters READ mimeFilters WRITE setMimeFilters NOTIFY typeFilterChanged)
    Q_PROPERTY(bool foldersOnly READ foldersOnly WRITE setFoldersOnly NOTIFY typeFilterChanged)
    Q_PROPERTY(bool singleSelection READ singleSelection WRITE setSingleSelection NOTIFY singleSelectionChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        UrlRole,
        IconRole,
        IsDirRole,
        SizeRole,
        SizeTextRole,
        ModifiedRole,
        ModifiedTextRole,
        TypeRole,
        MimeRole,
        HiddenRole,
        SelectedRole,
        PreviewRole,
        LinkRole,
        FolderRole,
        TargetRole,
        GroupRole,
    };
    Q_ENUM(Roles)

    explicit FolderModel(QObject *parent = nullptr);
    ~FolderModel() override;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QUrl url() const { return m_url; }
    void setUrl(const QUrl &url);
    QString title() const;
    QString iconName() const;
    bool loading() const { return m_loading; }
    QString error() const { return m_error; }
    QString sortKey() const { return m_sortKey; }
    void setSortKey(const QString &key);
    bool descending() const { return m_descending; }
    QString groupKey() const { return m_groupKey; }
    void setGroupKey(const QString &key);
    void setDescending(bool d);
    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool show);
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    int selectionCount() const;
    QString selectionSize() const;
    bool isSearch() const;
    bool isTrash() const;
    bool writable() const;
    QStringList nameFilters() const { return m_nameFilters; }
    void setNameFilters(const QStringList &globs);
    QStringList mimeFilters() const { return m_mimeFilters; }
    void setMimeFilters(const QStringList &types);
    bool foldersOnly() const { return m_foldersOnly; }
    void setFoldersOnly(bool only);
    bool singleSelection() const { return m_singleSelection; }
    void setSingleSelection(bool single);

    Q_INVOKABLE void reload();
    // ends a listing or search that is still running, keeping what is there
    Q_INVOKABLE void stop();
    // selection: plain click, Ctrl+click, Shift+click (from anchor to row)
    Q_INVOKABLE void select(int row);
    Q_INVOKABLE void toggle(int row);
    Q_INVOKABLE void selectRange(int from, int to, bool add);
    Q_INVOKABLE void setSelected(const QList<int> &rows, bool add);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE void invertSelection();
    Q_INVOKABLE bool isSelected(int row) const;
    Q_INVOKABLE QList<QUrl> selectedUrls() const;
    // every name in the folder, also hidden and filtered ones
    Q_INVOKABLE QStringList allNames() const;
    Q_INVOKABLE QStringList selectedMimeTypes() const;
    Q_INVOKABLE QList<int> selectedRows() const;
    // one item as a map (details pane, context menu)
    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE int indexOfUrl(const QUrl &url) const;
    Q_INVOKABLE int indexOfName(const QString &name) const;
    // the first item whose name starts with text (type-ahead), after row
    Q_INVOKABLE int find(const QString &text, int after) const;
    // the next new item with this URL is selected and renamed right away
    Q_INVOKABLE void expectNew(const QUrl &url, bool rename);

    KFileItem itemAt(int row) const;
    // where an item really is: recentlyused:/ and search results point
    // to the file itself
    static QUrl target(const KFileItem &item);

Q_SIGNALS:
    void urlChanged();
    void titleChanged();
    void loadingChanged();
    void errorChanged();
    void sortChanged();
    void showHiddenChanged();
    void filterChanged();
    void countChanged();
    void selectionChanged();
    void writableChanged();
    void typeFilterChanged();
    void singleSelectionChanged();
    // the folder moved (e.g. a redirect); the view updates its history
    void redirected(const QUrl &url);
    // an item that was expected appeared at row
    void newItemShown(int row, bool rename);

private:
    void onItemsAdded(const KFileItemList &items);
    void onItemsDeleted(const KFileItemList &items);
    void onRefresh(const QList<QPair<KFileItem, KFileItem>> &entries);
    void onClear();
    void rebuild();
    bool accepts(const KFileItem &item) const;
    bool matchesType(const KFileItem &item) const;
    // with singleSelection: keep only the item at keepRow (or none)
    void limitSelection(int keepRow);
    bool lessThan(const KFileItem &a, const KFileItem &b) const;
    // the group an item belongs to: its place among the groups and its name
    std::pair<int, QString> groupOf(const KFileItem &item) const;
    int insertPos(const KFileItem &item) const;
    void setLoading(bool l);
    // the folder was deleted or its drive removed
    void checkStillThere();
    void setError(const QString &e);
    void checkExpected();

    KCoreDirLister *m_lister;
    QString m_mountRoot; // the drive the shown folder is on
    QUrl m_url;
    QList<KFileItem> m_all;  // everything the lister has
    QList<KFileItem> m_items; // what is shown, sorted
    QSet<QUrl> m_selected;   // survives rebuilds
    bool m_loading = false;
    QString m_error;
    QString m_sortKey = QStringLiteral("name");
    QString m_groupKey;
    bool m_descending = false;
    bool m_showHidden = false;
    QString m_filter;
    QStringList m_nameFilters;
    QList<QRegularExpression> m_nameRegexes;
    QStringList m_mimeFilters;
    bool m_foldersOnly = false;
    bool m_singleSelection = false;
    QCollator m_collator;
    QUrl m_expected;
    bool m_expectedRename = false;
};
