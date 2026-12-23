/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "foldermodel.h"

#include <KCoreDirLister>
#include <KFormat>
#include <KIO/Global>
#include <KIO/PreviewJob>
#include <KLocalizedString>

#include <QDir>
#include <QLocale>
#include <QMimeDatabase>
#include <QStorageInfo>
#include <QTimer>
#include <QUrlQuery>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
// mime types KIO can make a thumbnail of ("image/*" style patterns too)
bool canPreview(const KFileItem &item)
{
    static const QStringList supported = KIO::PreviewJob::supportedMimeTypes();
    if (item.isDir()) return false;
    const QString mime = item.mimetype();
    // playlists point to streams on the internet: the video thumbnailer
    // would try (and fail) to fetch them
    if (mime.contains(u"mpegurl"_s) || mime == u"audio/x-scpls"_s || mime.endsWith(u"-playlist"_s)) return false;
    for (const QString &s : supported) {
        if (s == mime) return true;
        if (s.endsWith(u"/*"_s) && mime.startsWith(QStringView(s).chopped(1))) return true;
    }
    return false;
}

QString formatDate(const QDateTime &dt)
{
    if (!dt.isValid()) return {};
    return QLocale().toString(dt, QLocale::ShortFormat);
}
}

FolderModel::FolderModel(QObject *parent)
    : QAbstractListModel(parent)
    , m_lister(new KCoreDirLister(this))
{
    m_collator.setNumericMode(true);
    m_collator.setCaseSensitivity(Qt::CaseInsensitive);
    m_lister->setAutoErrorHandlingEnabled(false);
    m_lister->setDelayedMimeTypes(false);
    // hidden files are filtered here, so switching them is instant
    m_lister->setShowHiddenFiles(true);

    connect(m_lister, &KCoreDirLister::itemsAdded, this, [this](const QUrl &, const KFileItemList &items) { onItemsAdded(items); });
    connect(m_lister, &KCoreDirLister::itemsDeleted, this, &FolderModel::onItemsDeleted);
    connect(m_lister, &KCoreDirLister::refreshItems, this, &FolderModel::onRefresh);
    connect(m_lister, qOverload<>(&KCoreDirLister::clear), this, &FolderModel::onClear);
    connect(m_lister, &KCoreDirLister::started, this, [this] { setLoading(true); });
    connect(m_lister, qOverload<>(&KCoreDirLister::completed), this, [this] {
        setLoading(false);
        if (m_url.isLocalFile()) m_mountRoot = QStorageInfo(m_url.toLocalFile()).rootPath();
        Q_EMIT writableChanged();
    });
    auto *watch = new QTimer(this);
    watch->setInterval(1500);
    connect(watch, &QTimer::timeout, this, &FolderModel::checkStillThere);
    watch->start();
    connect(m_lister, qOverload<>(&KCoreDirLister::canceled), this, [this] { setLoading(false); });
    connect(m_lister, qOverload<const QUrl &, const QUrl &>(&KCoreDirLister::redirection), this, [this](const QUrl &, const QUrl &to) {
        m_url = to;
        Q_EMIT urlChanged();
        Q_EMIT titleChanged();
        Q_EMIT redirected(to);
    });
    connect(m_lister, &KCoreDirLister::jobError, this, [this](KIO::Job *job) {
        setError(job->errorString());
        setLoading(false);
    });
}

FolderModel::~FolderModel() = default;

int FolderModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_items.size();
}

QHash<int, QByteArray> FolderModel::roleNames() const
{
    return {
        {NameRole, "name"},
        {UrlRole, "url"},
        {IconRole, "iconName"},
        {IsDirRole, "isDir"},
        {SizeRole, "size"},
        {SizeTextRole, "sizeText"},
        {ModifiedRole, "modified"},
        {ModifiedTextRole, "modifiedText"},
        {TypeRole, "typeText"},
        {MimeRole, "mimeType"},
        {HiddenRole, "hidden"},
        {SelectedRole, "selected"},
        {PreviewRole, "canPreview"},
        {LinkRole, "isLink"},
        {FolderRole, "folder"},
        {TargetRole, "targetUrl"},
        {GroupRole, "group"},
    };
}

