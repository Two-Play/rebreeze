/*
    The entries of the clipboard history as the popup lists them. This
    program keeps no history and does not watch the clipboard: the entries
    are Klipper's, handed over while the popup is open

      - by the bridge plasmoid inside plasmashell (org.kde.rebreeze.clipboard),
        which reads Klipper's own model: text, pictures, files, stars, or
      - without the bridge, from Klipper's D-Bus interface: text only, no
        pinning and no deleting of single entries ("limited").

    Pinned (starred) entries come first, then the newest. The list is
    dropped again when the popup closes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QJsonArray>
#include <QUrl>

class History : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY changed)
    // entries before the search
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(int pinned READ pinned NOTIFY changed)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    // "bridge", "klipper" (text only) or "" (nothing answers)
    Q_PROPERTY(QString source READ source NOTIFY changed)
    Q_PROPERTY(bool limited READ limited NOTIFY changed)
    // the first answer has arrived
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
public:
    enum Kind { Text = 0, Image = 1, Files = 2 };
    Q_ENUM(Kind)
    enum Roles { UuidRole = Qt::UserRole + 1, KindRole, TextRole, StarredRole, ImageRole, FilesRole };

    explicit History(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_rows.size(); }
    int total() const { return m_all.size(); }
    int pinned() const;
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    QString source() const { return m_source; }
    bool limited() const { return m_source != QLatin1String("bridge"); }
    bool loaded() const { return m_loaded; }

    // from the bridge: [{uuid, type, text, starred, image}], newest first
    void setEntries(const QJsonArray &entries);
    // from Klipper's D-Bus interface: the texts, newest first
    void setTexts(const QStringList &texts);
    // nothing answered
    void setNone();
    void clear();

    Q_INVOKABLE QString uuidAt(int row) const;
    // an entry as a map (tests)
    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE int rowOf(const QString &uuid) const;

Q_SIGNALS:
    void changed();
    void filterChanged();

private:
    struct Entry {
        QString uuid;
        Kind kind = Text;
        QString text;
        bool starred = false;
        QUrl image;
        QStringList files;
    };
    void refresh();
    QList<Entry> m_all;
    QList<int> m_rows;
    QString m_filter;
    QString m_source;
    bool m_loaded = false;
};
