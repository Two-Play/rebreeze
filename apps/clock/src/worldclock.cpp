/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "worldclock.h"
#include "clocksource.h"
#include "config.h"

#include <KConfigGroup>
#include <KLocalizedString>

#include <QFile>
#include <QLocale>
#include <QRegularExpression>
#include <QTimeZone>

#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

WorldClocks::WorldClocks(QObject *parent)
    : QAbstractListModel(parent)
{
    loadCoordinates();
    m_zones = Config::instance()->file()->group(u"World"_s).readEntry("Zones", QStringList());
    m_zones.removeIf([](const QString &z) { return !QTimeZone(z.toUtf8()).isValid(); });
    // every second: the hands and the times
    connect(ClockSource::instance(), &ClockSource::tick, this, [this] {
        if (!m_zones.isEmpty()) Q_EMIT dataChanged(index(0), index(int(m_zones.size()) - 1));
        Q_EMIT ticked();
    });
}

int WorldClocks::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_zones.size());
}

QHash<int, QByteArray> WorldClocks::roleNames() const
{
    return {{IdRole, "zoneId"},       {CityRole, "city"},     {CountryRole, "country"},   {OffsetRole, "offset"},
            {OffsetTextRole, "offsetText"}, {TimeTextRole, "timeText"}, {DayTextRole, "dayText"}, {HourRole, "hour"},
            {MinuteRole, "minute"},   {SecondRole, "second"}, {IsDayRole, "isDay"},       {AbbreviationRole, "abbreviation"}};
}

QVariant WorldClocks::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_zones.size()) return {};
    const QString &id = m_zones.at(index.row());
    const ClockSource *clock = ClockSource::instance();
    const qint64 now = clock->nowMs();
    const QTimeZone zone(id.toUtf8());
    const QDateTime there = QDateTime::fromMSecsSinceEpoch(now, zone);
    switch (role) {
    case IdRole: return id;
    case CityRole: return cityName(id);
    case CountryRole: return QLocale::territoryToString(zone.territory());
    case OffsetRole: return offsetToLocal(id, now);
    case OffsetTextRole: return Format::offset(offsetToLocal(id, now));
    case TimeTextRole: return Format::time(there, Config::instance()->use24());
    case DayTextRole: {
        const qint64 days = clock->now().date().daysTo(there.date());
        if (days == 0) return i18nc("the day at a place of the world clock", "Today");
        if (days == 1) return i18nc("the day at a place of the world clock", "Tomorrow");
        if (days == -1) return i18nc("the day at a place of the world clock", "Yesterday");
        return QLocale().toString(there.date(), QLocale::ShortFormat);
    }
    case HourRole: return there.time().hour();
    case MinuteRole: return there.time().minute();
    case SecondRole: return there.time().second();
    case IsDayRole: return isDay(id, now);
    case AbbreviationRole: return zone.abbreviation(there);
    }
    return {};
}

QVariantMap WorldClocks::local() const
{
    const QString id = ClockSource::instance()->zoneId();
    return {{u"zoneId"_s, id}, {u"city"_s, cityName(id)}, {u"isDay"_s, isDay(id, ClockSource::instance()->nowMs())}};
}

QVariantMap WorldClocks::get(const QString &zoneId) const
{
    const int row = int(m_zones.indexOf(zoneId));
    if (row < 0) return {};
    QVariantMap m;
    const auto names = roleNames();
    for (auto it = names.cbegin(); it != names.cend(); ++it) m.insert(QString::fromUtf8(it.value()), data(index(row), it.key()));
    return m;
}

QString WorldClocks::cityName(const QString &zoneId)
{
    QString city = zoneId.section(u'/', -1);
    city.replace(u'_', u' ');
    return city;
}

int WorldClocks::offsetToLocal(const QString &zoneId, qint64 ms)
{
    const QDateTime at = QDateTime::fromMSecsSinceEpoch(ms, QTimeZone::UTC);
    const int there = QTimeZone(zoneId.toUtf8()).offsetFromUtc(at);
    const int here = ClockSource::instance()->zone().offsetFromUtc(at);
    return there - here;
}

// ---- day and night ----------------------------------------------------------------

double WorldClocks::sunElevation(double latitude, double longitude, qint64 ms)
{
    // the sun's position, after the approximation of the Astronomical
    // Almanac (good to about a degree, plenty for day or night)
    constexpr double rad = M_PI / 180.0;
    const double n = ms / 86400000.0 + 2440587.5 - 2451545.0;
    const double L = std::fmod(280.460 + 0.9856474 * n, 360.0);
    const double g = std::fmod(357.528 + 0.9856003 * n, 360.0) * rad;
    const double lambda = (L + 1.915 * std::sin(g) + 0.020 * std::sin(2 * g)) * rad;
    const double eps = (23.439 - 0.0000004 * n) * rad;
    const double ra = std::atan2(std::cos(eps) * std::sin(lambda), std::cos(lambda));
    const double dec = std::asin(std::sin(eps) * std::sin(lambda));
    const double gmst = std::fmod(280.46061837 + 360.98564736629 * n, 360.0);
    const double hourAngle = (gmst + longitude) * rad - ra;
    const double lat = latitude * rad;
    return std::asin(std::sin(lat) * std::sin(dec) + std::cos(lat) * std::cos(dec) * std::cos(hourAngle)) / rad;
}