QVariant FolderModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_items.size()) return {};
    const KFileItem &item = m_items.at(index.row());
    switch (role) {
    case Qt::DisplayRole:
    case NameRole:
        return item.text();
    case UrlRole:
        return item.url();
    case IconRole:
        return item.iconName();
    case IsDirRole:
        return item.isDir();
    case SizeRole:
        return item.isDir() ? -1 : qint64(item.size());
    case SizeTextRole:
        return item.isDir() ? QString() : KFormat().formatByteSize(item.size(), 1, KFormat::JEDECBinaryDialect);
    case ModifiedRole:
        return item.time(KFileItem::ModificationTime);
    case ModifiedTextRole:
        return formatDate(item.time(KFileItem::ModificationTime));
    case TypeRole:
        return item.mimeComment();
    case GroupRole:
        return m_groupKey.isEmpty() ? QString() : groupOf(item).second;
    case MimeRole:
        return item.mimetype();
    case HiddenRole:
        return item.isHidden();
    case SelectedRole:
        return m_selected.contains(item.url());
    case PreviewRole:
        return canPreview(item);
    case LinkRole:
        return item.isLink();
    case TargetRole:
        return target(item);
    case FolderRole: {
        // where a search result lies, shortened with ~ for home
        QString path = item.localPath().isEmpty() ? item.url().adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toDisplayString(QUrl::PreferLocalFile)
                                                  : QFileInfo(item.localPath()).absolutePath();
        const QString home = QDir::homePath();
        // the folder itself or below it: "/home/al" is not "/home/alice"
        if (path == home || path.startsWith(home + u'/')) path.replace(0, home.size(), u"~"_s);
        return path;
    }
    }
    return {};
}

void FolderModel::setUrl(const QUrl &url)
{
    if (url == m_url && !m_error.isEmpty()) {
        reload();
        return;
    }
    if (url == m_url) return;
    m_url = url;
    m_mountRoot.clear();
    m_selected.clear();
    setError({});
    Q_EMIT urlChanged();
    Q_EMIT titleChanged();
    Q_EMIT selectionChanged();
    if (url.isEmpty() || url.scheme() == u"rebreeze"_s) {
        // the start page is not a folder
        m_lister->stop();
        onClear();
        return;
    }
    m_lister->openUrl(url);
}

QString FolderModel::title() const
{
    if (m_url.isEmpty()) return {};
    const QString scheme = m_url.scheme();
    if (scheme == u"filenamesearch"_s) {
        const QString term = QUrlQuery(m_url).queryItemValue(u"search"_s, QUrl::FullyDecoded);
        return i18n("Search results for “%1”", term);
    }
    if (scheme == u"trash"_s) return i18n("Trash");
    if (scheme == u"recentlyused"_s) return i18n("Recent files");
    if (scheme == u"remote"_s) return i18n("Network");
    if (m_url.isLocalFile()) {
        const QString path = m_url.toLocalFile();
        if (QDir(path) == QDir::home()) return i18nc("the user's home folder", "Home");
        if (path == u"/"_s) return i18n("Root");
    }
    const QString name = m_url.adjusted(QUrl::StripTrailingSlash).fileName();
    return name.isEmpty() ? m_url.host().isEmpty() ? m_url.toDisplayString() : m_url.host() : name;
}

QString FolderModel::iconName() const
{
    if (m_url.isLocalFile() && QDir(m_url.toLocalFile()) == QDir::home()) return u"user-home"_s;
    if (m_url.scheme() == u"filenamesearch"_s) return u"search"_s;
    return KIO::iconNameForUrl(m_url);
}

bool FolderModel::isSearch() const
{
    return m_url.scheme() == u"filenamesearch"_s || m_url.scheme() == u"recentlyused"_s;
}

