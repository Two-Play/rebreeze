/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "units.h"

#include <KLocalizedString>

#include <QClipboard>
#include <QGuiApplication>
#include <QLocale>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace
{
Decimal num(const char *text)
{
    return Decimal::parse(QString::fromLatin1(text));
}
}

Units::Units(QObject *parent)
    : QObject(parent)
{
    const QLocale locale;
    m_point = locale.decimalPoint().isEmpty() ? u'.' : locale.decimalPoint().at(0);
    m_group = locale.groupSeparator().isEmpty() ? QChar() : locale.groupSeparator().at(0);
}

void Units::setSeparators(QChar point, QChar group)
{
    m_point = point;
    m_group = group;
}

QVariantList Units::categories() const
{
    auto c = [](const QString &id, const QString &name, const QString &icon) {
        return QVariantMap{{u"id"_s, id}, {u"name"_s, name}, {u"icon"_s, icon}};
    };
    return {
        c(u"length"_s, i18n("Length"), u"measure"_s),
        c(u"area"_s, i18n("Area"), u"select-rectangular"_s),
        c(u"volume"_s, i18n("Volume"), u"draw-cuboid"_s),
        c(u"weight"_s, i18n("Weight and mass"), u"package"_s),
        c(u"temperature"_s, i18n("Temperature"), u"temperature-normal"_s),
        c(u"speed"_s, i18n("Speed"), u"speedometer"_s),
        c(u"time"_s, i18n("Time"), u"chronometer"_s),
        c(u"data"_s, i18n("Data"), u"drive-harddisk"_s),
        c(u"energy"_s, i18n("Energy"), u"battery-full-charging"_s),
        c(u"pressure"_s, i18n("Pressure"), u"weather-overcast"_s),
        c(u"angle"_s, i18n("Angle"), u"rotation-allowed"_s),
    };
}

