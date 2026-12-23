/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "places.h"

#include <KFilePlacesModel>
#include <KFormat>
#include <KLocalizedString>

#include <QDir>

#include <Solid/Device>
#include <Solid/StorageVolume>
#include <QStorageInfo>

using namespace Qt::StringLiterals;

Places::Places(QObject *parent)
    : QSortFilterProxyModel(parent)
    , m_places(new KFilePlacesModel(this))
{
    setSourceModel(m_places);
    setDynamicSortFilter(true);
    sort(0);
    connect(m_places, &KFilePlacesModel::setupDone, this, [this](const QModelIndex &idx, bool ok) {
        if (ok) Q_EMIT ready(m_places->url(idx));
    });
    connect(m_places, &KFilePlacesModel::errorMessage, this, &Places::failed);
    connect(m_places, &QAbstractItemModel::rowsInserted, this, &Places::drivesChanged);
    connect(m_places, &QAbstractItemModel::rowsRemoved, this, &Places::drivesChanged);
    connect(m_places, &QAbstractItemModel::dataChanged, this, &Places::drivesChanged);
    // unlocking a drive changes whether its container is shown
    connect(m_places, &QAbstractItemModel::rowsInserted, this, &Places::invalidateFilter);
    connect(m_places, &QAbstractItemModel::rowsRemoved, this, &Places::invalidateFilter);
    connect(m_places, &QAbstractItemModel::dataChanged, this, &Places::invalidateFilter);
}

QHash<int, QByteArray> Places::roleNames() const
{
    return {
        {NameRole, "name"},
        {UrlRole, "url"},
        {IconRole, "iconName"},
        {SectionRole, "section"},
        {EjectableRole, "ejectable"},
        {MountedRole, "mounted"},
        {UsedRole, "used"},
        {FreeTextRole, "freeText"},
    };
}

QString Places::section(const QModelIndex &src) const
{
    switch (m_places->groupType(src)) {
    case KFilePlacesModel::PlacesType: {
        // the trash goes to the end of the list
        return m_places->url(src).scheme() == u"trash"_s ? u"other"_s : u"quick"_s;
    }
    case KFilePlacesModel::DevicesType:
    case KFilePlacesModel::RemovableDevicesType: {
        // drives that are locked or not mounted get their own group, so
        // only what can be opened right away is under the drives (once an
        // encrypted one is unlocked the drive inside shows up there and the
        // container hides)
        return m_places->setupNeeded(src) ? u"locked"_s : u"drives"_s;
    }
    case KFilePlacesModel::RemoteType:
        return u"network"_s;
    default:
        return u"hidden"_s;
    }
}

bool Places::filterAcceptsRow(int row, const QModelIndex &parent) const
{
    const QModelIndex src = m_places->index(row, 0, parent);
    if (m_places->isHidden(src)) return false;
    // an unlocked encrypted container: the drive inside it is listed
    // already (same place, it would be shown twice and both highlighted)
    if (m_places->isDevice(src) && !m_places->setupNeeded(src)) {
        const Solid::Device dev = m_places->deviceForIndex(src);
        if (const auto *vol = dev.as<Solid::StorageVolume>(); vol && vol->usage() == Solid::StorageVolume::Encrypted) return false;
    }
    // recent and search entries are on the start page instead
    return section(src) != u"hidden"_s;
}

bool Places::lessThan(const QModelIndex &left, const QModelIndex &right) const
{
    static const QStringList order = {u"quick"_s, u"drives"_s, u"locked"_s, u"network"_s, u"other"_s};
    const int a = order.indexOf(section(left)), b = order.indexOf(section(right));
    if (a != b) return a < b;
    return left.row() < right.row();
}

QVariant Places::data(const QModelIndex &index, int role) const
{
    const QModelIndex src = mapToSource(index);
    switch (role) {
    case NameRole:
        return m_places->text(src);
    case UrlRole:
        return m_places->url(src).toString();
    case IconRole:
        return m_places->data(src, KFilePlacesModel::IconNameRole);
    case SectionRole:
        return section(src);
    case EjectableRole:
        return m_places->data(src, KFilePlacesModel::TeardownAllowedRole).toBool() || m_places->data(src, KFilePlacesModel::EjectAllowedRole).toBool();
    case MountedRole:
        return !m_places->setupNeeded(src);
    case UsedRole:
    case FreeTextRole: {
        const QUrl url = m_places->url(src);
        if (!url.isLocalFile() || m_places->setupNeeded(src) || section(src) != u"drives"_s) return role == UsedRole ? QVariant(-1.0) : QVariant(QString());
        const QStorageInfo info(url.toLocalFile());
        if (!info.isValid() || info.bytesTotal() <= 0) return role == UsedRole ? QVariant(-1.0) : QVariant(QString());
        if (role == UsedRole) return 1.0 - double(info.bytesAvailable()) / double(info.bytesTotal());
        KFormat f;
        return i18nc("free space", "%1 free of %2", f.formatByteSize(info.bytesAvailable(), 1, KFormat::JEDECBinaryDialect),
                     f.formatByteSize(info.bytesTotal(), 1, KFormat::JEDECBinaryDialect));
    }
    }
    return QSortFilterProxyModel::data(index, role);
}