bool FolderModel::isTrash() const
{
    return m_url.scheme() == u"trash"_s;
}

bool FolderModel::writable() const
{
    const KFileItem root = m_lister->rootItem();
    return !root.isNull() && root.isWritable() && !isSearch() && !isTrash();
}

void FolderModel::reload()
{
    if (m_url.isEmpty() || m_url.scheme() == u"rebreeze"_s) return;
    setError({});
    m_lister->openUrl(m_url, KCoreDirLister::Reload);
}

void FolderModel::stop()
{
    m_lister->stop();
    setLoading(false);
}

void FolderModel::checkStillThere()
{
    if (!m_url.isLocalFile() || m_loading || !m_error.isEmpty() || m_mountRoot.isEmpty()) return;
    const QString path = m_url.toLocalFile();
    if (QFileInfo(path).isDir() && QStorageInfo(path).rootPath() == m_mountRoot) return;
    m_lister->stop();
    m_mountRoot.clear();
    m_selected.clear();
    onClear();
    setError(i18n("This folder is no longer available. Was it deleted, or its drive removed?"));
    Q_EMIT selectionChanged();
}

void FolderModel::setSortKey(const QString &key)
{
    if (key == m_sortKey) return;
    m_sortKey = key;
    Q_EMIT sortChanged();
    rebuild();
}

void FolderModel::setGroupKey(const QString &key)
{
    if (key == m_groupKey) return;
    m_groupKey = key;
    Q_EMIT sortChanged();
    rebuild();
}

std::pair<int, QString> FolderModel::groupOf(const KFileItem &item) const
{
    if (m_groupKey == u"name"_s) {
        const QString t = item.text();
        const QChar c = t.isEmpty() ? QChar() : t.at(0).toUpper();
        if (c.isDigit()) return {0, u"0–9"_s};
        if (c.isLetter()) return {1, QString(c)};
        return {2, u"#"_s};
    }
    if (m_groupKey == u"type"_s) {
        // folders first, the types then by name
        return {item.isDir() ? 0 : 1, item.mimeComment()};
    }
    if (m_groupKey == u"size"_s) {
        if (item.isDir()) return {0, i18nc("size group", "Folders")};
        const KIO::filesize_t s = item.size();
        const KIO::filesize_t K = 1024, M = K * K, G = M * K;
        if (s == 0) return {1, i18nc("size group", "Empty (0 KB)")};
        if (s < 16 * K) return {2, i18nc("size group", "Tiny (0 – 16 KB)")};
        if (s < M) return {3, i18nc("size group", "Small (16 KB – 1 MB)")};
        if (s < 128 * M) return {4, i18nc("size group", "Medium (1 – 128 MB)")};
        if (s < G) return {5, i18nc("size group", "Large (128 MB – 1 GB)")};
        if (s < 4 * G) return {6, i18nc("size group", "Huge (1 – 4 GB)")};
        return {7, i18nc("size group", "Gigantic (> 4 GB)")};
    }
    if (m_groupKey == u"modified"_s) {
        const QDate d = item.time(KFileItem::ModificationTime).date();
        const QDate today = QDate::currentDate();
        if (!d.isValid()) return {9, i18nc("date group", "Unknown")};
        if (d > today) return {0, i18nc("date group", "In the future")};
        if (d == today) return {1, i18nc("date group", "Today")};
        if (d == today.addDays(-1)) return {2, i18nc("date group", "Yesterday")};
        const QDate weekStart = today.addDays(1 - today.dayOfWeek());
        if (d >= weekStart) return {3, i18nc("date group", "Earlier this week")};
        if (d >= weekStart.addDays(-7)) return {4, i18nc("date group", "Last week")};
        const QDate monthStart(today.year(), today.month(), 1);
        if (d >= monthStart) return {5, i18nc("date group", "Earlier this month")};
        if (d >= monthStart.addMonths(-1)) return {6, i18nc("date group", "Last month")};
        if (d.year() == today.year()) return {7, i18nc("date group", "Earlier this year")};
        return {8, i18nc("date group", "A long time ago")};
    }
    return {0, QString()};
}

