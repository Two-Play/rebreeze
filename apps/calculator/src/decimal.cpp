/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "decimal.h"

#include <QRegularExpression>

#include <algorithm>
#include <charconv>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <limits>
#include <string>

using Digits = std::vector<uint8_t>;

namespace
{
void trimHigh(Digits &d)
{
    while (!d.empty() && d.back() == 0) d.pop_back();
}

int compareMagnitude(const Digits &a, const Digits &b)
{
    if (a.size() != b.size()) return a.size() < b.size() ? -1 : 1;
    for (size_t i = a.size(); i-- > 0;) {
        if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
    }
    return 0;
}

Digits addMagnitude(const Digits &a, const Digits &b)
{
    Digits r(std::max(a.size(), b.size()) + 1, 0);
    int carry = 0;
    for (size_t i = 0; i < r.size(); ++i) {
        int s = carry + (i < a.size() ? a[i] : 0) + (i < b.size() ? b[i] : 0);
        r[i] = uint8_t(s % 10);
        carry = s / 10;
    }
    trimHigh(r);
    return r;
}

// a ≥ b
Digits subtractMagnitude(const Digits &a, const Digits &b)
{
    Digits r(a.size(), 0);
    int borrow = 0;
    for (size_t i = 0; i < a.size(); ++i) {
        int s = a[i] - borrow - (i < b.size() ? b[i] : 0);
        borrow = s < 0;
        r[i] = uint8_t(s < 0 ? s + 10 : s);
    }
    trimHigh(r);
    return r;
}

Digits digitsOf(quint64 v)
{
    Digits d;
    while (v) {
        d.push_back(uint8_t(v % 10));
        v /= 10;
    }
    return d;
}
}

void Decimal::normalize(int sig)
{
    trimHigh(m_digits);
    if (m_digits.empty()) {
        m_negative = false;
        m_exponent = 0;
        return;
    }
    if (int(m_digits.size()) > sig) {
        const size_t drop = m_digits.size() - std::max(sig, 0);
        const bool up = m_digits[drop - 1] >= 5;
        m_digits.erase(m_digits.begin(), m_digits.begin() + drop);
        m_exponent += int(drop);
        if (up) {
            size_t i = 0;
            for (; i < m_digits.size(); ++i) {
                if (m_digits[i] < 9) {
                    ++m_digits[i];
                    break;
                }
                m_digits[i] = 0;
            }
            if (i == m_digits.size()) m_digits.push_back(1);
        }
        if (m_digits.empty()) {   // sig 0
            m_negative = false;
            m_exponent = 0;
            return;
        }
    }
    size_t zeros = 0;
    while (zeros < m_digits.size() && m_digits[zeros] == 0) ++zeros;
    if (zeros) {
        m_digits.erase(m_digits.begin(), m_digits.begin() + zeros);
        m_exponent += int(zeros);
    }
}

Decimal Decimal::fromInt(qint64 v)
{
    Decimal d = fromUInt(v < 0 ? quint64(0) - quint64(v) : quint64(v));
    d.m_negative = v < 0;
    return d;
}

Decimal Decimal::fromUInt(quint64 v)
{
    Decimal d;
    d.m_digits = digitsOf(v);
    d.normalize();
    return d;
}

Decimal Decimal::parse(QStringView text, bool *ok)
{
    Decimal d;
    if (ok) *ok = false;
    qsizetype i = 0;
    const qsizetype n = text.size();
    bool negative = false;
    if (i < n && (text[i] == u'-' || text[i] == u'+')) {
        negative = text[i] == u'-';
        ++i;
    }
    Digits big;    // most significant first
    int fraction = 0;
    bool point = false, any = false;
    for (; i < n; ++i) {
        const QChar c = text[i];
        if (c.isDigit() && c.unicode() < 128) {
            any = true;
            if (big.empty() && c == u'0') {
                if (point) ++fraction;
                continue;
            }
            big.push_back(uint8_t(c.unicode() - '0'));
            if (point) ++fraction;
        } else if (c == u'.' && !point) {
            point = true;
        } else {
            break;
        }
    }
    if (!any) return Decimal();
    long exponent = 0;
    if (i < n && (text[i] == u'e' || text[i] == u'E')) {
        ++i;
        bool expNegative = false;
        if (i < n && (text[i] == u'-' || text[i] == u'+')) {
            expNegative = text[i] == u'-';
            ++i;
        }
        bool expAny = false;
        for (; i < n && text[i].isDigit() && text[i].unicode() < 128; ++i) {
            expAny = true;
            exponent = std::min(exponent * 10 + (text[i].unicode() - '0'), 1000000L);
        }
        if (!expAny) return Decimal();
        if (expNegative) exponent = -exponent;
    }
    if (i != n) return Decimal();
    d.m_digits.assign(big.rbegin(), big.rend());
    d.m_exponent = int(exponent) - fraction;
    d.m_negative = negative;
    d.normalize();
    if (ok) *ok = true;
    return d;
}

