/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "engine.h"

#include <KLocalizedString>

#include <QClipboard>
#include <QGuiApplication>
#include <QLocale>
#include <QRandomGenerator>
#include <QRegularExpression>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace Qt::StringLiterals;

namespace
{
constexpr long double Pi = 3.141592653589793238462643383279502884L;
constexpr long double Ln10 = 2.302585092994045684017991454684364208L;
constexpr long double Log10E = 0.434294481903251827651128918916605082L;

bool isBitwise(const QString &op)
{
    static const QStringList ops{u"and"_s, u"or"_s, u"xor"_s, u"nand"_s, u"nor"_s, u"lsh"_s, u"rsh"_s};
    return ops.contains(op);
}

// log10 of a positive number, also beyond the range of long double
long double log10Of(const Decimal &x)
{
    const int mag = x.magnitude();
    return mag + std::log10(x.shifted(-mag).toLongDouble());
}

// 10^t for a long double t, with the exponent kept apart
Decimal tenTo(long double t)
{
    const long double whole = std::floor(t);
    return Decimal::fromLongDouble(std::pow(10.0L, t - whole), 17).shifted(int(whole));
}

// "(2 + 3)" rather than "( 2 + 3 )"
QString joined(const QStringList &tokens)
{
    QString s = tokens.join(u' ');
    s.replace(u"( "_s, u"("_s);
    s.replace(u" )"_s, u")"_s);
    return s;
}
}

Engine::Engine(QObject *parent)
    : QObject(parent)
{
    const QLocale locale;
    m_point = locale.decimalPoint().isEmpty() ? u'.' : locale.decimalPoint().at(0);
    m_group = locale.groupSeparator().isEmpty() ? QChar() : locale.groupSeparator().at(0);
}

void Engine::setSeparators(QChar point, QChar group)
{
    m_point = point;
    m_group = group;
    Q_EMIT changed();
    Q_EMIT memoryChanged();
}

// ---- state -------------------------------------------------------------------

void Engine::setMode(int mode)
{
    mode = std::clamp(mode, 0, 2);
    if (mode == m_mode) return;
    m_mode = mode;
    clear();
    Q_EMIT modeChanged();
    Q_EMIT memoryChanged();
}

void Engine::setAngleUnit(int unit)
{
    unit = std::clamp(unit, 0, 2);
    if (unit == m_angleUnit) return;
    m_angleUnit = unit;
    Q_EMIT settingsChanged();
}

void Engine::setScientificNotation(bool on)
{
    if (on == m_scientific) return;
    m_scientific = on;
    Q_EMIT settingsChanged();
    Q_EMIT changed();
}

void Engine::setRadix(int radix)
{
    if (radix != 2 && radix != 8 && radix != 10 && radix != 16) return;
    if (radix == m_radix) return;
    if (m_typing && m_error.isEmpty()) {
        const Decimal v = entryValue();
        m_typing = false;
        m_current = v;
        m_currentText.clear();
    }
    m_radix = radix;
    Q_EMIT settingsChanged();
    Q_EMIT changed();
    Q_EMIT memoryChanged();
}

void Engine::setWordSize(int bits)
{
    if (bits != 8 && bits != 16 && bits != 32 && bits != 64) return;
    if (bits == m_wordSize) return;
    const Decimal v = entryValue();
    m_wordSize = bits;
    if (m_mode == Programmer && m_error.isEmpty()) {
        m_typing = false;
        m_current = wrap(v);
        for (auto &o : m_operands) o = wrap(o);
    }
    Q_EMIT settingsChanged();
    Q_EMIT changed();
    Q_EMIT memoryChanged();
}

void Engine::setShiftMode(int mode)
{
    mode = std::clamp(mode, 0, 2);
    if (mode == m_shiftMode) return;
    m_shiftMode = mode;
    Q_EMIT settingsChanged();
    Q_EMIT changed();
}

// ---- showing numbers ---------------------------------------------------------

Decimal Engine::wrap(const Decimal &v) const
{
    const quint64 mask = m_wordSize == 64 ? ~quint64(0) : (quint64(1) << m_wordSize) - 1;
    quint64 bits = v.toBits() & mask;
    if (m_wordSize < 64 && (bits >> (m_wordSize - 1)) & 1) bits |= ~mask;
    return Decimal::fromInt(qint64(bits));
}

QString Engine::radixDigits(const Decimal &v, int radix, bool grouped) const
{
    const quint64 mask = m_wordSize == 64 ? ~quint64(0) : (quint64(1) << m_wordSize) - 1;
    const quint64 bits = wrap(v).toBits() & mask;
    QString s;
    if (radix == 10) {
        qint64 n = 0;
        wrap(v).toInt64(&n);
        s = QString::number(n);
        if (grouped && !m_group.isNull()) {
            const int start = n < 0 ? 1 : 0;
            for (qsizetype i = s.size() - 3; i > start; i -= 3) s.insert(i, m_group);
        }
        return s;
    }
    s = QString::number(bits, radix).toUpper();
    if (grouped) {
        const int size = radix == 8 ? 3 : 4;
        for (qsizetype i = s.size() - size; i > 0; i -= size) s.insert(i, u' ');
    }
    return s;
}

QString Engine::radixText(int radix) const
{
    if (m_mode != Programmer || hasError()) return QString();
    return radixDigits(entryValue(), radix, true);
}

QString Engine::formatValue(const Decimal &v) const
{
    if (m_mode == Programmer) return radixDigits(v, m_radix, true);
    return v.format(digits(), m_point, m_group, m_scientific && m_mode == Scientific);
}