QList<Units::Unit> Units::unitsOf(const QString &category) const
{
    const Decimal one = Decimal::fromInt(1);
    auto u = [&](const char *id, const QString &name, const QString &symbol, const char *factor, const char *divisor = "1", const char *offset = "0") {
        return Unit{QString::fromLatin1(id), name, symbol, num(factor), num(divisor), num(offset)};
    };
    if (category == u"length"_s) {   // metres
        return {u("nm", i18n("Nanometres"), u"nm"_s, "1e-9"), u("um", i18n("Micrometres"), u"µm"_s, "1e-6"),
                u("mm", i18n("Millimetres"), u"mm"_s, "0.001"), u("cm", i18n("Centimetres"), u"cm"_s, "0.01"),
                u("m", i18n("Metres"), u"m"_s, "1"), u("km", i18n("Kilometres"), u"km"_s, "1000"),
                u("in", i18n("Inches"), u"in"_s, "0.0254"), u("ft", i18n("Feet"), u"ft"_s, "0.3048"),
                u("yd", i18n("Yards"), u"yd"_s, "0.9144"), u("mi", i18n("Miles"), u"mi"_s, "1609.344"),
                u("nmi", i18n("Nautical miles"), u"NM"_s, "1852")};
    }
    if (category == u"area"_s) {   // square metres
        return {u("mm2", i18n("Square millimetres"), u"mm²"_s, "1e-6"), u("cm2", i18n("Square centimetres"), u"cm²"_s, "1e-4"),
                u("m2", i18n("Square metres"), u"m²"_s, "1"), u("a", i18n("Ares"), u"a"_s, "100"),
                u("ha", i18n("Hectares"), u"ha"_s, "10000"), u("km2", i18n("Square kilometres"), u"km²"_s, "1e6"),
                u("in2", i18n("Square inches"), u"in²"_s, "0.00064516"), u("ft2", i18n("Square feet"), u"ft²"_s, "0.09290304"),
                u("yd2", i18n("Square yards"), u"yd²"_s, "0.83612736"), u("acre", i18n("Acres"), u"ac"_s, "4046.8564224"),
                u("mi2", i18n("Square miles"), u"mi²"_s, "2589988.110336")};
    }
    if (category == u"volume"_s) {   // litres
        return {u("ml", i18n("Millilitres"), u"ml"_s, "0.001"), u("cm3", i18n("Cubic centimetres"), u"cm³"_s, "0.001"),
                u("l", i18n("Litres"), u"l"_s, "1"), u("m3", i18n("Cubic metres"), u"m³"_s, "1000"),
                u("tsp", i18n("Teaspoons (US)"), u"tsp"_s, "0.00492892159375"),
                u("tbsp", i18n("Tablespoons (US)"), u"tbsp"_s, "0.01478676478125"),
                u("floz", i18n("Fluid ounces (US)"), u"fl oz"_s, "0.0295735295625"),
                u("cup", i18n("Cups (US)"), u"cup"_s, "0.2365882365"), u("pt", i18n("Pints (US)"), u"pt"_s, "0.473176473"),
                u("qt", i18n("Quarts (US)"), u"qt"_s, "0.946352946"), u("gal", i18n("Gallons (US)"), u"gal"_s, "3.785411784"),
                u("galuk", i18n("Gallons (UK)"), u"gal (UK)"_s, "4.54609"),
                u("in3", i18n("Cubic inches"), u"in³"_s, "0.016387064"), u("ft3", i18n("Cubic feet"), u"ft³"_s, "28.316846592")};
    }
    if (category == u"weight"_s) {   // kilograms
        return {u("ct", i18n("Carats"), u"ct"_s, "0.0002"), u("mg", i18n("Milligrams"), u"mg"_s, "1e-6"),
                u("g", i18n("Grams"), u"g"_s, "0.001"), u("kg", i18n("Kilograms"), u"kg"_s, "1"),
                u("t", i18n("Tonnes"), u"t"_s, "1000"), u("oz", i18n("Ounces"), u"oz"_s, "0.028349523125"),
                u("lb", i18n("Pounds"), u"lb"_s, "0.45359237"), u("st", i18n("Stones"), u"st"_s, "6.35029318"),
                u("shortton", i18n("Short tons (US)"), u"tn"_s, "907.18474"),
                u("longton", i18n("Long tons (UK)"), u"LT"_s, "1016.0469088")};
    }
    if (category == u"temperature"_s) {   // kelvin: (value + offset) × factor
        return {u("c", i18n("Celsius"), u"°C"_s, "1", "1", "273.15"), u("f", i18n("Fahrenheit"), u"°F"_s, "5", "9", "459.67"),
                u("k", i18n("Kelvin"), u"K"_s, "1"), u("r", i18n("Rankine"), u"°R"_s, "5", "9")};
    }
    if (category == u"speed"_s) {   // metres per second
        return {u("cms", i18n("Centimetres per second"), u"cm/s"_s, "0.01"), u("ms", i18n("Metres per second"), u"m/s"_s, "1"),
                u("kmh", i18n("Kilometres per hour"), u"km/h"_s, "1000", "3600"),
                u("fts", i18n("Feet per second"), u"ft/s"_s, "0.3048"), u("mph", i18n("Miles per hour"), u"mph"_s, "0.44704"),
                u("kn", i18n("Knots"), u"kn"_s, "1852", "3600")};
    }
    if (category == u"time"_s) {   // seconds
        return {u("us", i18n("Microseconds"), u"µs"_s, "1e-6"), u("ms", i18n("Milliseconds"), u"ms"_s, "0.001"),
                u("s", i18n("Seconds"), u"s"_s, "1"), u("min", i18n("Minutes"), u"min"_s, "60"),
                u("h", i18n("Hours"), u"h"_s, "3600"), u("d", i18n("Days"), u"d"_s, "86400"),
                u("wk", i18n("Weeks"), u"wk"_s, "604800"), u("yr", i18n("Years (365 days)"), u"yr"_s, "31536000")};
    }
    if (category == u"data"_s) {   // bytes
        return {u("bit", i18n("Bits"), u"bit"_s, "1", "8"), u("B", i18n("Bytes"), u"B"_s, "1"),
                u("kbit", i18n("Kilobits"), u"kbit"_s, "125"), u("kB", i18n("Kilobytes"), u"kB"_s, "1000"),
                u("KiB", i18n("Kibibytes"), u"KiB"_s, "1024"), u("Mbit", i18n("Megabits"), u"Mbit"_s, "125000"),
                u("MB", i18n("Megabytes"), u"MB"_s, "1e6"), u("MiB", i18n("Mebibytes"), u"MiB"_s, "1048576"),
                u("Gbit", i18n("Gigabits"), u"Gbit"_s, "1.25e8"), u("GB", i18n("Gigabytes"), u"GB"_s, "1e9"),
                u("GiB", i18n("Gibibytes"), u"GiB"_s, "1073741824"), u("TB", i18n("Terabytes"), u"TB"_s, "1e12"),
                u("TiB", i18n("Tebibytes"), u"TiB"_s, "1099511627776"), u("PB", i18n("Petabytes"), u"PB"_s, "1e15"),
                u("PiB", i18n("Pebibytes"), u"PiB"_s, "1125899906842624")};
    }
    if (category == u"energy"_s) {   // joules
        return {u("eV", i18n("Electron volts"), u"eV"_s, "1.602176634e-19"), u("J", i18n("Joules"), u"J"_s, "1"),
                u("kJ", i18n("Kilojoules"), u"kJ"_s, "1000"), u("cal", i18n("Calories"), u"cal"_s, "4.184"),
                u("kcal", i18n("Kilocalories"), u"kcal"_s, "4184"), u("Wh", i18n("Watt hours"), u"Wh"_s, "3600"),
                u("kWh", i18n("Kilowatt hours"), u"kWh"_s, "3600000"),
                u("BTU", i18n("British thermal units"), u"BTU"_s, "1055.05585262"),
                u("ftlb", i18n("Foot-pounds"), u"ft·lbf"_s, "1.3558179483314004")};
    }
    if (category == u"pressure"_s) {   // pascals
        return {u("Pa", i18n("Pascals"), u"Pa"_s, "1"), u("hPa", i18n("Hectopascals"), u"hPa"_s, "100"),
                u("kPa", i18n("Kilopascals"), u"kPa"_s, "1000"), u("MPa", i18n("Megapascals"), u"MPa"_s, "1e6"),
                u("mbar", i18n("Millibars"), u"mbar"_s, "100"), u("bar", i18n("Bars"), u"bar"_s, "100000"),
                u("atm", i18n("Atmospheres"), u"atm"_s, "101325"), u("mmHg", i18n("Millimetres of mercury"), u"mmHg"_s, "133.322387415"),
                u("psi", i18n("Pounds per square inch"), u"psi"_s, "6894.757293168361336722673445")};
    }
    if (category == u"angle"_s) {   // degrees
        QList<Unit> list{u("deg", i18n("Degrees"), u"°"_s, "1"), u("rad", i18n("Radians"), u"rad"_s, "180"),
                         u("grad", i18n("Gradians"), u"gon"_s, "0.9"), u("arcmin", i18n("Minutes of arc"), u"′"_s, "1", "60"),
                         u("arcsec", i18n("Seconds of arc"), u"″"_s, "1", "3600"), u("turn", i18n("Turns"), u"tr"_s, "360")};
        list[1].denominator = Decimal::pi();
        return list;
    }
    Q_UNUSED(one)
    return {};
}