bool WorldClocks::isDay(const QString &zoneId, qint64 ms) const
{
    const QPointF c = coordinates(zoneId);
    // the sun's upper edge over the horizon, with the air's refraction
    if (!std::isnan(c.x())) return sunElevation(c.x(), c.y(), ms) > -0.833;
    // no coordinates: from 7 to 19 o'clock
    const int h = QDateTime::fromMSecsSinceEpoch(ms, QTimeZone(zoneId.toUtf8())).time().hour();
    return h >= 7 && h < 19;
}

void WorldClocks::loadCoordinates()
{
    // "DE\t+5230+01322\tEurope/Berlin\t…": ±DDMM[SS]±DDDMM[SS]
    static const QRegularExpression re(u"^([+-])(\\d{2})(\\d{2})(\\d{2})?([+-])(\\d{3})(\\d{2})(\\d{2})?$"_s);
    const QStringList dirs{u"/usr/share/zoneinfo"_s, u"/usr/share/lib/zoneinfo"_s};
    for (const QString &dir : dirs) {
        for (const QString name : {u"zone1970.tab"_s, u"zone.tab"_s}) {
            QFile f(dir + u'/' + name);
            if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) continue;
            while (!f.atEnd()) {
                const QString line = QString::fromUtf8(f.readLine()).trimmed();
                if (line.startsWith(u'#')) continue;
                const QStringList cols = line.split(u'\t');
                if (cols.size() < 3 || m_coords.contains(cols.at(2))) continue;
                const auto m = re.match(cols.at(1));
                if (!m.hasMatch()) continue;
                const double lat = (m.captured(2).toInt() + m.captured(3).toInt() / 60.0 + m.captured(4).toInt() / 3600.0) * (m.captured(1) == u"-" ? -1 : 1);
                const double lon = (m.captured(6).toInt() + m.captured(7).toInt() / 60.0 + m.captured(8).toInt() / 3600.0) * (m.captured(5) == u"-" ? -1 : 1);
                m_coords.insert(cols.at(2), QPointF(lat, lon));
            }
        }
        if (!m_coords.isEmpty()) break;
    }
}

// ---- search -----------------------------------------------------------------------

void WorldClocks::buildIndex() const
{
    if (!m_index.isEmpty()) return;
    for (const QByteArray &raw : QTimeZone::availableTimeZoneIds()) {
        const QString id = QString::fromUtf8(raw);
        // places only: no "UTC", "Etc/GMT+5" or old aliases like "US/Eastern"
        if (!id.contains(u'/') || id.startsWith(u"Etc/"_s) || id.startsWith(u"SystemV/"_s) || id.startsWith(u"US/"_s)
            || id.startsWith(u"posix/"_s) || id.startsWith(u"right/"_s))
            continue;
        const QString first = id.section(u'/', 0, 0);
        static const QStringList regions{u"Africa"_s, u"America"_s, u"Antarctica"_s, u"Arctic"_s, u"Asia"_s, u"Atlantic"_s,
                                         u"Australia"_s, u"Europe"_s, u"Indian"_s, u"Pacific"_s};
        if (!regions.contains(first)) continue;
        Place p;
        p.id = id;
        p.city = cityName(id);
        p.country = QLocale::territoryToString(QTimeZone(raw).territory());
        p.haystack = (p.city + u' ' + p.country + u' ' + id).toCaseFolded();
        m_index << p;
    }
    std::sort(m_index.begin(), m_index.end(), [](const Place &a, const Place &b) { return a.city.localeAwareCompare(b.city) < 0; });
}

QVariantList WorldClocks::search(const QString &text, int limit) const
{
    buildIndex();
    const QString needle = text.trimmed().toCaseFolded();
    QVariantList starts, inside;
    const qint64 now = ClockSource::instance()->nowMs();
    for (const Place &p : std::as_const(m_index)) {
        const bool cityStarts = p.city.toCaseFolded().startsWith(needle);
        if (!needle.isEmpty() && !cityStarts && !p.haystack.contains(needle)) continue;
        const QVariantMap m{{u"zoneId"_s, p.id},
                            {u"city"_s, p.city},
                            {u"country"_s, p.country},
                            {u"offsetText"_s, Format::offset(offsetToLocal(p.id, now))},
                            {u"added"_s, m_zones.contains(p.id)}};
        // cities that start with the text first
        (cityStarts ? starts : inside) << m;
        if (starts.size() >= limit) break;
    }
    return (starts + inside).mid(0, limit);
}

// ---- the list ---------------------------------------------------------------------

bool WorldClocks::add(const QString &zoneId)
{
    if (m_zones.contains(zoneId) || !QTimeZone(zoneId.toUtf8()).isValid()) return false;
    const int row = int(m_zones.size());
    beginInsertRows({}, row, row);
    m_zones << zoneId;
    endInsertRows();
    save();
    Q_EMIT countChanged();
    return true;
}

void WorldClocks::remove(const QString &zoneId)
{
    const int row = int(m_zones.indexOf(zoneId));
    if (row < 0) return;
    beginRemoveRows({}, row, row);
    m_zones.removeAt(row);
    endRemoveRows();
    save();
    Q_EMIT countChanged();
}

void WorldClocks::move(int from, int to)
{
    if (from < 0 || to < 0 || from >= m_zones.size() || to >= m_zones.size() || from == to) return;
    beginMoveRows({}, from, from, {}, to > from ? to + 1 : to);
    m_zones.move(from, to);
    endMoveRows();
    save();
}

void WorldClocks::save()
{
    Config::instance()->file()->group(u"World"_s).writeEntry("Zones", m_zones);
    Config::instance()->file()->sync();
}