QString Engine::formatTyped() const
{
    if (m_mode == Programmer) return radixDigits(entryValue(), m_radix, true);
    QString t = m_typed;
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

QString Engine::display() const
{
    if (hasError()) return m_error;
    return m_typing ? formatTyped() : formatValue(m_current);
}

QString Engine::expression() const
{
    if (m_afterEquals) return m_doneExpression;
    QStringList tokens = m_tokens;
    if (!m_typing && !m_currentText.isEmpty() && m_error.isEmpty()) tokens << m_currentText;
    return joined(tokens);
}

QString Engine::value() const
{
    if (hasError()) return QString();
    return entryValue().toString();
}

QVariantList Engine::history() const
{
    QVariantList list;
    for (const Entry &e : m_history)
        list << QVariantMap{{u"expression"_s, e.expression}, {u"result"_s, e.result}, {u"programmer"_s, e.programmer}};
    return list;
}

QVariantList Engine::memory() const
{
    QVariantList list;
    for (const Decimal &d : m_memory) list << QVariantMap{{u"text"_s, formatValue(m_mode == Programmer ? wrap(d) : d)}};
    return list;
}

Decimal Engine::entryValue() const
{
    if (!m_typing) return m_current;
    if (m_mode == Programmer) {
        QString t = m_typed;
        const bool negative = t.startsWith(u'-');
        if (negative) t.remove(0, 1);
        if (t.isEmpty()) return Decimal();
        bool ok = false;
        const quint64 n = t.toULongLong(&ok, m_radix);
        Decimal d = Decimal::fromUInt(n);
        return wrap(negative ? -d : d);
    }
    return Decimal::parse(m_typed);
}

QString Engine::entryText() const
{
    if (!m_typing && !m_currentText.isEmpty()) return m_currentText;
    return formatValue(entryValue());
}

QString Engine::symbol(const QString &op) const
{
    static const QHash<QString, QString> symbols{
        {u"add"_s, u"+"_s}, {u"sub"_s, u"−"_s}, {u"mul"_s, u"×"_s}, {u"div"_s, u"÷"_s}, {u"mod"_s, u"mod"_s},
        {u"pow"_s, u"^"_s}, {u"root"_s, u"yroot"_s}, {u"logy"_s, u"log base"_s}, {u"exp"_s, u"e+"_s},
        {u"and"_s, u"AND"_s}, {u"or"_s, u"OR"_s}, {u"xor"_s, u"XOR"_s}, {u"nand"_s, u"NAND"_s}, {u"nor"_s, u"NOR"_s}};
    if (op == u"lsh"_s) return m_shiftMode == 2 ? u"RoL"_s : u"Lsh"_s;
    if (op == u"rsh"_s) return m_shiftMode == 2 ? u"RoR"_s : u"Rsh"_s;
    return symbols.value(op, op);
}

int Engine::precedence(const QString &op) const
{
    if (m_mode == Standard) return 1;
    static const QHash<QString, int> levels{
        {u"or"_s, 1}, {u"nor"_s, 1}, {u"xor"_s, 2}, {u"and"_s, 3}, {u"nand"_s, 3}, {u"lsh"_s, 4}, {u"rsh"_s, 4},
        {u"add"_s, 5}, {u"sub"_s, 5}, {u"mul"_s, 6}, {u"div"_s, 6}, {u"mod"_s, 6},
        {u"pow"_s, 7}, {u"root"_s, 7}, {u"logy"_s, 7}, {u"exp"_s, 8}};
    return levels.value(op, 0);
}

bool Engine::rightAssociative(const QString &op) const
{
    return m_mode != Standard && (op == u"pow"_s || op == u"root"_s);
}

// ---- errors ------------------------------------------------------------------

bool Engine::fail(Failure f)
{
    switch (f) {
    case Failure::DivideByZero: m_error = i18n("Cannot divide by zero"); break;
    case Failure::Undefined: m_error = i18n("Result is undefined"); break;
    case Failure::Invalid: m_error = i18n("Invalid input"); break;
    case Failure::Overflow: m_error = i18n("Overflow"); break;
    }
    m_typing = false;
    Q_EMIT changed();
    return false;
}

// too large is an error, too small is nothing
bool Engine::checked(Decimal *r)
{
    if (r->overflows()) return fail(Failure::Overflow);
    if (!r->isZero() && r->magnitude() < -Decimal::MaxExponent) *r = Decimal();
    if (m_mode == Programmer) *r = wrap(*r);
    return true;
}

// ---- arithmetic --------------------------------------------------------------

namespace
{
enum class Outcome { Ok, DivideByZero, Undefined, Invalid, Overflow };

Outcome powerOf(const Decimal &x, const Decimal &y, Decimal *r)
{
    qint64 n = 0;
    if (y.isInteger() && y.toInt64(&n) && std::llabs(n) <= 1000000) {
        return Decimal::power(x, n, r) ? Outcome::Ok : Outcome::DivideByZero;
    }
    if (x.isZero()) {
        *r = Decimal();
        return y.isNegative() ? Outcome::DivideByZero : Outcome::Ok;
    }
    if (x.isNegative()) return Outcome::Invalid;
    const long double t = log10Of(x) * y.toLongDouble();
    if (!std::isfinite(t) || t > Decimal::MaxExponent + 1) return t < 0 ? (*r = Decimal(), Outcome::Ok) : Outcome::Overflow;
    if (t < -Decimal::MaxExponent - 1) {
        *r = Decimal();
        return Outcome::Ok;
    }
    *r = tenTo(t);
    return Outcome::Ok;
}

// the y-th root of x; odd roots of negative numbers are negative
Outcome rootOf(const Decimal &x, const Decimal &y, Decimal *r)
{
    if (y.isZero()) return Outcome::Invalid;
    if (x.isZero()) {
        *r = Decimal();
        return y.isNegative() ? Outcome::DivideByZero : Outcome::Ok;
    }
    qint64 n = 0;
    const bool whole = y.isInteger() && y.toInt64(&n) && std::llabs(n) <= 1000000;
    if (x.isNegative() && !(whole && (n & 1))) return Outcome::Invalid;
    if (whole && n == 2) {
        *r = Decimal::sqrt(x);
        return Outcome::Ok;
    }
    const Decimal a = x.abs();
    *r = tenTo(log10Of(a) / y.toLongDouble());
    if (whole && n > 0) {
        // exact roots come out exact (∛27 = 3)
        for (int sig : {15, 17}) {
            const Decimal c = r->rounded(sig);
            Decimal p;
            if (Decimal::power(c, n, &p) && p == a) {
                *r = c;
                break;
            }
        }
    }
    if (x.isNegative()) *r = -*r;
    return Outcome::Ok;
}

Outcome logarithm(const Decimal &x, const Decimal &base, Decimal *r)
{
    if (x.isZero() || x.isNegative() || base.isZero() || base.isNegative() || base == Decimal::fromInt(1)) return Outcome::Invalid;
    const long double q = log10Of(x) / log10Of(base);
    const long double nearest = std::round(q);
    if (std::fabs(q - nearest) < 1e-12L && std::fabs(nearest) < 1e6) {
        Decimal p;
        if (Decimal::power(base, qint64(nearest), &p) && p == x) {
            *r = Decimal::fromInt(qint64(nearest));
            return Outcome::Ok;
        }
    }
    *r = Decimal::fromLongDouble(q, 17);
    return Outcome::Ok;
}

Outcome factorial(const Decimal &x, Decimal *r)
{
    if (!x.isInteger()) {
        const long double g = std::tgamma(x.toLongDouble() + 1);
        if (std::isfinite(g)) {
            *r = Decimal::fromLongDouble(g, 17);
            return Outcome::Ok;
        }
        // beyond the range of long double, but not of Decimal: through the logarithm
        const long double l10 = std::lgamma(x.toLongDouble() + 1) / std::log(10.0L);
        if (!std::isfinite(l10) || l10 > Decimal::MaxExponent) return Outcome::Overflow;
        *r = tenTo(l10);
        return Outcome::Ok;
    }
    if (x.isNegative()) return Outcome::Invalid;
    qint64 n = 0;
    if (!x.toInt64(&n) || n > 3300) return Outcome::Overflow;
    Decimal p = Decimal::fromInt(1);
    for (qint64 i = 2; i <= n; ++i) p = p * Decimal::fromInt(i);
    *r = p;
    return Outcome::Ok;
}
}

bool Engine::calculate(const QString &op, const Decimal &a, const Decimal &b, Decimal *r)
{
    if (m_mode == Programmer) {
        const quint64 mask = m_wordSize == 64 ? ~quint64(0) : (quint64(1) << m_wordSize) - 1;
        const quint64 ua = a.toBits(), ub = b.toBits();
        const qint64 sa = qint64(ua), sb = qint64(ub);
        quint64 v = 0;
        if (op == u"add"_s) v = ua + ub;
        else if (op == u"sub"_s) v = ua - ub;
        else if (op == u"mul"_s) v = ua * ub;
        else if (op == u"div"_s || op == u"mod"_s) {
            if (sb == 0) return fail(sa == 0 || op == u"mod"_s ? Failure::Undefined : Failure::DivideByZero);
            if (sa == std::numeric_limits<qint64>::min() && sb == -1) v = op == u"div"_s ? ua : 0;
            else v = quint64(op == u"div"_s ? sa / sb : sa % sb);
        } else if (op == u"and"_s) v = ua & ub;
        else if (op == u"or"_s) v = ua | ub;
        else if (op == u"xor"_s) v = ua ^ ub;
        else if (op == u"nand"_s) v = ~(ua & ub);
        else if (op == u"nor"_s) v = ~(ua | ub);
        else if (op == u"lsh"_s || op == u"rsh"_s) {
            if (sb < 0) return fail(Failure::Invalid);
            const quint64 n = quint64(sb);
            const quint64 bits = ua & mask;
            if (m_shiftMode == 2) {
                const unsigned k = unsigned(n % unsigned(m_wordSize));
                if (k == 0) v = bits;
                else if (op == u"lsh"_s) v = (bits << k | bits >> (m_wordSize - k)) & mask;
                else v = (bits >> k | bits << (m_wordSize - k)) & mask;
            } else if (op == u"lsh"_s) {
                v = n >= quint64(m_wordSize) ? 0 : bits << n;
            } else if (m_shiftMode == 1) {
                v = n >= quint64(m_wordSize) ? 0 : bits >> n;
            } else {
                v = quint64(sa >> std::min<quint64>(n, 63));
            }
        } else {
            return fail(Failure::Invalid);
        }
        *r = wrap(Decimal::fromInt(qint64(v)));
        return true;
    }

    Outcome o = Outcome::Ok;
    if (op == u"add"_s) *r = a + b;
    else if (op == u"sub"_s) *r = a - b;
    else if (op == u"mul"_s) *r = a * b;
    else if (op == u"div"_s) {
        if (b.isZero()) return fail(a.isZero() ? Failure::Undefined : Failure::DivideByZero);
        *r = a / b;
    } else if (op == u"mod"_s) {
        if (b.isZero()) return fail(Failure::Undefined);
        *r = Decimal::remainder(a, b);
    } else if (op == u"pow"_s) {
        if (a.isZero() && b.isZero()) return fail(Failure::Undefined);
        o = powerOf(a, b, r);
    } else if (op == u"root"_s) o = rootOf(a, b, r);
    else if (op == u"logy"_s) o = logarithm(a, b, r);
    else if (op == u"exp"_s) {
        qint64 n = 0;
        if (!b.truncated().toInt64(&n) || std::llabs(n) > 100000) return fail(Failure::Overflow);
        Decimal p;
        Decimal::power(Decimal::fromInt(10), n, &p);
        *r = a * p;
    } else {
        return fail(Failure::Invalid);
    }
    switch (o) {
    case Outcome::Ok: break;
    case Outcome::DivideByZero: return fail(Failure::DivideByZero);
    case Outcome::Undefined: return fail(Failure::Undefined);
    case Outcome::Invalid: return fail(Failure::Invalid);
    case Outcome::Overflow: return fail(Failure::Overflow);
    }
    return checked(r);
}

bool Engine::trig(const QString &fn, const Decimal &v, Decimal *r)
{
    const bool inverse = fn.startsWith(u'a');
    const bool hyperbolic = fn.endsWith(u'h');
    const QString base = QString(fn).remove(0, inverse ? 1 : 0).left(3);
    long double result = 0;

    if (hyperbolic) {
        const long double x = v.toLongDouble();
        if (!inverse) {
            const long double s = std::sinh(x), c = std::cosh(x);
            if (!std::isfinite(s) || !std::isfinite(c)) return fail(Failure::Overflow);
            if (base == u"sin"_s) result = s;
            else if (base == u"cos"_s) result = c;
            else if (base == u"tan"_s) result = std::tanh(x);
            else if (base == u"sec"_s) result = 1 / c;
            else if (base == u"csc"_s) {
                if (x == 0) return fail(Failure::Invalid);
                result = 1 / s;
            } else {
                if (x == 0) return fail(Failure::Invalid);
                result = 1 / std::tanh(x);
            }
        } else {
            if (base == u"sin"_s) result = std::asinh(x);
            else if (base == u"cos"_s) {
                if (x < 1) return fail(Failure::Invalid);
                result = std::acosh(x);
            } else if (base == u"tan"_s) {
                if (std::fabs(x) >= 1) return fail(Failure::Invalid);
                result = std::atanh(x);
            } else if (base == u"sec"_s) {
                if (x <= 0 || x > 1) return fail(Failure::Invalid);
                result = std::acosh(1 / x);
            } else if (base == u"csc"_s) {
                if (x == 0) return fail(Failure::Invalid);
                result = std::asinh(1 / x);
            } else {
                if (std::fabs(x) <= 1) return fail(Failure::Invalid);
                result = std::atanh(1 / x);
            }
        }
        *r = Decimal::fromLongDouble(result, 17);
        return checked(r);
    }

    if (!inverse) {
        long double s = 0, c = 0;
        bool exact = false;
        if (m_angleUnit != 1) {
            // degrees and gradians: whole quarters are exact (sin 180° = 0)
            const Decimal full = Decimal::fromInt(m_angleUnit == 0 ? 360 : 400);
            Decimal a = Decimal::remainder(v, full);
            if (a.isNegative()) a = a + full;
            const Decimal quarter = Decimal::fromInt(m_angleUnit == 0 ? 90 : 100);
            if (Decimal::remainder(a, quarter).isZero()) {
                qint64 k = 0;
                (a / quarter).toInt64(&k);
                static const int sines[] = {0, 1, 0, -1}, cosines[] = {1, 0, -1, 0};
                s = sines[k & 3];
                c = cosines[k & 3];
                exact = true;
            } else {
                const long double x = a.toLongDouble() * Pi / (m_angleUnit == 0 ? 180 : 200);
                s = std::sin(x);
                c = std::cos(x);
            }
        } else {
            const long double x = std::fmod(v.toLongDouble(), 2 * Pi);
            s = std::sin(x);
            c = std::cos(x);
        }
        if (!exact) {
            if (std::fabs(s) < 1e-18L) s = 0;
            if (std::fabs(c) < 1e-18L) c = 0;
        }
        if (base == u"sin"_s) result = s;
        else if (base == u"cos"_s) result = c;
        else if (base == u"tan"_s || base == u"sec"_s) {
            if (c == 0) return fail(Failure::Invalid);
            result = base == u"tan"_s ? s / c : 1 / c;
        } else {
            if (s == 0) return fail(Failure::Invalid);
            result = base == u"csc"_s ? 1 / s : c / s;
        }
    } else {
        long double x = v.toLongDouble();
        if (base == u"sin"_s || base == u"cos"_s) {
            if (std::fabs(x) > 1) return fail(Failure::Invalid);
            result = base == u"sin"_s ? std::asin(x) : std::acos(x);
        } else if (base == u"tan"_s) {
            result = std::atan(x);
        } else if (base == u"sec"_s || base == u"csc"_s) {
            if (std::fabs(x) < 1) return fail(Failure::Invalid);
            result = base == u"sec"_s ? std::acos(1 / x) : std::asin(1 / x);
        } else {
            result = x == 0 ? Pi / 2 : std::atan(1 / x);
            if (x < 0) result += Pi;   // acot: 0 … π
        }
        if (m_angleUnit == 0) result = result * 180 / Pi;
        else if (m_angleUnit == 2) result = result * 200 / Pi;
    }
    *r = Decimal::fromLongDouble(result, 17);
    return checked(r);
}

bool Engine::function(const QString &fn, const Decimal &v, Decimal *r)
{
    if (m_mode == Programmer) {
        if (fn == u"not"_s) *r = wrap(Decimal::fromInt(qint64(~v.toBits())));
        else return false;
        return true;
    }
    Outcome o = Outcome::Ok;
    if (fn == u"sqr"_s) *r = v * v;
    else if (fn == u"cube"_s) *r = v * v * v;
    else if (fn == u"sqrt"_s) {
        if (v.isNegative()) return fail(Failure::Invalid);
        *r = Decimal::sqrt(v);
    } else if (fn == u"cbrt"_s) o = rootOf(v, Decimal::fromInt(3), r);
    else if (fn == u"inv"_s) {
        if (v.isZero()) return fail(Failure::DivideByZero);
        *r = Decimal::fromInt(1) / v;
    } else if (fn == u"abs"_s) *r = v.abs();
    else if (fn == u"fact"_s) o = factorial(v, r);
    else if (fn == u"pow10"_s) o = powerOf(Decimal::fromInt(10), v, r);
    else if (fn == u"pow2"_s) o = powerOf(Decimal::fromInt(2), v, r);
    else if (fn == u"exp"_s) {
        qint64 n = 0;
        if (v.isInteger() && v.toInt64(&n) && std::llabs(n) <= 100000) {
            Decimal::power(Decimal::e(), n, r);
        } else {
            const long double t = v.toLongDouble() * Log10E;
            if (t > Decimal::MaxExponent + 1) return fail(Failure::Overflow);
            *r = t < -Decimal::MaxExponent - 1 ? Decimal() : tenTo(t);
        }
    } else if (fn == u"log"_s || fn == u"ln"_s) {
        if (v.isZero() || v.isNegative()) return fail(Failure::Invalid);
        if (fn == u"log"_s) o = logarithm(v, Decimal::fromInt(10), r);
        else if (v == Decimal::fromInt(1)) *r = Decimal();
        else *r = Decimal::fromLongDouble(log10Of(v) * Ln10, 17);
    } else if (fn == u"floor"_s) *r = v.floor();
    else if (fn == u"ceil"_s) *r = v.ceil();
    else if (fn == u"not"_s) return false;
    else return trig(fn, v, r);
    switch (o) {
    case Outcome::Ok: break;
    case Outcome::DivideByZero: return fail(Failure::DivideByZero);
    case Outcome::Undefined: return fail(Failure::Undefined);
    case Outcome::Invalid: return fail(Failure::Invalid);
    case Outcome::Overflow: return fail(Failure::Overflow);
    }
    return checked(r);
}

bool Engine::reduceTop()
{
    const QString op = m_ops.takeLast();
    const Decimal b = m_operands.back();
    m_operands.pop_back();
    const Decimal a = m_operands.back();
    m_operands.pop_back();
    Decimal r;
    if (!calculate(op, a, b, &r)) return false;
    m_operands.push_back(r);
    return true;
}

// ---- the buttons --------------------------------------------------------------

void Engine::startFresh()
{
    m_operands.clear();
    m_ops.clear();
    m_tokens.clear();
    m_bracketStart.clear();
    m_afterEquals = false;
    m_doneExpression.clear();
    m_haveEntry = false;
    m_typing = false;
    m_typed.clear();
    m_currentText.clear();
    m_error.clear();
}

void Engine::setCurrent(const Decimal &v, const QString &text)
{
    m_current = m_mode == Programmer ? wrap(v) : v;
    m_currentText = text;
    m_typing = false;
    m_haveEntry = true;
}

void Engine::clear()
{
    startFresh();
    m_current = Decimal();
    m_lastOp.clear();
    Q_EMIT changed();
}

void Engine::clearEntry()
{
    if (hasError() || m_afterEquals) return clear();
    m_typing = false;
    m_typed.clear();
    m_current = Decimal();
    m_currentText.clear();
    m_haveEntry = true;
    Q_EMIT changed();
}

void Engine::backspace()
{
    if (hasError()) return clear();
    if (m_afterEquals) {
        m_doneExpression.clear();
        Q_EMIT changed();
        return;
    }
    if (!m_typing) return;
    m_typed.chop(1);
    if (m_typed == u"-"_s || m_typed == u"-0"_s) m_typed.clear();
    Q_EMIT changed();
}

bool Engine::digitAllowed(int d) const
{
    return d >= 0 && d < (m_mode == Programmer ? m_radix : 10);
}

void Engine::digit(int d)
{
    if (!digitAllowed(d)) return;
    if (hasError()) clear();
    if (m_afterEquals) {
        startFresh();
        m_current = Decimal();
    }
    if (!m_typing) {
        m_typed.clear();
        m_typing = true;
        m_currentText.clear();
    }
    const QChar c = QString::number(d, 16).toUpper().at(0);
    const bool negative = m_typed.startsWith(u'-');
    QString body = negative ? m_typed.mid(1) : m_typed;
    if (body == u"0"_s) body.clear();
    if (body.isEmpty() && d == 0) {
        m_typed = negative ? u"-0"_s : u"0"_s;
        m_haveEntry = true;
        Q_EMIT changed();
        return;
    }
    const QString next = (negative ? u"-"_s : QString()) + body + c;
    if (m_mode == Programmer) {
        bool ok = false;
        const quint64 n = (body + c).toULongLong(&ok, m_radix);
        const quint64 mask = m_wordSize == 64 ? ~quint64(0) : (quint64(1) << m_wordSize) - 1;
        const quint64 signedMax = mask >> 1;
        if (!ok) return;
        if (m_radix == 10 ? n > signedMax + (negative ? 1 : 0) : n > mask) return;
    } else {
        int count = 0;
        for (QChar ch : body) count += ch.isDigit();
        if (body.startsWith(u"0."_s)) --count;
        if (count >= digits()) return;
    }
    m_typed = next;
    m_haveEntry = true;
    Q_EMIT changed();
}

void Engine::point()
{
    if (m_mode == Programmer) return;
    if (hasError()) clear();
    if (m_afterEquals) {
        startFresh();
        m_current = Decimal();
    }
    if (!m_typing) {
        m_typed = u"0."_s;
        m_typing = true;
        m_currentText.clear();
    } else if (!m_typed.contains(u'.')) {
        if (m_typed.isEmpty() || m_typed == u"-"_s) m_typed += u'0';
        m_typed += u'.';
    }
    m_haveEntry = true;
    Q_EMIT changed();
}

void Engine::binary(const QString &op)
{
    if (hasError()) return;
    if (isBitwise(op) != (m_mode == Programmer) && !(m_mode == Programmer && QStringList{u"add"_s, u"sub"_s, u"mul"_s, u"div"_s, u"mod"_s}.contains(op))) return;
    if (m_mode == Standard && !QStringList{u"add"_s, u"sub"_s, u"mul"_s, u"div"_s}.contains(op)) return;
    if (m_afterEquals) {
        const Decimal v = m_current;
        startFresh();
        m_current = v;
        m_haveEntry = true;
    }
    if (op == u"sub"_s && !m_haveEntry && !m_ops.isEmpty() && m_ops.last() == u"("_s) {
        // a minus right after an opening bracket is a sign
        startNegative();
        return;
    }
    const bool replace = !m_haveEntry && !m_ops.isEmpty() && m_ops.last() != u"("_s;
    if (replace) {
        // another operator instead of the last one: the operand before it
        // is reduced as if the new operator had been typed
        m_ops.removeLast();
        m_tokens.removeLast();
    } else {
        m_operands.push_back(entryValue());
        m_tokens << entryText();
    }
    while (!m_ops.isEmpty() && m_ops.last() != u"("_s
           && (precedence(m_ops.last()) > precedence(op) || (precedence(m_ops.last()) == precedence(op) && !rightAssociative(op)))) {
        if (!reduceTop()) return;
    }
    m_ops << op;
    m_tokens << symbol(op);
    m_current = m_operands.back();
    m_currentText.clear();
    m_typing = false;
    m_haveEntry = false;
    Q_EMIT changed();
}

// a minus that is the sign of the next number, not an operator
void Engine::startNegative()
{
    m_typed = u"-"_s;
    m_typing = true;
    m_currentText.clear();
    m_haveEntry = true;
    Q_EMIT changed();
}

void Engine::unary(const QString &fn)
{
    if (hasError()) return;
    if (fn == u"negate"_s) return negate();
    if (m_mode == Programmer && fn != u"not"_s) return;
    if (m_mode != Programmer && fn == u"not"_s) return;
    Decimal v = entryValue();
    QString text = entryText();
    if (m_afterEquals) {
        v = m_current;
        text = formatValue(v);
        startFresh();
    }
    Decimal r;
    if (!function(fn, v, &r)) return;
    QString label;
    static const QHash<QString, QString> labels{
        {u"sqr"_s, u"sqr(%1)"_s}, {u"cube"_s, u"cube(%1)"_s}, {u"sqrt"_s, u"√(%1)"_s}, {u"cbrt"_s, u"cuberoot(%1)"_s},
        {u"inv"_s, u"1/(%1)"_s}, {u"abs"_s, u"abs(%1)"_s}, {u"fact"_s, u"fact(%1)"_s}, {u"pow10"_s, u"10^(%1)"_s},
        {u"pow2"_s, u"2^(%1)"_s}, {u"exp"_s, u"e^(%1)"_s}, {u"log"_s, u"log(%1)"_s}, {u"ln"_s, u"ln(%1)"_s},
        {u"floor"_s, u"floor(%1)"_s}, {u"ceil"_s, u"ceil(%1)"_s}, {u"not"_s, u"NOT(%1)"_s}};
    if (labels.contains(fn)) {
        label = labels.value(fn).arg(text);
    } else {
        // trigonometry: the angle's unit beside a plain angle
        const bool angle = !fn.startsWith(u'a') && !fn.contains(u'h');
        const QString unit = !angle ? QString() : m_angleUnit == 0 ? u"°"_s : m_angleUnit == 2 ? u"ᵍ"_s : QString();
        QString name = fn;
        if (fn.startsWith(u'a')) name = fn.mid(1) + u"⁻¹"_s;
        label = name + u'(' + text + unit + u')';
    }
    setCurrent(r, label);
    Q_EMIT changed();
}

void Engine::negate()
{
    if (hasError()) return;
    if (m_typing) {
        if (m_typed.isEmpty() || m_typed == u"0"_s) return;
        if (m_mode == Programmer) {
            // two's complement in the word: a number of its own
            setCurrent(-entryValue());
        } else if (m_typed.startsWith(u'-')) {
            m_typed.remove(0, 1);
        } else {
            m_typed.prepend(u'-');
        }
        Q_EMIT changed();
        return;
    }
    Decimal v = entryValue();
    QString text = entryText();
    if (m_afterEquals) {
        v = m_current;
        text = formatValue(v);
        startFresh();
    }
    if (m_haveEntry && m_currentText.isEmpty()) setCurrent(-v);
    else setCurrent(-v, u"negate(%1)"_s.arg(text));
    Q_EMIT changed();
}

void Engine::percent()
{
    if (hasError() || m_mode != Standard) return;
    if (m_afterEquals) {
        const Decimal v = m_current;
        startFresh();
        m_current = v;
    }
    const Decimal v = entryValue();
    const Decimal hundred = Decimal::fromInt(100);
    Decimal r;
    // a + b % is b percent of a; a × b % is b hundredths
    if (!m_ops.isEmpty() && (m_ops.last() == u"add"_s || m_ops.last() == u"sub"_s) && !m_operands.empty()) r = m_operands.back() * v / hundred;
    else r = v / hundred;
    setCurrent(r, formatValue(r));
    Q_EMIT changed();
}

void Engine::constant(const QString &name)
{
    if (m_mode == Programmer) return;
    if (hasError()) clear();
    if (m_afterEquals) startFresh();
    if (name == u"pi"_s) setCurrent(Decimal::pi(), u"π"_s);
    else if (name == u"e"_s) setCurrent(Decimal::e(), u"e"_s);
    else if (name == u"rand"_s) {
        QString text = u"0."_s;
        for (int i = 0; i < digits(); ++i) text += QChar(u'0' + QRandomGenerator::global()->bounded(10));
        setCurrent(Decimal::parse(text));
    } else {
        return;
    }
    Q_EMIT changed();
}

void Engine::openBracket()
{
    if (hasError() || m_mode == Standard) return;
    if (m_bracketStart.size() >= 25) return;
    if (m_afterEquals) {
        startFresh();
        m_current = Decimal();
    }
    // "2 (" is "2 × ("
    if (m_haveEntry) {
        binary(u"mul"_s);
        if (hasError()) return;
    }
    m_bracketStart.push_back(int(m_tokens.size()));
    m_tokens << u"("_s;
    m_ops << u"("_s;
    m_typing = false;
    m_currentText.clear();
    m_haveEntry = false;
    Q_EMIT changed();
}

void Engine::closeBracket()
{
    if (hasError() || m_bracketStart.empty()) return;
    m_operands.push_back(entryValue());
    m_tokens << entryText();
    while (m_ops.last() != u"("_s) {
        if (!reduceTop()) return;
    }
    m_ops.removeLast();
    const int start = m_bracketStart.back();
    m_bracketStart.pop_back();
    const QString text = joined(m_tokens.mid(start) << u")"_s);
    m_tokens = m_tokens.mid(0, start);
    const Decimal r = m_operands.back();
    m_operands.pop_back();
    setCurrent(r, text);
    Q_EMIT changed();
}

void Engine::equals()
{
    if (hasError()) return;
    Decimal result;
    QString expression;
    if (m_afterEquals) {
        // again: the last operation once more
        if (m_lastOp.isEmpty()) return;
        const Decimal a = m_current;
        if (!calculate(m_lastOp, a, m_lastOperand, &result)) return;
        expression = formatValue(a) + u' ' + symbol(m_lastOp) + u' ' + formatValue(m_lastOperand) + u" ="_s;
    } else if (m_ops.isEmpty()) {
        result = entryValue();
        const bool calculated = !m_typing && !m_currentText.isEmpty();
        expression = entryText() + u" ="_s;
        m_lastOp.clear();
        if (!calculated) {
            startFresh();
            m_current = result;
            m_afterEquals = true;
            m_doneExpression = expression;
            Q_EMIT changed();
            return;
        }
    } else {
        Decimal v = entryValue();
        QString text = entryText();
        if (!m_haveEntry && m_ops.last() != u"("_s) {
            v = m_current;   // "2 + =" is 2 + 2
            text = formatValue(v);
        }
        m_lastOp = m_ops.last() == u"("_s ? QString() : m_ops.last();
        m_lastOperand = v;
        m_operands.push_back(v);
        m_tokens << text;
        for (size_t i = 0; i < m_bracketStart.size(); ++i) m_tokens << u")"_s;
        while (!m_ops.isEmpty()) {
            if (m_ops.last() == u"("_s) {
                m_ops.removeLast();
                continue;
            }
            if (!reduceTop()) return;
        }
        result = m_operands.back();
        expression = joined(m_tokens) + u" ="_s;
    }
    startFresh();
    m_current = result;
    m_afterEquals = true;
    m_doneExpression = expression;
    m_history.prepend({expression, formatValue(result), result, m_mode == Programmer});
    if (m_history.size() > 200) m_history.removeLast();
    Q_EMIT changed();
    Q_EMIT historyChanged();
}

// ---- memory and history ------------------------------------------------------

void Engine::memoryStore()
{
    if (hasError()) return;
    const Decimal v = entryValue();
    m_memory.prepend(v);
    m_current = v;
    m_typing = false;
    Q_EMIT memoryChanged();
    Q_EMIT changed();
}

void Engine::memoryRecall(int index)
{
    if (index < 0 || index >= m_memory.size()) return;
    if (hasError() || m_afterEquals) startFresh();
    setCurrent(m_mode == Programmer ? m_memory.at(index).truncated() : m_memory.at(index));
    Q_EMIT changed();
}

void Engine::memoryAdd(int index)
{
    if (hasError()) return;
    const Decimal v = entryValue();
    if (m_memory.isEmpty()) m_memory.prepend(v);
    else if (index >= 0 && index < m_memory.size()) m_memory[index] = m_memory.at(index) + v;
    m_current = v;
    m_typing = false;
    Q_EMIT memoryChanged();
    Q_EMIT changed();
}

void Engine::memorySubtract(int index)
{
    if (hasError()) return;
    const Decimal v = entryValue();
    if (m_memory.isEmpty()) m_memory.prepend(-v);
    else if (index >= 0 && index < m_memory.size()) m_memory[index] = m_memory.at(index) - v;
    m_current = v;
    m_typing = false;
    Q_EMIT memoryChanged();
    Q_EMIT changed();
}

void Engine::memoryClear(int index)
{
    if (index < 0) m_memory.clear();
    else if (index < m_memory.size()) m_memory.removeAt(index);
    Q_EMIT memoryChanged();
}

void Engine::recallHistory(int index)
{
    if (index < 0 || index >= m_history.size()) return;
    const Entry e = m_history.at(index);
    startFresh();
    m_current = m_mode == Programmer ? wrap(e.value.truncated()) : e.value;
    m_afterEquals = true;
    m_doneExpression = e.expression;
    m_lastOp.clear();
    Q_EMIT changed();
}

void Engine::clearHistory()
{
    m_history.clear();
    Q_EMIT historyChanged();
}

// ---- clipboard and keys ------------------------------------------------------

QString Engine::copyText() const
{
    if (hasError()) return QString();
    if (m_mode == Programmer) return radixDigits(entryValue(), m_radix, false);
    if (m_typing && !m_typed.isEmpty()) return QString(m_typed).replace(u'.', m_point);
    return m_current.format(digits(), m_point, QChar(), m_scientific && m_mode == Scientific);
}

void Engine::copyToClipboard() const
{
    auto *gui = qobject_cast<QGuiApplication *>(QCoreApplication::instance());
    if (gui && !hasError()) gui->clipboard()->setText(copyText());
}

bool Engine::pasteFromClipboard()
{
    auto *gui = qobject_cast<QGuiApplication *>(QCoreApplication::instance());
    if (!gui) return false;
    const QString text = gui->clipboard()->text();
    if (paste(text)) return true;
    // something that is no number or expression: say so
    if (!text.trimmed().isEmpty()) fail(Failure::Invalid);
    return false;
}

QString Engine::normalizeNumber(QString t) const
{
    return normalizedNumber(t, m_point, m_group);
}

bool Engine::paste(const QString &text)
{
    QString t = text.trimmed();
    t.replace(u'−', u'-').replace(u'×', u'*').replace(u'÷', u'/');
    if (t.isEmpty()) return false;
    if (m_mode == Programmer) {
        t.remove(QRegularExpression(u"\\s"_s));
        if (m_radix == 16 && t.startsWith(u"0x"_s, Qt::CaseInsensitive)) t = t.mid(2);
        if (m_radix == 2 && t.startsWith(u"0b"_s, Qt::CaseInsensitive)) t = t.mid(2);
        static const QString ops = u"+-*/&|^~()%<>="_s;
        for (QChar c : std::as_const(t)) {
            const int d = QString(c).toInt(nullptr, 16);
            const bool isDigit = c.isLetterOrNumber() && c.unicode() < 128 && (c.isDigit() || QStringView(u"abcdefABCDEF").contains(c));
            if (!(isDigit ? digitAllowed(d) : ops.contains(c))) return false;
        }
        if (hasError() || m_afterEquals) clear();
        m_typing = false;   // a new number, not more digits of this one
        typeExpression(t, u"+-*/&|^<>(%"_s);
        return true;
    }
    const QString number = normalizeNumber(t);
    if (!number.isEmpty()) {
        if (hasError() || m_afterEquals) clear();
        if (number.contains(u'e', Qt::CaseInsensitive)) {
            Decimal v = Decimal::parse(number);
            if (!checked(&v)) return true;
            setCurrent(v.rounded(digits()));
        } else {
            int count = 0;
            for (QChar c : number) count += c.isDigit();
            if (count > digits()) {
                setCurrent(Decimal::parse(number).rounded(digits()));
            } else {
                m_typed = number.startsWith(u'.') ? u'0' + number : number.startsWith(u"-."_s) ? u"-0"_s + number.mid(1) : number;
                m_typing = true;
                m_currentText.clear();
                m_haveEntry = true;
            }
        }
        Q_EMIT changed();
        return true;
    }
    // a simple expression, typed key by key
    t.remove(QRegularExpression(u"\\s"_s));
    static const QString allowed = u"0123456789.,+-*/^()%="_s;
    for (QChar c : std::as_const(t))
        if (!allowed.contains(c)) return false;
    // every number on its own: "1,234.5" is one number, not two points
    QString expr;
    static const QRegularExpression numberRun(u"[0-9.,]+"_s);
    qsizetype at = 0;
    for (auto it = numberRun.globalMatch(t); it.hasNext();) {
        const QRegularExpressionMatch m = it.next();
        const QString n = normalizeNumber(m.captured());
        if (n.isEmpty()) return false;
        expr += t.mid(at, m.capturedStart() - at) + n;
        at = m.capturedEnd();
    }
    expr += t.mid(at);
    if (hasError() || m_afterEquals) clear();
    m_typing = false;
    typeExpression(expr, u"+-*/^(%"_s);
    return true;
}

// pasted text as keys; a minus after one of "signs" is the sign of a number
void Engine::typeExpression(const QString &text, const QString &signs)
{
    QChar prev;
    for (QChar c : text) {
        if (c == u'-' && !prev.isNull() && signs.contains(prev)) startNegative();
        else typedChar(c);
        prev = c;
    }
}

bool Engine::typedChar(QChar c)
{
    const bool programmer = m_mode == Programmer;
    const bool scientific = m_mode == Scientific;
    if (c.isDigit() && c.unicode() < 128) {
        const int d = c.unicode() - '0';
        if (!digitAllowed(d)) return false;
        digit(d);
        return true;
    }
    const QChar lower = c.toLower();
    if (programmer && m_radix == 16 && lower >= u'a' && lower <= u'f') {
        digit(10 + lower.unicode() - 'a');
        return true;
    }
    switch (c.unicode()) {
    case '.':
    case ',':
        if (programmer) return false;
        point();
        return true;
    case '+': binary(u"add"_s); return true;
    case '-': binary(u"sub"_s); return true;
    case '*': case 0xd7: binary(u"mul"_s); return true;
    case '/': case 0xf7: binary(u"div"_s); return true;
    case '=': equals(); return true;
    case '(':
        if (m_mode == Standard) return false;
        openBracket();
        return true;
    case ')':
        if (m_mode == Standard) return false;
        closeBracket();
        return true;
    case '%':
        if (m_mode == Standard) percent();
        else binary(u"mod"_s);
        return true;
    case '^':
        if (programmer) binary(u"xor"_s);
        else if (scientific) binary(u"pow"_s);
        else return false;
        return true;
    }
    if (programmer) {
        switch (c.unicode()) {
        case '&': binary(u"and"_s); return true;
        case '|': binary(u"or"_s); return true;
        case '~': unary(u"not"_s); return true;
        case '<': binary(u"lsh"_s); return true;
        case '>': binary(u"rsh"_s); return true;
        }
        return false;
    }
    switch (c.unicode()) {
    case 'r': unary(u"inv"_s); return true;
    case '@': unary(u"sqrt"_s); return true;
    case 'q': unary(u"sqr"_s); return true;
    }
    if (!scientific) return false;
    switch (c.unicode()) {
    case '#': unary(u"cube"_s); return true;
    case '!': unary(u"fact"_s); return true;
    case 'p': constant(u"pi"_s); return true;
    case 'e': constant(u"e"_s); return true;
    case 's': unary(u"sin"_s); return true;
    case 'o': unary(u"cos"_s); return true;
    case 't': unary(u"tan"_s); return true;
    case 'n': unary(u"ln"_s); return true;
    case 'l': unary(u"log"_s); return true;
    case 'y': binary(u"pow"_s); return true;
    case 'x': binary(u"exp"_s); return true;
    case 'v': setScientificNotation(!m_scientific); return true;
    }
    return false;
}

bool Engine::key(int key, int modifiers, const QString &text)
{
    if (modifiers & (Qt::AltModifier | Qt::MetaModifier)) return false;
    if (modifiers & Qt::ControlModifier) {
        switch (key) {
        case Qt::Key_M: if (modifiers & Qt::ShiftModifier) memorySubtract(); else memoryStore(); return true;
        case Qt::Key_P: memoryAdd(); return true;
        case Qt::Key_R: memoryRecall(); return true;
        case Qt::Key_L: memoryClear(); return true;
        case Qt::Key_C: copyToClipboard(); return true;
        case Qt::Key_V: pasteFromClipboard(); return true;
        }
        return false;
    }
    switch (key) {
    case Qt::Key_Return:
    case Qt::Key_Enter: equals(); return true;
    case Qt::Key_Escape: clear(); return true;
    case Qt::Key_Delete: clearEntry(); return true;
    case Qt::Key_Backspace: backspace(); return true;
    case Qt::Key_F9: negate(); return true;
    }
    if (m_mode == Scientific && key >= Qt::Key_F3 && key <= Qt::Key_F5) {
        setAngleUnit(key - Qt::Key_F3);
        return true;
    }
    if (m_mode == Programmer && key >= Qt::Key_F5 && key <= Qt::Key_F8) {
        static const int radixes[] = {16, 10, 8, 2};
        setRadix(radixes[key - Qt::Key_F5]);
        return true;
    }
    return text.size() == 1 && typedChar(text.at(0));
}
