/*
    The navigation on the left: KDE's places (the same list as in Dolphin
    and the file dialogs) with role names for QML, in groups:
    quick access, this PC (drives with their fill level),
    network.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QSortFilterProxyModel>
#include <QUrl>

class KFilePlacesModel;

class Places : public QSortFilterProxyModel
{
    Q_OBJECT
    // the drives with free space, for the start page
    Q_PROPERTY(QVariantList drives READ drives NOTIFY drivesChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 100,
        UrlRole,
        IconRole,
        SectionRole, // "quick", "drives", "network", "other"
        EjectableRole,
        MountedRole,
        UsedRole,    // 0..1, -1 unknown
        FreeTextRole,
    };

    explicit Places(QObject *parent = nullptr);

    QHash<int, QByteArray> roleNames() const override;
    QVariant data(const QModelIndex &index, int role) const override;

    QVariantList drives() const;

    // a place that needs mounting first: mounts it and then emits ready
    Q_INVOKABLE void open(int row);
    Q_INVOKABLE void eject(int row);
    // the name and icon of the place a URL lies in (for the address bar)
    Q_INVOKABLE QVariantMap placeFor(const QUrl &url) const;
    Q_INVOKABLE void addPlace(const QUrl &url, const QString &name);
    Q_INVOKABLE void removePlace(int row);
    // the row now showing this place, -1 when it is gone (menus must not keep row numbers)
    Q_INVOKABLE int rowOfUrl(const QUrl &url) const;
    Q_INVOKABLE bool isPinned(const QUrl &url) const;

Q_SIGNALS:
    void ready(const QUrl &url);
    void failed(const QString &message);
    void drivesChanged();

protected:
    bool filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const override;
    bool lessThan(const QModelIndex &left, const QModelIndex &right) const override;

private:
    QString section(const QModelIndex &source) const;
    bool isEncrypted(const QModelIndex &source) const;
    KFilePlacesModel *m_places;
};