void FolderModel::setDescending(bool d)
{
    if (d == m_descending) return;
    m_descending = d;
    Q_EMIT sortChanged();
    rebuild();
}

void FolderModel::setShowHidden(bool show)
{
    if (show == m_showHidden) return;
    m_showHidden = show;
    Q_EMIT showHiddenChanged();
    rebuild();
}

void FolderModel::setFilter(const QString &filter)
{
    if (filter == m_filter) return;
    m_filter = filter;
    Q_EMIT filterChanged();
    rebuild();
}

bool FolderModel::accepts(const KFileItem &item) const
{
    if (!m_showHidden && item.isHidden()) return false;
    if (!m_filter.isEmpty() && !item.text().contains(m_filter, Qt::CaseInsensitive)) return false;
    if (m_foldersOnly && !item.isDir()) return false;
    if (!item.isDir() && !matchesType(item)) return false;
    return true;
}

bool FolderModel::matchesType(const KFileItem &item) const
{
    if (m_nameRegexes.isEmpty() && m_mimeFilters.isEmpty()) return true;
    // the name the user sees (search results and recent files have other URLs)
    const QString name = item.name();
    for (const QRegularExpression &re : m_nameRegexes) {
        if (re.match(name).hasMatch()) return true;
    }
    if (m_mimeFilters.isEmpty()) return false;
    const QMimeType mime = item.determineMimeType();
    for (const QString &m : m_mimeFilters) {
        if (m == u"*"_s || m == u"*/*"_s) return true;
        if (m.endsWith(u"/*"_s)) {
            const QString prefix = m.chopped(1);
            if (mime.name().startsWith(prefix)) return true;
            const QStringList parents = mime.allAncestors();
            if (std::any_of(parents.begin(), parents.end(), [&](const QString &p) { return p.startsWith(prefix); })) return true;
        } else if (mime.inherits(m)) {
            return true;
        }
    }
    return false;
}

void FolderModel::setNameFilters(const QStringList &globs)
{
    if (globs == m_nameFilters) return;
    m_nameFilters = globs;
    m_nameRegexes.clear();
    for (const QString &g : globs) {
        // case does not matter: "*.jpg" also finds "FOTO.JPG"
        m_nameRegexes.append(QRegularExpression(QRegularExpression::wildcardToRegularExpression(g), QRegularExpression::CaseInsensitiveOption));
    }
    Q_EMIT typeFilterChanged();
    rebuild();
}

void FolderModel::setMimeFilters(const QStringList &types)
{
    if (types == m_mimeFilters) return;
    m_mimeFilters = types;
    Q_EMIT typeFilterChanged();
    rebuild();
}

void FolderModel::setFoldersOnly(bool only)
{
    if (only == m_foldersOnly) return;
    m_foldersOnly = only;
    Q_EMIT typeFilterChanged();
    rebuild();
}

void FolderModel::setSingleSelection(bool single)
{
    if (single == m_singleSelection) return;
    m_singleSelection = single;
    Q_EMIT singleSelectionChanged();
    if (single && m_selected.size() > 1) limitSelection(-1);
}

bool FolderModel::lessThan(const KFileItem &a, const KFileItem &b) const
{
    // groups in their own order, the items inside them sorted as chosen
    if (!m_groupKey.isEmpty()) {
        const auto ga = groupOf(a), gb = groupOf(b);
        if (ga.first != gb.first) return ga.first < gb.first;
        if (ga.second != gb.second) return m_collator.compare(ga.second, gb.second) < 0;
    }
    // folders always first, whatever the order
    if (a.isDir() != b.isDir()) return a.isDir();
    int c = 0;
    if (m_sortKey == u"modified"_s) {
        const QDateTime ta = a.time(KFileItem::ModificationTime), tb = b.time(KFileItem::ModificationTime);
        c = ta < tb ? -1 : ta > tb ? 1 : 0;
    } else if (m_sortKey == u"type"_s) {
        c = m_collator.compare(a.mimeComment(), b.mimeComment());
    } else if (m_sortKey == u"size"_s) {
        c = a.size() < b.size() ? -1 : a.size() > b.size() ? 1 : 0;
    }
    if (c == 0) c = m_collator.compare(a.text(), b.text());
    if (c == 0) c = a.url().toString().compare(b.url().toString());
    return m_descending ? c > 0 : c < 0;
}