Decimal Decimal::fromLongDouble(long double v, int sig)
{
    if (!std::isfinite(v) || v == 0) return Decimal();
    // not snprintf: it would write the language's decimal comma
    char buffer[128];
    const auto end = std::to_chars(buffer, buffer + sizeof buffer, v, std::chars_format::scientific, std::clamp(sig, 1, 30) - 1).ptr;
    return parse(QString::fromLatin1(buffer, end - buffer));
}

Decimal Decimal::operator-() const
{
    Decimal d = *this;
    if (!d.isZero()) d.m_negative = !d.m_negative;
    return d;
}

Decimal Decimal::abs() const
{
    Decimal d = *this;
    d.m_negative = false;
    return d;
}

Decimal operator+(const Decimal &a, const Decimal &b)
{
    if (a.isZero()) return b;
    if (b.isZero()) return a;
    // far too small to change the other one's digits
    if (a.magnitude() - b.magnitude() > Decimal::Precision + 2) return a;
    if (b.magnitude() - a.magnitude() > Decimal::Precision + 2) return b;
    const int e = std::min(a.m_exponent, b.m_exponent);
    Digits x(a.m_exponent - e, 0), y(b.m_exponent - e, 0);
    x.insert(x.end(), a.m_digits.begin(), a.m_digits.end());
    y.insert(y.end(), b.m_digits.begin(), b.m_digits.end());
    Decimal r;
    r.m_exponent = e;
    if (a.m_negative == b.m_negative) {
        r.m_digits = addMagnitude(x, y);
        r.m_negative = a.m_negative;
    } else {
        const int c = compareMagnitude(x, y);
        if (c == 0) return Decimal();
        r.m_digits = c > 0 ? subtractMagnitude(x, y) : subtractMagnitude(y, x);
        r.m_negative = c > 0 ? a.m_negative : b.m_negative;
    }
    r.normalize();
    // what is left after cancelling is only the rounding of earlier
    // steps (1 ÷ 3 × 3 − 1): zero, as on paper
    if (!r.isZero() && r.magnitude() < std::max(a.magnitude(), b.magnitude()) - (Decimal::Precision - 4)) return Decimal();
    return r;
}

Decimal operator-(const Decimal &a, const Decimal &b)
{
    return a + (-b);
}

Decimal operator*(const Decimal &a, const Decimal &b)
{
    if (a.isZero() || b.isZero()) return Decimal();
    std::vector<int> sum(a.m_digits.size() + b.m_digits.size() + 1, 0);
    for (size_t i = 0; i < a.m_digits.size(); ++i)
        for (size_t j = 0; j < b.m_digits.size(); ++j) sum[i + j] += a.m_digits[i] * b.m_digits[j];
    Decimal r;
    r.m_digits.resize(sum.size());
    int carry = 0;
    for (size_t i = 0; i < sum.size(); ++i) {
        const int s = sum[i] + carry;
        r.m_digits[i] = uint8_t(s % 10);
        carry = s / 10;
    }
    r.m_exponent = a.m_exponent + b.m_exponent;
    r.m_negative = a.m_negative != b.m_negative;
    r.normalize();
    return r;
}

