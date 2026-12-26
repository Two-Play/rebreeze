/*
    The converters (length, area, volume, weight, temperature, speed,
    time, data size, energy, pressure, angle) and the date calculation.
    Units are exact decimal factors or fractions of the category's base
    unit, so 1 inch is exactly 2.54 cm and 36 km/h exactly 10 m/s.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "decimal.h"

#include <QDate>
#include <QObject>
#include <QVariant>

class Units : public QObject
{
    Q_OBJECT
    // [{id, name, icon}] in the order of the menu
    Q_PROPERTY(QVariantList categories READ categories CONSTANT)

public:
    explicit Units(QObject *parent = nullptr);

    QVariantList categories() const;
    // [{id, name, symbol}] of a category
    Q_INVOKABLE QVariantList units(const QString &category) const;
    // the units shown first (from, to)
    Q_INVOKABLE QStringList defaultUnits(const QString &category) const;
    // value in C notation ("12.5") from one unit to another, in C
    // notation; empty for an unknown unit or value
    Q_INVOKABLE QString convert(const QString &category, const QString &from, const QString &to, const QString &value) const;
    // C notation for the display: the separators of the language, at
    // most 16 digits
    Q_INVOKABLE QString format(const QString &value) const;
    // typed C notation for the display ("1234." → "1,234.")
    Q_INVOKABLE QString formatTyped(const QString &typed) const;
    // a pasted number in C notation, or empty
    Q_INVOKABLE QString parseNumber(const QString &text) const;
    Q_INVOKABLE QString decimalPoint() const { return m_point; }
    // the system clipboard, for the converter's Ctrl+C and Ctrl+V
    Q_INVOKABLE void copy(const QString &text) const;
    Q_INVOKABLE QString clipboardText() const;

    // ---- dates ----
    // from → to: {years, months, weeks, days, totalDays, same}; calendar
    // months and years, the rest in weeks and days
    QVariantMap dateDifference(QDate from, QDate to) const;
    // a date plus (or minus) years, months and days
    QDate addToDate(QDate date, int years, int months, int days, bool subtract) const;
    // the same for QML, with dates as "yyyy-MM-dd" (no time zones)
    Q_INVOKABLE QVariantMap difference(const QString &from, const QString &to) const;
    Q_INVOKABLE QString add(const QString &date, int years, int months, int days, bool subtract) const;
    // "Wednesday, 9 December 2026" in the language of the user
    Q_INVOKABLE QString longDate(const QString &date) const;
    Q_INVOKABLE QString today() const;
    // the month's name and year ("December 2026")
    Q_INVOKABLE QString monthTitle(int year, int month) const;

    void setSeparators(QChar point, QChar group);

private:
    struct Unit {
        QString id;
        QString name;
        QString symbol;
        Decimal numerator;     // value × numerator / denominator = base unit
        Decimal denominator;
        Decimal offset;        // temperatures: added before the factor
    };
    QList<Unit> unitsOf(const QString &category) const;

    QChar m_point = u'.';
    QChar m_group = u',';
};