int FolderModel::insertPos(const KFileItem &item) const
{
    auto it = std::lower_bound(m_items.cbegin(), m_items.cend(), item, [this](const KFileItem &a, const KFileItem &b) { return lessThan(a, b); });
    return int(it - m_items.cbegin());
}

void FolderModel::rebuild()
{
    beginResetModel();
    m_items.clear();
    for (const KFileItem &item : std::as_const(m_all)) {
        if (accepts(item)) m_items.append(item);
    }
    std::sort(m_items.begin(), m_items.end(), [this](const KFileItem &a, const KFileItem &b) { return lessThan(a, b); });
    // keep only what can still be seen selected
    QSet<QUrl> visible;
    for (const KFileItem &item : std::as_const(m_items)) visible.insert(item.url());
    m_selected.intersect(visible);
    endResetModel();
    Q_EMIT countChanged();
    Q_EMIT selectionChanged();
}

void FolderModel::onItemsAdded(const KFileItemList &items)
{
    m_all.append(items);
    // a big batch (first or later one of a big folder): sort once instead of inserting one by one
    if (items.size() > 50) {
        rebuild();
    } else {
        for (const KFileItem &item : items) {
            if (!accepts(item)) continue;
            const int pos = insertPos(item);
            beginInsertRows({}, pos, pos);
            m_items.insert(pos, item);
            endInsertRows();
        }
        Q_EMIT countChanged();
    }
    checkExpected();
}

void FolderModel::onItemsDeleted(const KFileItemList &items)
{
    bool selection = false;
    for (const KFileItem &item : items) {
        m_all.removeIf([&](const KFileItem &i) { return i.url() == item.url(); });
        const int row = indexOfUrl(item.url());
        if (row < 0) continue;
        beginRemoveRows({}, row, row);
        m_items.removeAt(row);
        endRemoveRows();
        selection |= m_selected.remove(item.url());
    }
    Q_EMIT countChanged();
    if (selection) Q_EMIT selectionChanged();
}

void FolderModel::onRefresh(const QList<QPair<KFileItem, KFileItem>> &entries)
{
    for (const auto &[oldItem, newItem] : entries) {
        for (KFileItem &i : m_all) {
            if (i.url() == oldItem.url()) {
                i = newItem;
                break;
            }
        }
        const int row = indexOfUrl(oldItem.url());
        const bool wasSelected = m_selected.remove(oldItem.url());
        if (wasSelected) m_selected.insert(newItem.url());
        if (row < 0) {
            // e.g. renamed so that it matches the filter now
            if (accepts(newItem)) {
                const int pos = insertPos(newItem);
                beginInsertRows({}, pos, pos);
                m_items.insert(pos, newItem);
                endInsertRows();
            }
            continue;
        }
        if (!accepts(newItem)) {
            beginRemoveRows({}, row, row);
            m_items.removeAt(row);
            endRemoveRows();
            m_selected.remove(newItem.url());
            continue;
        }
        // a rename or a new date may move the item
        m_items.removeAt(row);
        const int pos = insertPos(newItem);
        m_items.insert(row, newItem);
        if (pos != row && beginMoveRows({}, row, row, {}, pos > row ? pos + 1 : pos)) {
            m_items.move(row, pos);
            endMoveRows();
        }
        const QModelIndex idx = index(pos);
        Q_EMIT dataChanged(idx, idx);
    }
    Q_EMIT countChanged();
    Q_EMIT selectionChanged();
    checkExpected();
}

