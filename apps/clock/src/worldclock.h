/*
    The world clock: places chosen from the IANA time zones (QTimeZone),
    each with its time, the difference to the local time, today or
    tomorrow, and whether the sun is up there (from the place's
    coordinates in zone1970.tab / zone.tab). Kept in rebreeze-clockrc,
    [World] Zones.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QPointF>

class WorldClocks : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    // the local place: {zoneId, city, isDay}
    Q_PROPERTY(QVariantMap local READ local NOTIFY ticked)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        CityRole,
        CountryRole,
        OffsetRole,
        OffsetTextRole,
        TimeTextRole,
        DayTextRole,
        HourRole,
        MinuteRole,
        SecondRole,
        IsDayRole,
        AbbreviationRole,
    };

    explicit WorldClocks(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // places whose city, country or zone name contain the text: {zoneId, city, country, offsetText}
    Q_INVOKABLE QVariantList search(const QString &text, int limit = 40) const;
    Q_INVOKABLE bool add(const QString &zoneId);
    Q_INVOKABLE void remove(const QString &zoneId);
    Q_INVOKABLE void move(int from, int to);
    Q_INVOKABLE bool contains(const QString &zoneId) const { return m_zones.contains(zoneId); }
    Q_INVOKABLE QVariantMap get(const QString &zoneId) const;

    // "New York" from "America/New_York"
    Q_INVOKABLE static QString cityName(const QString &zoneId);
    // seconds the place is ahead of the local time (negative: behind)
    static int offsetToLocal(const QString &zoneId, qint64 ms);
    // the sun's height over the horizon in degrees, at that moment and place
    static double sunElevation(double latitude, double longitude, qint64 ms);
    bool isDay(const QString &zoneId, qint64 ms) const;
    QPointF coordinates(const QString &zoneId) const { return m_coords.value(zoneId, QPointF(qQNaN(), qQNaN())); }

    QVariantMap local() const;

Q_SIGNALS:
    void countChanged();
    void ticked();

private:
    struct Place {
        QString id, city, country, haystack;
    };
    void loadCoordinates();
    void buildIndex() const;
    void save();

    QStringList m_zones;
    QHash<QString, QPointF> m_coords; // latitude, longitude
    mutable QList<Place> m_index;
};