QVariantList Units::units(const QString &category) const
{
    QVariantList list;
    for (const Unit &u : unitsOf(category))
        list << QVariantMap{{u"id"_s, u.id}, {u"name"_s, u.name}, {u"symbol"_s, u.symbol}};
    return list;
}

QStringList Units::defaultUnits(const QString &category) const
{
    static const QHash<QString, QStringList> defaults{
        {u"length"_s, {u"cm"_s, u"in"_s}}, {u"area"_s, {u"m2"_s, u"ft2"_s}}, {u"volume"_s, {u"l"_s, u"gal"_s}},
        {u"weight"_s, {u"kg"_s, u"lb"_s}}, {u"temperature"_s, {u"c"_s, u"f"_s}}, {u"speed"_s, {u"kmh"_s, u"mph"_s}},
        {u"time"_s, {u"h"_s, u"min"_s}}, {u"data"_s, {u"GB"_s, u"GiB"_s}}, {u"energy"_s, {u"kcal"_s, u"kJ"_s}},
        {u"pressure"_s, {u"bar"_s, u"psi"_s}}, {u"angle"_s, {u"deg"_s, u"rad"_s}}};
    return defaults.value(category);
}

QString Units::convert(const QString &category, const QString &from, const QString &to, const QString &value) const
{
    bool ok = false;
    const Decimal v = Decimal::parse(value, &ok);
    if (!ok) return QString();
    const QList<Unit> list = unitsOf(category);
    const Unit *a = nullptr, *b = nullptr;
    for (const Unit &u : list) {
        if (u.id == from) a = &u;
        if (u.id == to) b = &u;
    }
    if (!a || !b) return QString();
    if (a == b) return v.toString();
    // (v + offsetA) × numA / denA = base = (r + offsetB) × numB / denB
    const Decimal r = (v + a->offset) * a->numerator * b->denominator / (a->denominator * b->numerator) - b->offset;
    return r.rounded(34).toString();
}