Decimal operator/(const Decimal &a, const Decimal &b)
{
    if (a.isZero() || b.isZero()) return Decimal();
    const int na = int(a.m_digits.size()), nb = int(b.m_digits.size());
    const int k = std::max(0, Decimal::Precision + 2 + nb - na);
    Digits numerator(k, 0);
    numerator.insert(numerator.end(), a.m_digits.begin(), a.m_digits.end());
    Digits quotient;    // most significant first
    Digits rest;
    for (size_t i = numerator.size(); i-- > 0;) {
        rest.insert(rest.begin(), numerator[i]);
        trimHigh(rest);
        uint8_t q = 0;
        while (compareMagnitude(rest, b.m_digits) >= 0) {
            rest = subtractMagnitude(rest, b.m_digits);
            ++q;
        }
        quotient.push_back(q);
    }
    Decimal r;
    r.m_digits.assign(quotient.rbegin(), quotient.rend());
    r.m_exponent = a.m_exponent - k - b.m_exponent;
    if (!rest.empty()) {   // more follows: rounds correctly
        r.m_digits.insert(r.m_digits.begin(), 1);
        --r.m_exponent;
    }
    r.m_negative = a.m_negative != b.m_negative;
    r.normalize();
    return r;
}

int Decimal::compare(const Decimal &a, const Decimal &b)
{
    const int sa = a.isZero() ? 0 : (a.m_negative ? -1 : 1);
    const int sb = b.isZero() ? 0 : (b.m_negative ? -1 : 1);
    if (sa != sb) return sa < sb ? -1 : 1;
    if (sa == 0) return 0;
    int c = 0;
    if (a.magnitude() != b.magnitude()) {
        c = a.magnitude() < b.magnitude() ? -1 : 1;
    } else {
        const size_t na = a.m_digits.size(), nb = b.m_digits.size();
        for (size_t t = 0; t < std::max(na, nb) && c == 0; ++t) {
            const int x = t < na ? a.m_digits[na - 1 - t] : 0;
            const int y = t < nb ? b.m_digits[nb - 1 - t] : 0;
            if (x != y) c = x < y ? -1 : 1;
        }
    }
    return sa < 0 ? -c : c;
}

Decimal Decimal::rounded(int sig) const
{
    Decimal d = *this;
    d.normalize(sig);
    return d;
}

Decimal Decimal::roundedToPlaces(int places) const
{
    if (isZero()) return *this;
    const int sig = magnitude() + 1 + places;
    if (sig < 0) return Decimal();
    if (sig == 0) {
        if (m_digits.back() < 5) return Decimal();
        Decimal d;
        d.m_digits = {1};
        d.m_exponent = -places;
        d.m_negative = m_negative;
        return d;
    }
    return rounded(sig);
}

Decimal Decimal::shifted(int n) const
{
    Decimal d = *this;
    if (!d.isZero()) d.m_exponent += n;
    return d;
}

Decimal Decimal::truncated() const
{
    if (m_exponent >= 0) return *this;
    const size_t drop = size_t(-m_exponent);
    if (drop >= m_digits.size()) return Decimal();
    Decimal d = *this;
    d.m_digits.erase(d.m_digits.begin(), d.m_digits.begin() + drop);
    d.m_exponent = 0;
    d.normalize();
    return d;
}

Decimal Decimal::floor() const
{
    const Decimal t = truncated();
    return m_negative && t != *this ? t - fromInt(1) : t;
}

Decimal Decimal::ceil() const
{
    const Decimal t = truncated();
    return !m_negative && t != *this ? t + fromInt(1) : t;
}

