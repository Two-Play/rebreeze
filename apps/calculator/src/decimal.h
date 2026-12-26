/*
    A decimal number with 40 significant digits: what is typed is kept
    exactly, and adding, subtracting, multiplying and dividing work in
    decimal digits, so 0.1 + 0.2 is 0.3 and not 0.30000000000000004.
    Functions without an exact decimal result (sine, logarithm, …) go
    through long double and come back with 17 significant digits.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>

#include <cstdint>
#include <vector>

class Decimal
{
public:
    // significant digits kept by every operation
    static constexpr int Precision = 40;
    // larger (or smaller) exponents are an overflow
    static constexpr int MaxExponent = 9999;

    Decimal() = default;
    static Decimal fromInt(qint64 v);
    static Decimal fromUInt(quint64 v);
    // C notation: [-]digits[.digits][e[+|-]digits]; also "0x…" not
    static Decimal parse(QStringView text, bool *ok = nullptr);
    // a double result rounded to sig significant digits
    static Decimal fromLongDouble(long double v, int sig = 17);

    bool isZero() const { return m_digits.empty(); }
    bool isNegative() const { return m_negative; }
    bool isInteger() const { return m_exponent >= 0 || isZero(); }
    // exponent of the first significant digit (123 → 2, 0.05 → -2)
    int magnitude() const { return isZero() ? 0 : m_exponent + int(m_digits.size()) - 1; }
    // the number is too large to be shown (the calculator's overflow)
    bool overflows() const { return !isZero() && magnitude() > MaxExponent; }
    int significantDigits() const { return int(m_digits.size()); }

    Decimal operator-() const;
    Decimal abs() const;
    friend Decimal operator+(const Decimal &a, const Decimal &b);
    friend Decimal operator-(const Decimal &a, const Decimal &b);
    friend Decimal operator*(const Decimal &a, const Decimal &b);
    // b must not be zero
    friend Decimal operator/(const Decimal &a, const Decimal &b);
    friend bool operator==(const Decimal &a, const Decimal &b) { return compare(a, b) == 0; }
    friend bool operator!=(const Decimal &a, const Decimal &b) { return compare(a, b) != 0; }
    friend bool operator<(const Decimal &a, const Decimal &b) { return compare(a, b) < 0; }
    friend bool operator>(const Decimal &a, const Decimal &b) { return compare(a, b) > 0; }
    static int compare(const Decimal &a, const Decimal &b);

    // round half away from zero to sig significant digits
    Decimal rounded(int sig) const;
    // round to this many digits after the point
    Decimal roundedToPlaces(int places) const;
    // times 10^n
    Decimal shifted(int n) const;
    Decimal truncated() const;   // towards zero
    Decimal floor() const;
    Decimal ceil() const;
    // a - b * trunc(a / b): the remainder with the sign of a; b ≠ 0
    static Decimal remainder(const Decimal &a, const Decimal &b);
    // integer power, exact up to the precision; error when 0^-n
    static bool power(const Decimal &base, qint64 exponent, Decimal *result);
    // the square root by Newton's method (exact for perfect squares)
    static Decimal sqrt(const Decimal &v);

    long double toLongDouble() const;
    // the integer part as a 64-bit number; false if it does not fit
    bool toInt64(qint64 *v) const;
    // two's complement bits of an integer (wraps around 2^64)
    quint64 toBits() const;

    // plain C notation, all digits: "-123.45", "1e+50" for far exponents
    QString toString() const;
    // for the display: at most sig digits; fixed notation unless the
    // number is too large or small (or scientific is asked for); the
    // separators of the language
    QString format(int sig, QChar point, QChar group, bool scientific = false) const;

    // π and e with the full precision
    static Decimal pi();
    static Decimal e();

private:
    bool m_negative = false;
    // little-endian: m_digits[0] is the least significant digit
    std::vector<uint8_t> m_digits;
    int m_exponent = 0;    // value = digits × 10^exponent

    void normalize(int sig = Precision);
};

// a typed or pasted number in C notation ("1.234,5" → "1234.5" in German,
// "1,234.5" in English), or empty if it is none
QString normalizedNumber(QString text, QChar point, QChar group);