void FolderModel::onClear()
{
    beginResetModel();
    m_all.clear();
    m_items.clear();
    endResetModel();
    Q_EMIT countChanged();
}

void FolderModel::setLoading(bool l)
{
    if (l == m_loading) return;
    m_loading = l;
    Q_EMIT loadingChanged();
}

void FolderModel::setError(const QString &e)
{
    if (e == m_error) return;
    m_error = e;
    Q_EMIT errorChanged();
}

// ---- selection --------------------------------------------------------------

static void emitRows(FolderModel *m, int first, int last)
{
    if (first > last) return;
    Q_EMIT m->dataChanged(m->index(first), m->index(last), {FolderModel::SelectedRole});
}

void FolderModel::limitSelection(int keepRow)
{
    QSet<QUrl> next;
    if (keepRow >= 0 && keepRow < m_items.size() && m_selected.contains(m_items.at(keepRow).url())) next.insert(m_items.at(keepRow).url());
    m_selected = next;
    emitRows(this, 0, m_items.size() - 1);
    Q_EMIT selectionChanged();
}

void FolderModel::select(int row)
{
    m_selected.clear();
    if (row >= 0 && row < m_items.size()) m_selected.insert(m_items.at(row).url());
    emitRows(this, 0, m_items.size() - 1);
    Q_EMIT selectionChanged();
}

void FolderModel::toggle(int row)
{
    if (row < 0 || row >= m_items.size()) return;
    const QUrl u = m_items.at(row).url();
    if (m_singleSelection) {
        if (m_selected.contains(u)) clearSelection();
        else select(row);
        return;
    }
    if (!m_selected.remove(u)) m_selected.insert(u);
    emitRows(this, row, row);
    Q_EMIT selectionChanged();
}

void FolderModel::selectRange(int from, int to, bool add)
{
    if (m_singleSelection) {
        select(to);
        return;
    }
    if (!add) m_selected.clear();
    if (from > to) std::swap(from, to);
    from = std::max(0, from);
    to = std::min(int(m_items.size()) - 1, to);
    for (int i = from; i <= to; ++i) m_selected.insert(m_items.at(i).url());
    emitRows(this, 0, m_items.size() - 1);
    Q_EMIT selectionChanged();
}

void FolderModel::setSelected(const QList<int> &rows, bool add)
{
    QSet<QUrl> next = add ? m_selected : QSet<QUrl>();
    for (int r : rows) {
        if (r >= 0 && r < m_items.size()) next.insert(m_items.at(r).url());
    }
    // a rectangle in a picker for one file: the last item it touches
    if (m_singleSelection && next.size() > 1) {
        next.clear();
        if (!rows.isEmpty() && rows.last() >= 0 && rows.last() < m_items.size()) next.insert(m_items.at(rows.last()).url());
    }
    if (next == m_selected) return;
    m_selected = next;
    emitRows(this, 0, m_items.size() - 1);
    Q_EMIT selectionChanged();
}

void FolderModel::selectAll()
{
    if (m_singleSelection) return;
    selectRange(0, m_items.size() - 1, false);
}

void FolderModel::clearSelection()
{
    if (m_selected.isEmpty()) return;
    m_selected.clear();
    emitRows(this, 0, m_items.size() - 1);
    Q_EMIT selectionChanged();
}

void FolderModel::invertSelection()
{
    if (m_singleSelection) return;
    QSet<QUrl> next;
    for (const KFileItem &i : std::as_const(m_items)) {
        if (!m_selected.contains(i.url())) next.insert(i.url());
    }
    m_selected = next;
    emitRows(this, 0, m_items.size() - 1);
    Q_EMIT selectionChanged();
}

bool FolderModel::isSelected(int row) const
{
    return row >= 0 && row < m_items.size() && m_selected.contains(m_items.at(row).url());
}

