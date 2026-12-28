/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "history.h"

#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
// Klipper keeps a picture's data as <data>/klipper/data/<uuid>/<uuid>;
// only for a thumbnail, and only for an entry the bridge named
QUrl storedImage(const QString &uuid)
{
    static const QRegularExpression hex(u"^[0-9a-f]{16,64}$"_s);
    if (!hex.match(uuid).hasMatch()) return {};
    const QString file = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"klipper/data/%1/%1"_s.arg(uuid));
    return file.isEmpty() ? QUrl() : QUrl::fromLocalFile(file);
}
}

History::History(QObject *parent)
    : QAbstractListModel(parent)
{
}

int History::pinned() const
{
    return int(std::count_if(m_all.cbegin(), m_all.cend(), [](const Entry &e) { return e.starred; }));
}

void History::setEntries(const QJsonArray &entries)
{
    QList<Entry> list;
    for (const QJsonValue &v : entries) {
        const QJsonObject o = v.toObject();
        Entry e;
        e.uuid = o.value("uuid"_L1).toString();
        if (e.uuid.isEmpty()) continue;
        e.starred = o.value("starred"_L1).toBool();
        e.text = o.value("text"_L1).toString();
        // Klipper's types: 2 text, 4 picture, 8 files (a list of URLs)
        switch (o.value("type"_L1).toInt()) {
        case 4: {
            e.kind = Image;
            const QUrl given(o.value("image"_L1).toString());
            e.image = given.isLocalFile() ? given : storedImage(e.uuid);
            break;
        }
        case 8:
            e.kind = Files;
            for (const QString &u : e.text.split(u' ', Qt::SkipEmptyParts)) {
                const QUrl url(u);
                e.files << (url.isLocalFile() ? url.toLocalFile() : url.toDisplayString());
            }
            break;
        default:
            e.kind = Text;
        }
        list << e;
    }
    // pinned ones first, each group newest first
    std::stable_sort(list.begin(), list.end(), [](const Entry &a, const Entry &b) { return a.starred && !b.starred; });
    m_all = list;
    m_source = u"bridge"_s;
    m_loaded = true;
    refresh();
}

void History::setTexts(const QStringList &texts)
{
    m_all.clear();
    for (int i = 0; i < texts.size(); ++i) {
        Entry e;
        e.uuid = u"#%1"_s.arg(i);
        e.text = texts[i];
        m_all << e;
    }
    m_source = u"klipper"_s;
    m_loaded = true;
    refresh();
}

void History::setNone()
{
    m_all.clear();
    m_source.clear();
    m_loaded = true;
    refresh();
}

void History::clear()
{
    m_all.clear();
    m_loaded = false;
    refresh();
}

void History::setFilter(const QString &filter)
{
    if (m_filter == filter) return;
    m_filter = filter;
    Q_EMIT filterChanged();
    refresh();
}

void History::refresh()
{
    beginResetModel();
    m_rows.clear();
    const QString needle = m_filter.trimmed();
    for (int i = 0; i < m_all.size(); ++i) {
        const Entry &e = m_all[i];
        // a picture has no text to find
        if (needle.isEmpty() || (e.kind != Image && e.text.contains(needle, Qt::CaseInsensitive))) m_rows << i;
    }
    endResetModel();
    Q_EMIT changed();
}

int History::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QHash<int, QByteArray> History::roleNames() const
{
    return {{UuidRole, "uuid"}, {KindRole, "kind"}, {TextRole, "text"}, {StarredRole, "starred"}, {ImageRole, "image"}, {FilesRole, "files"}};
}

QVariant History::data(const QModelIndex &index, int role) const
{
    if (index.row() < 0 || index.row() >= m_rows.size()) return {};
    const Entry &e = m_all[m_rows[index.row()]];
    switch (role) {
    case UuidRole:
        return e.uuid;
    case KindRole:
        return e.kind;
    case TextRole:
        return e.text;
    case StarredRole:
        return e.starred;
    case ImageRole:
        return e.image;
    case FilesRole:
        return e.files;
    }
    return {};
}

QString History::uuidAt(int row) const
{
    return data(index(row), UuidRole).toString();
}

QVariantMap History::get(int row) const
{
    if (row < 0 || row >= m_rows.size()) return {};
    const Entry &e = m_all[m_rows[row]];
    return {{u"uuid"_s, e.uuid}, {u"kind"_s, e.kind}, {u"text"_s, e.text}, {u"starred"_s, e.starred}, {u"image"_s, e.image}, {u"files"_s, e.files}};
}

int History::rowOf(const QString &uuid) const
{
    for (int i = 0; i < m_rows.size(); ++i)
        if (m_all[m_rows[i]].uuid == uuid) return i;
    return -1;
}