Decimal Decimal::remainder(const Decimal &a, const Decimal &b)
{
    if (b.isZero()) return Decimal();
    // a quotient with more digits than the precision: the rounded quotient
    // is useless, divide the digits exactly
    if (!a.isZero() && a.magnitude() - b.magnitude() >= Precision - 2 && a.magnitude() <= MaxExponent) {
        const int e = std::min(a.m_exponent, b.m_exponent);
        Digits x(a.m_exponent - e, 0), y(b.m_exponent - e, 0);
        x.insert(x.end(), a.m_digits.begin(), a.m_digits.end());
        y.insert(y.end(), b.m_digits.begin(), b.m_digits.end());
        Digits rest;   // little-endian
        for (size_t i = x.size(); i-- > 0;) {
            rest.insert(rest.begin(), x[i]);
            trimHigh(rest);
            while (compareMagnitude(rest, y) >= 0) rest = subtractMagnitude(rest, y);
        }
        Decimal r;
        r.m_digits = rest;
        r.m_exponent = e;
        r.m_negative = a.m_negative;
        r.normalize();
        return r;
    }
    const Decimal q = (a / b).truncated();
    Decimal r = a - b * q;
    // the rounded quotient may be one off
    const Decimal m = b.abs();
    if (!r.isZero() && r.isNegative() != a.isNegative()) r = a.isNegative() ? r - m : r + m;
    if (!(r.abs() < m)) r = a.isNegative() ? r + m : r - m;
    return r;
}

bool Decimal::power(const Decimal &base, qint64 exponent, Decimal *result)
{
    if (exponent == 0) {
        *result = fromInt(1);
        return true;
    }
    if (base.isZero()) {
        *result = Decimal();
        return exponent > 0;
    }
    const bool invert = exponent < 0;
    quint64 m = invert ? quint64(0) - quint64(exponent) : quint64(exponent);
    // far beyond what can be shown: no need to multiply it out
    const long double size = std::log10(std::fabs(base.toLongDouble())) * (long double)m;
    if (std::isfinite(size) && std::fabs(size) > MaxExponent + 5) {
        if ((size > 0) != invert) {
            Decimal huge;
            huge.m_digits = {1};
            huge.m_exponent = MaxExponent + 10;
            huge.m_negative = base.m_negative && (m & 1);
            *result = huge;
        } else {
            *result = Decimal();
        }
        return true;
    }
    Decimal r = fromInt(1), b = base;
    while (m) {
        if (m & 1) r = r * b;
        m >>= 1;
        if (m) b = b * b;
    }
    *result = invert ? fromInt(1) / r : r;
    return true;
}

Decimal Decimal::sqrt(const Decimal &v)
{
    if (v.isZero() || v.isNegative()) return Decimal();
    // a start near the root, also for exponents beyond long double
    const int half = v.magnitude() >= 0 ? v.magnitude() / 2 : -((-v.magnitude() + 1) / 2);
    Decimal scaled = v;
    scaled.m_exponent -= 2 * half;
    Decimal g = fromLongDouble(std::sqrt(scaled.toLongDouble()), 18);
    g.m_exponent += half;
    const Decimal two = fromInt(2);
    for (int i = 0; i < 12; ++i) {
        const Decimal next = (g + v / g) / two;
        if (next == g) break;
        g = next;
    }
    // exact roots come out exact (√0.25 = 0.5, √16 = 4)
    for (int sig : {32, 36}) {
        const Decimal c = g.rounded(sig);
        if (c * c == v) return c;
    }
    return g;
}

long double Decimal::toLongDouble() const
{
    if (isZero()) return 0;
    std::string s;
    if (m_negative) s += '-';
    for (size_t i = m_digits.size(); i-- > 0;) s += char('0' + m_digits[i]);
    s += 'e' + std::to_string(m_exponent);
    long double v = 0;   // not strtold: it reads the language's decimal comma
    const auto result = std::from_chars(s.data(), s.data() + s.size(), v);
    if (result.ec == std::errc::result_out_of_range) return m_negative ? -HUGE_VALL : (magnitude() > 0 ? HUGE_VALL : 0);
    return v;
}

bool Decimal::toInt64(qint64 *v) const
{
    const Decimal t = truncated();
    if (t.isZero()) {
        *v = 0;
        return true;
    }
    if (t.magnitude() > 18) return false;
    __int128 x = 0;
    for (size_t i = t.m_digits.size(); i-- > 0;) x = x * 10 + t.m_digits[i];
    for (int i = 0; i < t.m_exponent; ++i) x *= 10;
    if (t.m_negative) x = -x;
    if (x > std::numeric_limits<qint64>::max() || x < std::numeric_limits<qint64>::min()) return false;
    *v = qint64(x);
    return true;
}