QString Units::format(const QString &value) const
{
    bool ok = false;
    const Decimal v = Decimal::parse(value, &ok);
    if (!ok) return QString();
    return v.format(16, m_point, m_group);
}

QString Units::formatTyped(const QString &typed) const
{
    QString t = typed;
    if (t.isEmpty() || t == u"-"_s) return u"0"_s;
    const bool negative = t.startsWith(u'-');
    if (negative) t.remove(0, 1);
    const qsizetype dot = t.indexOf(u'.');
    QString whole = dot < 0 ? t : t.left(dot);
    if (whole.isEmpty()) whole = u"0"_s;
    if (!m_group.isNull()) {
        for (qsizetype i = whole.size() - 3; i > 0; i -= 3) whole.insert(i, m_group);
    }
    return (negative ? u"-"_s : QString()) + whole + (dot < 0 ? QString() : m_point + t.mid(dot + 1));
}

QString Units::parseNumber(const QString &text) const
{
    QString t = text.trimmed();
    t.replace(u'−', u'-');
    const QString n = normalizedNumber(t, m_point, m_group);
    return n.contains(u'e', Qt::CaseInsensitive) ? Decimal::parse(n).toString() : n;
}

void Units::copy(const QString &text) const
{
    if (auto *gui = qobject_cast<QGuiApplication *>(QCoreApplication::instance())) gui->clipboard()->setText(text);
}

QString Units::clipboardText() const
{
    auto *gui = qobject_cast<QGuiApplication *>(QCoreApplication::instance());
    return gui ? gui->clipboard()->text() : QString();
}

// ---- dates -------------------------------------------------------------------

QVariantMap Units::dateDifference(QDate from, QDate to) const
{
    if (!from.isValid() || !to.isValid()) return {};
    if (to < from) std::swap(from, to);
    int months = (to.year() - from.year()) * 12 + to.month() - from.month();
    if (from.addMonths(months) > to) --months;
    const int rest = int(from.addMonths(months).daysTo(to));
    return {{u"years"_s, months / 12}, {u"months"_s, months % 12}, {u"weeks"_s, rest / 7}, {u"days"_s, rest % 7},
            {u"totalDays"_s, qint64(from.daysTo(to))}, {u"same"_s, from == to}};
}

QDate Units::addToDate(QDate date, int years, int months, int days, bool subtract) const
{
    if (!date.isValid()) return {};
    const int sign = subtract ? -1 : 1;
    return date.addYears(sign * years).addMonths(sign * months).addDays(qint64(sign) * days);
}

QVariantMap Units::difference(const QString &from, const QString &to) const
{
    return dateDifference(QDate::fromString(from, Qt::ISODate), QDate::fromString(to, Qt::ISODate));
}

QString Units::add(const QString &date, int years, int months, int days, bool subtract) const
{
    return addToDate(QDate::fromString(date, Qt::ISODate), years, months, days, subtract).toString(Qt::ISODate);
}

QString Units::longDate(const QString &date) const
{
    return QLocale().toString(QDate::fromString(date, Qt::ISODate), QLocale::LongFormat);
}

QString Units::today() const
{
    return QDate::currentDate().toString(Qt::ISODate);
}

QString Units::monthTitle(int year, int month) const
{
    return QLocale().standaloneMonthName(month, QLocale::LongFormat) + u' ' + QString::number(year);
}