bool Places::isEncrypted(const QModelIndex &src) const
{
    const Solid::Device dev = m_places->deviceForIndex(src);
    const auto *vol = dev.as<Solid::StorageVolume>();
    return vol && vol->usage() == Solid::StorageVolume::Encrypted;
}

QVariantList Places::drives() const
{
    QVariantList out;
    for (int r = 0; r < rowCount(); ++r) {
        const QModelIndex idx = index(r, 0);
        const QString sec = data(idx, SectionRole).toString();
        if (sec != u"drives"_s && sec != u"locked"_s) continue;
        out.append(QVariantMap{
            {u"row"_s, r},
            {u"name"_s, data(idx, NameRole)},
            {u"url"_s, data(idx, UrlRole)},
            {u"iconName"_s, data(idx, IconRole)},
            {u"used"_s, data(idx, UsedRole)},
            {u"freeText"_s, data(idx, FreeTextRole)},
            {u"mounted"_s, data(idx, MountedRole)},
            {u"locked"_s, isEncrypted(mapToSource(idx))},
        });
    }
    return out;
}

void Places::open(int row)
{
    const QModelIndex src = mapToSource(index(row, 0));
    if (!src.isValid()) return;
    if (m_places->setupNeeded(src)) {
        m_places->requestSetup(src);
        return;
    }
    Q_EMIT ready(m_places->url(src));
}

void Places::eject(int row)
{
    const QModelIndex src = mapToSource(index(row, 0));
    if (!src.isValid()) return;
    if (m_places->data(src, KFilePlacesModel::EjectAllowedRole).toBool()) {
        m_places->requestEject(src);
    } else {
        m_places->requestTeardown(src);
    }
}

QVariantMap Places::placeFor(const QUrl &url) const
{
    // the deepest place that contains the URL (Documents rather than Home)
    QModelIndex best;
    int bestLen = -1;
    for (int r = 0; r < m_places->rowCount(); ++r) {
        const QModelIndex idx = m_places->index(r, 0);
        if (m_places->isHidden(idx)) continue;
        const QUrl p = m_places->url(idx).adjusted(QUrl::StripTrailingSlash);
        if (p.isEmpty() || p.scheme() != url.scheme()) continue;
        const QString pp = p.path(), up = url.adjusted(QUrl::StripTrailingSlash).path();
        if (p.host() != url.host()) continue;
        if (up == pp || up.startsWith(pp.endsWith(u'/') ? pp : pp + u'/') || pp == u"/"_s) {
            if (pp.size() > bestLen) {
                bestLen = pp.size();
                best = idx;
            }
        }
    }
    if (!best.isValid()) return {};
    return {
        {u"name"_s, m_places->text(best)},
        {u"url"_s, m_places->url(best)},
        {u"iconName"_s, m_places->data(best, KFilePlacesModel::IconNameRole)},
    };
}

void Places::addPlace(const QUrl &url, const QString &name)
{
    if (isPinned(url)) return;
    m_places->addPlace(name, url);
}

void Places::removePlace(int row)
{
    const QModelIndex src = mapToSource(index(row, 0));
    if (src.isValid() && !m_places->isDevice(src)) m_places->removePlace(src);
}

int Places::rowOfUrl(const QUrl &url) const
{
    const QUrl a = url.adjusted(QUrl::StripTrailingSlash);
    for (int r = 0; r < rowCount(); ++r) {
        if (QUrl(data(index(r, 0), UrlRole).toString()).adjusted(QUrl::StripTrailingSlash) == a) return r;
    }
    return -1;
}

bool Places::isPinned(const QUrl &url) const
{
    const QUrl a = url.adjusted(QUrl::StripTrailingSlash);
    for (int r = 0; r < m_places->rowCount(); ++r) {
        const QModelIndex idx = m_places->index(r, 0);
        if (!m_places->isHidden(idx) && m_places->url(idx).adjusted(QUrl::StripTrailingSlash) == a) return true;
    }
    return false;
}