quint64 Decimal::toBits() const
{
    const Decimal t = truncated();
    quint64 x = 0;
    for (size_t i = t.m_digits.size(); i-- > 0;) x = x * 10 + t.m_digits[i];
    for (int i = 0; i < t.m_exponent && x; ++i) x *= 10;
    return t.m_negative ? quint64(0) - x : x;
}

QString Decimal::toString() const
{
    if (isZero()) return QStringLiteral("0");
    QString digits;
    for (size_t i = m_digits.size(); i-- > 0;) digits += QChar(u'0' + m_digits[i]);
    const int mag = magnitude();
    QString s = m_negative ? QStringLiteral("-") : QString();
    if (mag < -20 || mag > 40) {
        s += digits.left(1);
        if (digits.size() > 1) s += u'.' + digits.mid(1);
        return s + (mag < 0 ? QStringLiteral("e-") : QStringLiteral("e+")) + QString::number(std::abs(mag));
    }
    if (m_exponent >= 0) return s + digits + QString(m_exponent, u'0');
    const int whole = int(m_digits.size()) + m_exponent;
    if (whole > 0) return s + digits.left(whole) + u'.' + digits.mid(whole);
    return s + QStringLiteral("0.") + QString(-whole, u'0') + digits;
}

QString Decimal::format(int sig, QChar point, QChar group, bool scientific) const
{
    const Decimal r = rounded(sig);
    if (r.isZero()) return QStringLiteral("0");
    QString digits;
    for (size_t i = r.m_digits.size(); i-- > 0;) digits += QChar(u'0' + r.m_digits[i]);
    const int mag = r.magnitude();
    const QString sign = r.m_negative ? QStringLiteral("-") : QString();
    if (scientific || mag >= sig || mag < -5) {
        QString s = sign + digits.left(1);
        if (digits.size() > 1) s += point + digits.mid(1);
        return s + (mag < 0 ? QStringLiteral("e-") : QStringLiteral("e+")) + QString::number(std::abs(mag));
    }
    QString whole, fraction;
    if (r.m_exponent >= 0) {
        whole = digits + QString(r.m_exponent, u'0');
    } else {
        const int n = int(r.m_digits.size()) + r.m_exponent;
        if (n > 0) {
            whole = digits.left(n);
            fraction = digits.mid(n);
        } else {
            whole = QStringLiteral("0");
            fraction = QString(-n, u'0') + digits;
        }
    }
    if (!group.isNull()) {
        for (qsizetype i = whole.size() - 3; i > 0; i -= 3) whole.insert(i, group);
    }
    return sign + whole + (fraction.isEmpty() ? QString() : point + fraction);
}

Decimal Decimal::pi()
{
    static const Decimal v = parse(u"3.14159265358979323846264338327950288419716939937510");
    return v;
}

Decimal Decimal::e()
{
    static const Decimal v = parse(u"2.71828182845904523536028747135266249775724709369995");
    return v;
}

QString normalizedNumber(QString t, QChar point, QChar group)
{
    static const QRegularExpression valid(QStringLiteral(u"^-?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?$"));
    for (QChar c : {QChar(u' '), QChar(0xa0), QChar(0x202f), QChar(u'\''), QChar(0x2019), QChar(u'_')}) t.remove(c);
    const int dots = int(t.count(u'.')), commas = int(t.count(u','));
    QChar decimal;
    if (dots && commas) {
        decimal = t.lastIndexOf(u'.') > t.lastIndexOf(u',') ? u'.' : u',';
        t.remove(decimal == u'.' ? u',' : u'.');
    } else if (dots || commas) {
        const QChar c = dots ? u'.' : u',';
        const qsizetype at = t.indexOf(c);
        qsizetype end = at + 1;
        while (end < t.size() && t.at(end).isDigit()) ++end;
        if (dots + commas > 1) t.remove(c);
        else if (c != point && end - at - 1 == 3 && c == group && t.left(at).remove(u'-') != QStringLiteral("0")) t.remove(c);
        else decimal = c;
    }
    if (!decimal.isNull()) t.replace(decimal, u'.');
    return valid.match(t).hasMatch() ? t : QString();
}