int FolderModel::selectionCount() const
{
    return m_selected.size();
}

QString FolderModel::selectionSize() const
{
    KIO::filesize_t total = 0;
    bool files = false;
    for (const KFileItem &i : m_items) {
        if (!i.isDir() && m_selected.contains(i.url())) {
            total += i.size();
            files = true;
        }
    }
    return files ? KFormat().formatByteSize(total, 1, KFormat::JEDECBinaryDialect) : QString();
}

QUrl FolderModel::target(const KFileItem &item)
{
    // the trash keeps its own URLs (restoring needs them)
    if (item.url().scheme() == u"trash"_s) return item.url();
    const QUrl t = item.targetUrl();
    if (t.isValid() && !t.isEmpty() && t != item.url()) return t;
    return item.mostLocalUrl();
}

QList<QUrl> FolderModel::selectedUrls() const
{
    // in the order shown, as the files themselves (not recentlyused:/…)
    QList<QUrl> out;
    for (const KFileItem &i : m_items) {
        if (m_selected.contains(i.url())) out.append(target(i));
    }
    return out;
}

QStringList FolderModel::allNames() const
{
    QStringList out;
    const KFileItemList items = m_lister->items(KCoreDirLister::AllItems);
    for (const KFileItem &i : items) out.append(i.name());
    return out;
}

QStringList FolderModel::selectedMimeTypes() const
{
    QStringList out;
    for (const KFileItem &i : m_items) {
        if (m_selected.contains(i.url()) && !out.contains(i.mimetype())) out.append(i.mimetype());
    }
    return out;
}

QList<int> FolderModel::selectedRows() const
{
    QList<int> out;
    for (int r = 0; r < m_items.size(); ++r) {
        if (m_selected.contains(m_items.at(r).url())) out.append(r);
    }
    return out;
}

KFileItem FolderModel::itemAt(int row) const
{
    return row >= 0 && row < m_items.size() ? m_items.at(row) : KFileItem();
}

QVariantMap FolderModel::get(int row) const
{
    QVariantMap m;
    if (row < 0 || row >= m_items.size()) return m;
    const QModelIndex idx = index(row);
    const auto roles = roleNames();
    for (auto it = roles.cbegin(); it != roles.cend(); ++it) m.insert(QString::fromLatin1(it.value()), data(idx, it.key()));
    const KFileItem &item = m_items.at(row);
    m.insert(u"created"_s, formatDate(item.time(KFileItem::CreationTime)));
    m.insert(u"accessed"_s, formatDate(item.time(KFileItem::AccessTime)));
    m.insert(u"localPath"_s, item.localPath());
    m.insert(u"writable"_s, item.isWritable());
    m.insert(u"owner"_s, item.user());
    m.insert(u"permissions"_s, item.permissionsString());
    return m;
}

int FolderModel::indexOfUrl(const QUrl &url) const
{
    const QUrl a = url.adjusted(QUrl::StripTrailingSlash);
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items.at(i).url().adjusted(QUrl::StripTrailingSlash) == a) return i;
    }
    return -1;
}

int FolderModel::indexOfName(const QString &name) const
{
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items.at(i).text() == name) return i;
    }
    return -1;
}

int FolderModel::find(const QString &text, int after) const
{
    const int n = m_items.size();
    for (int k = 1; k <= n; ++k) {
        // "after" may be -2 (nothing current, then one back): never negative
        const int i = ((after + k) % n + n) % n;
        if (m_items.at(i).text().startsWith(text, Qt::CaseInsensitive)) return i;
    }
    return -1;
}

void FolderModel::expectNew(const QUrl &url, bool rename)
{
    m_expected = url;
    m_expectedRename = rename;
    checkExpected();
}

void FolderModel::checkExpected()
{
    if (m_expected.isEmpty()) return;
    const int row = indexOfUrl(m_expected);
    if (row < 0) return;
    m_expected.clear();
    select(row);
    Q_EMIT newItemShown(row, m_expectedRename);
}
