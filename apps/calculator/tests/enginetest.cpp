/*
    The calculation engine without a window: decimal arithmetic, the
    three calculator modes with their keys, memory, history, pasting,
    the converters and the date calculation.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "decimal.h"
#include "engine.h"
#include "units.h"

#include <KLocalizedString>

#include <QTest>

using namespace Qt::StringLiterals;

class EngineTest : public QObject
{
    Q_OBJECT

    // keys as typed; {name} for the other keys
    static void type(Engine &e, const QString &keys)
    {
        for (qsizetype i = 0; i < keys.size(); ++i) {
            if (keys.at(i) == u'{') {
                const qsizetype end = keys.indexOf(u'}', i);
                const QString name = keys.mid(i + 1, end - i - 1);
                i = end;
                if (name == u"esc"_s) e.key(Qt::Key_Escape, 0, {});
                else if (name == u"bs"_s) e.key(Qt::Key_Backspace, 0, {});
                else if (name == u"del"_s) e.key(Qt::Key_Delete, 0, {});
                else if (name == u"enter"_s) e.key(Qt::Key_Return, 0, {});
                else if (name == u"neg"_s) e.key(Qt::Key_F9, 0, {});
                else if (name == u"ctrl+shift+m"_s) e.key(Qt::Key_M, Qt::ControlModifier | Qt::ShiftModifier, {});
                else if (name.startsWith(u"ctrl+"_s)) e.key(Qt::Key_A + name.at(5).unicode() - 'a', Qt::ControlModifier, {});
                else if (name.startsWith(u"fn:"_s)) e.unary(name.mid(3));
                else if (name.startsWith(u"op:"_s)) e.binary(name.mid(3));
                else QFAIL(qPrintable(u"unknown key "_s + name));
                continue;
            }
            QVERIFY2(e.key(0, 0, keys.at(i)), qPrintable(u"key not taken: "_s + keys.at(i)));
        }
    }
    static Engine *make(int mode)
    {
        auto *e = new Engine;
        e->setSeparators(u'.', u',');
        e->setMode(mode);
        return e;
    }
    static QString calc(int mode, const QString &keys)
    {
        std::unique_ptr<Engine> e(make(mode));
        type(*e, keys);
        return e->display();
    }

private Q_SLOTS:
    void initTestCase()
    {
        KLocalizedString::setApplicationDomain("rebreeze-calculator");
    }

    // ---- Decimal ----
    void exactDecimals()
    {
        const auto d = [](const char *s) { return Decimal::parse(QString::fromLatin1(s)); };
        QCOMPARE((d("0.1") + d("0.2")).toString(), u"0.3"_s);
        QCOMPARE((d("1.1") * d("1.1")).toString(), u"1.21"_s);
        QCOMPARE((d("1") - d("0.9")).toString(), u"0.1"_s);
        QCOMPARE((d("1") / d("8")).toString(), u"0.125"_s);
        QCOMPARE((d("2") / d("3")).toString(), u"0.6666666666666666666666666666666666666667"_s);
        // the rounding of 1/3 does not survive: 1 ÷ 3 × 3 − 1 = 0
        QCOMPARE((d("1") / d("3") * d("3") - d("1")).toString(), u"0"_s);
        QCOMPARE(Decimal::remainder(d("-7"), d("3")).toString(), u"-1"_s);
        QCOMPARE(Decimal::remainder(d("7.5"), d("2")).toString(), u"1.5"_s);
        // the quotient has far more digits than the precision: still exact
        QCOMPARE(Decimal::remainder(d("1e50"), d("3")).toString(), u"1"_s);
        QCOMPARE(Decimal::remainder(d("-1e50"), d("3")).toString(), u"-1"_s);
        QCOMPARE(Decimal::remainder(d("1e61"), d("7")).toString(), u"3"_s);
        QCOMPARE(Decimal::sqrt(d("16")).toString(), u"4"_s);
        QCOMPARE(Decimal::sqrt(d("0.25")).toString(), u"0.5"_s);
        QCOMPARE(Decimal::sqrt(d("2")).format(32, u'.', u','), u"1.4142135623730950488016887242097"_s);
        Decimal p;
        QVERIFY(Decimal::power(d("2"), 100, &p));
        QCOMPARE(p.toString(), u"1267650600228229401496703205376"_s);
        QVERIFY(!Decimal::power(d("0"), -1, &p));
        QCOMPARE(d("-2.5").floor().toString(), u"-3"_s);
        QCOMPARE(d("-2.5").ceil().toString(), u"-2"_s);
        QCOMPARE(d("-2.5").truncated().toString(), u"-2"_s);
        QCOMPARE(d("1e-30").toString(), u"1e-30"_s);
        QCOMPARE(d("0.000123").toString(), u"0.000123"_s);
        QCOMPARE(d("-1").toBits(), ~quint64(0));
        QVERIFY(d("1e10000").overflows());
        QVERIFY(d("0.5") < d("0.6") && d("-1") < d("0") && d("10") > d("9.99"));
    }
    void formatting()
    {
        const auto d = [](const char *s) { return Decimal::parse(QString::fromLatin1(s)); };
        QCOMPARE(d("1234567.5").format(16, u',', u'.'), u"1.234.567,5"_s);
        QCOMPARE(d("-1234").format(16, u'.', u','), u"-1,234"_s);
        QCOMPARE(d("0.00001").format(16, u'.', u','), u"0.00001"_s);
        QCOMPARE(d("0.000001").format(16, u'.', u','), u"1e-6"_s);
        QCOMPARE(d("12345678901234567").format(16, u'.', u','), u"1.234567890123457e+16"_s);
        QCOMPARE(d("1234").format(16, u'.', u',', true), u"1.234e+3"_s);
        QCOMPARE(normalizedNumber(u"1,234.5"_s, u'.', u','), u"1234.5"_s);
        QCOMPARE(normalizedNumber(u"1.234,5"_s, u'.', u','), u"1234.5"_s);
        QCOMPARE(normalizedNumber(u"3,5"_s, u'.', u','), u"3.5"_s);
        QCOMPARE(normalizedNumber(u"1.234"_s, u',', u'.'), u"1234"_s);
        QCOMPARE(normalizedNumber(u"3.5"_s, u',', u'.'), u"3.5"_s);
        QCOMPARE(normalizedNumber(u"1 000 000"_s, u',', u' '), u"1000000"_s);
        QCOMPARE(normalizedNumber(u"12abc"_s, u'.', u','), QString());
    }

    // ---- Standard ----
    void standard()
    {
        QCOMPARE(calc(Engine::Standard, u"2+3*4="_s), u"20"_s);   // running total
        QCOMPARE(calc(Engine::Standard, u"0.1+0.2="_s), u"0.3"_s);
        QCOMPARE(calc(Engine::Standard, u"1/3="_s), u"0.3333333333333333"_s);
        QCOMPARE(calc(Engine::Standard, u"1/3*3="_s), u"1"_s);
        QCOMPARE(calc(Engine::Standard, u"5+=="_s), u"15"_s);      // = repeats + 5
        QCOMPARE(calc(Engine::Standard, u"7-*2="_s), u"14"_s);     // the last operator wins
        QCOMPARE(calc(Engine::Standard, u"200+10%"_s), u"20"_s);
        QCOMPARE(calc(Engine::Standard, u"200+10%="_s), u"220"_s);
        QCOMPARE(calc(Engine::Standard, u"50*10%="_s), u"5"_s);
        QCOMPARE(calc(Engine::Standard, u"123{bs}"_s), u"12"_s);
        QCOMPARE(calc(Engine::Standard, u"5{neg}"_s), u"-5"_s);
        QCOMPARE(calc(Engine::Standard, u"1234567"_s), u"1,234,567"_s);
        QCOMPARE(calc(Engine::Standard, u"12345678901234567890"_s), u"1,234,567,890,123,456"_s);   // 16 digits
        QCOMPARE(calc(Engine::Standard, u"9r"_s), u"0.1111111111111111"_s);
        QCOMPARE(calc(Engine::Standard, u"9@"_s), u"3"_s);
        QCOMPARE(calc(Engine::Standard, u"12q"_s), u"144"_s);
        QCOMPARE(calc(Engine::Standard, u"5+3{del}2="_s), u"7"_s);
        QCOMPARE(calc(Engine::Standard, u"5+3{esc}"_s), u"0"_s);
        QCOMPARE(calc(Engine::Standard, u"99999999*99999999="_s), u"9,999,999,800,000,001"_s);
        QCOMPARE(calc(Engine::Standard, u"9999999999999999*9999999999999999="_s), u"9.999999999999998e+31"_s);
    }
    void expressionLine()
    {
        std::unique_ptr<Engine> e(make(Engine::Standard));
        type(*e, u"2+3*"_s);
        QCOMPARE(e->expression(), u"2 + 3 ×"_s);
        QCOMPARE(e->display(), u"5"_s);
        type(*e, u"9@"_s);
        QCOMPARE(e->expression(), u"2 + 3 × √(9)"_s);
        type(*e, u"="_s);
        QCOMPARE(e->expression(), u"2 + 3 × √(9) ="_s);
        QCOMPARE(e->display(), u"15"_s);
        QCOMPARE(e->history().size(), 1);
        QCOMPARE(e->history().first().toMap().value(u"result"_s).toString(), u"15"_s);
        type(*e, u"{bs}"_s);
        QCOMPARE(e->expression(), QString());
        type(*e, u"{neg}"_s);
        QCOMPARE(e->expression(), u"negate(15)"_s);
        QCOMPARE(e->display(), u"-15"_s);
    }
    void errors()
    {
        std::unique_ptr<Engine> e(make(Engine::Standard));
        type(*e, u"1/0="_s);
        QVERIFY(e->hasError());
        QCOMPARE(e->display(), u"Cannot divide by zero"_s);
        QCOMPARE(e->copyText(), QString());
        type(*e, u"+"_s);   // operators do nothing now
        QVERIFY(e->hasError());
        type(*e, u"4"_s);   // a digit starts again
        QVERIFY(!e->hasError());
        QCOMPARE(e->display(), u"4"_s);
        QCOMPARE(calc(Engine::Standard, u"0/0="_s), u"Result is undefined"_s);
        QCOMPARE(calc(Engine::Standard, u"0r"_s), u"Cannot divide by zero"_s);
        QCOMPARE(calc(Engine::Standard, u"4{neg}@"_s), u"Invalid input"_s);
        QCOMPARE(calc(Engine::Scientific, u"10^10000="_s), u"Overflow"_s);
        QCOMPARE(calc(Engine::Scientific, u"0{fn:ln}"_s), u"Invalid input"_s);
        QCOMPARE(calc(Engine::Scientific, u"5{neg}!"_s), u"Invalid input"_s);
    }
    void memoryAndHistory()
    {
        std::unique_ptr<Engine> e(make(Engine::Standard));
        type(*e, u"7{ctrl+m}"_s);
        QCOMPARE(e->memory().size(), 1);
        type(*e, u"3{ctrl+p}"_s);
        QCOMPARE(e->memory().first().toMap().value(u"text"_s).toString(), u"10"_s);
        type(*e, u"1{ctrl+shift+m}"_s);
        QCOMPARE(e->memory().first().toMap().value(u"text"_s).toString(), u"9"_s);
        type(*e, u"{esc}{ctrl+r}"_s);
        QCOMPARE(e->display(), u"9"_s);
        type(*e, u"*2="_s);
        QCOMPARE(e->display(), u"18"_s);
        e->memoryStore();
        QCOMPARE(e->memory().size(), 2);
        e->memoryAdd(1);
        QCOMPARE(e->memory().at(1).toMap().value(u"text"_s).toString(), u"27"_s);
        e->memoryClear(0);
        QCOMPARE(e->memory().size(), 1);
        type(*e, u"{ctrl+l}"_s);
        QCOMPARE(e->memory().size(), 0);

        type(*e, u"{esc}1+1=2*3="_s);
        QCOMPARE(e->history().size(), 3);
        QCOMPARE(e->history().first().toMap().value(u"expression"_s).toString(), u"2 × 3 ="_s);
        e->recallHistory(1);
        QCOMPARE(e->display(), u"2"_s);
        QCOMPARE(e->expression(), u"1 + 1 ="_s);
        type(*e, u"+5="_s);   // goes on from the recalled result
        QCOMPARE(e->display(), u"7"_s);
        e->clearHistory();
        QCOMPARE(e->history().size(), 0);
    }
    void clipboard()
    {
        std::unique_ptr<Engine> e(make(Engine::Standard));
        QVERIFY(e->paste(u"1,234.5"_s));
        QCOMPARE(e->display(), u"1,234.5"_s);
        type(*e, u"*2="_s);
        QCOMPARE(e->copyText(), u"2469"_s);
        QVERIFY(e->paste(u"12 + 3 ="_s));
        QCOMPARE(e->display(), u"15"_s);
        QVERIFY(e->paste(u"−0.5"_s));
        QCOMPARE(e->value(), u"-0.5"_s);
        QVERIFY(!e->paste(u"hello"_s));
        QCOMPARE(e->value(), u"-0.5"_s);
        QVERIFY(e->paste(u"1e5"_s));
        QCOMPARE(e->display(), u"100,000"_s);
        e->setSeparators(u',', u'.');
        QVERIFY(e->paste(u"2,5"_s));
        QCOMPARE(e->display(), u"2,5"_s);
        QCOMPARE(e->copyText(), u"2,5"_s);
    }

    // ---- Scientific ----
    void scientific()
    {
        const int S = Engine::Scientific;
        QCOMPARE(calc(S, u"2+3*4="_s), u"14"_s);   // precedence
        QCOMPARE(calc(S, u"(2+3)*4="_s), u"20"_s);
        QCOMPARE(calc(S, u"2(3+4)="_s), u"14"_s);
        QCOMPARE(calc(S, u"((1+2)*(3+4))^2="_s), u"441"_s);
        QCOMPARE(calc(S, u"2^10="_s), u"1,024"_s);
        QCOMPARE(calc(S, u"2^3^2="_s), u"512"_s);   // right to left
        QCOMPARE(calc(S, u"2^100="_s), u"1,267,650,600,228,229,401,496,703,205,376"_s);
        QCOMPARE(calc(S, u"2^0.5="_s), u"1.4142135623730950"_s.chopped(1));
        QCOMPARE(calc(S, u"10%3="_s), u"1"_s);   // mod
        QCOMPARE(calc(S, u"1/3="_s), u"0.33333333333333333333333333333333"_s);
        QCOMPARE(calc(S, u"2x3="_s), u"2,000"_s);
        QCOMPARE(calc(S, u"5!"_s), u"120"_s);
        QCOMPARE(calc(S, u"20!"_s), u"2,432,902,008,176,640,000"_s);
        QCOMPARE(calc(S, u"0.5!"_s), u"0.88622692545275801"_s);
        QCOMPARE(calc(S, u"1000l"_s), u"3"_s);
        QCOMPARE(calc(S, u"en"_s), u"1"_s);
        QCOMPARE(calc(S, u"1n"_s), u"0"_s);
        QCOMPARE(calc(S, u"p"_s), u"3.1415926535897932384626433832795"_s);
        QCOMPARE(calc(S, u"27{fn:cbrt}"_s), u"3"_s);
        QCOMPARE(calc(S, u"8{neg}{fn:cbrt}"_s), u"-2"_s);
        QCOMPARE(calc(S, u"32{op:root}5="_s), u"2"_s);
        QCOMPARE(calc(S, u"8{op:logy}2="_s), u"3"_s);
        QCOMPARE(calc(S, u"3{fn:pow10}"_s), u"1,000"_s);
        QCOMPARE(calc(S, u"10{fn:pow2}"_s), u"1,024"_s);
        QCOMPARE(calc(S, u"2.5{neg}{fn:abs}"_s), u"2.5"_s);
        QCOMPARE(calc(S, u"2.5{neg}{fn:floor}"_s), u"-3"_s);
        QCOMPARE(calc(S, u"2.1{fn:ceil}"_s), u"3"_s);
        QCOMPARE(calc(S, u"1{fn:exp}"_s), u"2.7182818284590452353602874713527"_s);
        QCOMPARE(calc(S, u"3#"_s), u"27"_s);
        // another operator replaces the last one, with the precedence of the new one
        QCOMPARE(calc(S, u"2-3*-4="_s), u"-5"_s);
        QCOMPARE(calc(S, u"8/2^/2="_s), u"2"_s);
        QCOMPARE(calc(S, u"2+3*+4="_s), u"9"_s);
        // a minus after an opening bracket is a sign
        QCOMPARE(calc(S, u"5*(-3)="_s), u"-15"_s);
        QCOMPARE(calc(S, u"2+(-3*4)="_s), u"-10"_s);
    }
    void smallThings()
    {
        // 0,500 is a half, not five hundred
        std::unique_ptr<Engine> e(make(Engine::Standard));
        QVERIFY(e->paste(u"0,500"_s));
        QCOMPARE(e->value(), u"0.5"_s);
        // 2000.5! is big, but no overflow
        QVERIFY(!calc(Engine::Scientific, u"2000.5!"_s).contains(u"Overflow"_s));
        QCOMPARE(calc(Engine::Scientific, u"9000!"_s), u"Overflow"_s);
        // the scientific notation belongs to the scientific mode
        std::unique_ptr<Engine> f(make(Engine::Scientific));
        f->setScientificNotation(true);
        f->setMode(Engine::Standard);
        type(*f, u"1234+0="_s);
        QCOMPARE(f->display(), u"1,234"_s);
        // Ctrl+Shift+M subtracts from the memory
        type(*f, u"{ctrl+m}"_s);
        f->key(Qt::Key_M, Qt::ControlModifier | Qt::ShiftModifier, {});
        QCOMPARE(f->memory().size(), 1);
        QCOMPARE(f->memory().first().toMap().value(u"text"_s).toString(), u"0"_s);
    }
    void pastedExpressions()
    {
        const auto pasted = [](int mode, const QString &text) {
            std::unique_ptr<Engine> e(make(mode));
            [&] { QVERIFY(e->paste(text)); }();
            return e->display();
        };
        QCOMPARE(pasted(Engine::Scientific, u"2*-3="_s), u"-6"_s);
        QCOMPARE(pasted(Engine::Scientific, u"5*(-3)="_s), u"-15"_s);
        QCOMPARE(pasted(Engine::Standard, u"2*-3="_s), u"-6"_s);
        QCOMPARE(pasted(Engine::Standard, u"-2+5="_s), u"3"_s);
        // grouping and decimal point inside one expression
        QCOMPARE(pasted(Engine::Standard, u"1,234.5+1="_s), u"1,235.5"_s);
        QCOMPARE(pasted(Engine::Standard, u"1.234,5+1="_s), u"1,235.5"_s);
    }
    void trigonometry()
    {
        std::unique_ptr<Engine> e(make(Engine::Scientific));
        const auto run = [&](int unit, const QString &keys) {
            e->clear();
            e->setAngleUnit(unit);
            type(*e, keys);
            return e->display();
        };
        QCOMPARE(run(0, u"30s"_s), u"0.5"_s);
        QCOMPARE(e->expression(), u"sin(30°)"_s);
        QCOMPARE(run(0, u"180s"_s), u"0"_s);
        QCOMPARE(run(0, u"90o"_s), u"0"_s);
        QCOMPARE(run(0, u"60o"_s), u"0.5"_s);
        QCOMPARE(run(0, u"45t"_s), u"1"_s);
        QCOMPARE(run(0, u"90t"_s), u"Invalid input"_s);
        QCOMPARE(run(0, u"390{neg}s"_s), u"-0.5"_s);
        QCOMPARE(run(0, u"0.5{fn:asin}"_s), u"30"_s);
        QCOMPARE(run(0, u"1{fn:atan}"_s), u"45"_s);
        QCOMPARE(run(0, u"2{fn:asin}"_s), u"Invalid input"_s);
        QCOMPARE(run(1, u"ps"_s), u"0"_s);
        QCOMPARE(run(1, u"po"_s), u"-1"_s);
        QCOMPARE(run(1, u"1{fn:asin}"_s), u"1.5707963267948966"_s);
        QCOMPARE(run(2, u"100s"_s), u"1"_s);
        QCOMPARE(run(2, u"50t"_s), u"1"_s);
        QCOMPARE(run(2, u"1{fn:acos}"_s), u"0"_s);
        QCOMPARE(run(0, u"0{fn:sinh}"_s), u"0"_s);
        QCOMPARE(run(0, u"0{fn:cosh}"_s), u"1"_s);
        QCOMPARE(run(0, u"1{fn:tanh}"_s), u"0.76159415595576489"_s);
        QCOMPARE(run(0, u"30{fn:csc}"_s), u"2"_s);
        QCOMPARE(run(0, u"60{fn:sec}"_s), u"2"_s);
        QCOMPARE(run(0, u"45{fn:cot}"_s), u"1"_s);
        // the keys switch the unit: F3 degrees, F4 radians, F5 gradians
        e->key(Qt::Key_F4, 0, {});
        QCOMPARE(e->angleUnit(), 1);
    }

    // ---- Programmer ----
    void programmer()
    {
        std::unique_ptr<Engine> e(make(Engine::Programmer));
        e->setRadix(16);
        type(*e, u"ff"_s);
        QCOMPARE(e->display(), u"FF"_s);
        QCOMPARE(e->decText(), u"255"_s);
        QCOMPARE(e->octText(), u"377"_s);
        QCOMPARE(e->binText(), u"1111 1111"_s);
        type(*e, u"&0F="_s);
        QCOMPARE(e->display(), u"F"_s);
        QVERIFY(!e->key(0, 0, u"."_s));   // no point in whole numbers
        type(*e, u"{esc}"_s);
        e->setRadix(10);
        QVERIFY(!e->key(0, 0, u"a"_s));
        type(*e, u"1{neg}"_s);
        QCOMPARE(e->hexText(), u"FFFF FFFF FFFF FFFF"_s);
        type(*e, u"{esc}7/2="_s);
        QCOMPARE(e->display(), u"3"_s);
        type(*e, u"{esc}7%3="_s);
        QCOMPARE(e->display(), u"1"_s);
        type(*e, u"{esc}1<4="_s);
        QCOMPARE(e->display(), u"16"_s);
        type(*e, u"{esc}2+3*4="_s);
        QCOMPARE(e->display(), u"14"_s);
        type(*e, u"{esc}5|2="_s);
        QCOMPARE(e->display(), u"7"_s);
        type(*e, u"{esc}6^3="_s);   // ^ is XOR here
        QCOMPARE(e->display(), u"5"_s);
        type(*e, u"{esc}0~"_s);
        QCOMPARE(e->display(), u"-1"_s);
        QCOMPARE(e->expression(), u"NOT(0)"_s);
        type(*e, u"{esc}1/0="_s);
        QCOMPARE(e->display(), u"Cannot divide by zero"_s);

        // word sizes: BYTE wraps around
        type(*e, u"{esc}"_s);
        e->setWordSize(8);
        type(*e, u"127+1="_s);
        QCOMPARE(e->display(), u"-128"_s);
        QCOMPARE(e->hexText(), u"80"_s);
        type(*e, u"{esc}300"_s);   // more than a byte cannot be typed
        QCOMPARE(e->display(), u"30"_s);
        e->setRadix(16);
        e->setShiftMode(2);   // rotate
        type(*e, u"{esc}81<1="_s);
        QCOMPARE(e->display(), u"3"_s);
        e->setShiftMode(0);
        type(*e, u"{esc}80>1="_s);   // arithmetic: the sign stays
        QCOMPARE(e->display(), u"C0"_s);
        e->setShiftMode(1);
        type(*e, u"{esc}80>1="_s);   // logical
        QCOMPARE(e->display(), u"40"_s);
        e->setWordSize(64);
        // F5 … F8 choose the base
        e->key(Qt::Key_F8, 0, {});
        QCOMPARE(e->radix(), 2);
        type(*e, u"{esc}101"_s);
        QCOMPARE(e->decText(), u"5"_s);
        QVERIFY(!e->key(0, 0, u"2"_s));
        QVERIFY(e->paste(u"1111"_s));
        QCOMPARE(e->decText(), u"15"_s);
    }

    // ---- converters and dates ----
    void converters()
    {
        Units u;
        u.setSeparators(u'.', u',');
        QCOMPARE(u.convert(u"length"_s, u"in"_s, u"cm"_s, u"1"_s), u"2.54"_s);
        QCOMPARE(u.convert(u"length"_s, u"mi"_s, u"km"_s, u"1"_s), u"1.609344"_s);
        QCOMPARE(u.convert(u"temperature"_s, u"c"_s, u"f"_s, u"100"_s), u"212"_s);
        QCOMPARE(u.convert(u"temperature"_s, u"f"_s, u"c"_s, u"-40"_s), u"-40"_s);
        QCOMPARE(u.convert(u"temperature"_s, u"k"_s, u"c"_s, u"0"_s), u"-273.15"_s);
        QCOMPARE(u.convert(u"temperature"_s, u"f"_s, u"c"_s, u"98.6"_s), u"37"_s);
        QCOMPARE(u.convert(u"speed"_s, u"kmh"_s, u"ms"_s, u"36"_s), u"10"_s);
        QCOMPARE(u.convert(u"data"_s, u"GiB"_s, u"B"_s, u"1"_s), u"1073741824"_s);
        QCOMPARE(u.convert(u"data"_s, u"GB"_s, u"GiB"_s, u"1"_s), u"0.931322574615478515625"_s);
        QCOMPARE(u.convert(u"data"_s, u"B"_s, u"bit"_s, u"1"_s), u"8"_s);
        QCOMPARE(u.convert(u"time"_s, u"h"_s, u"s"_s, u"1.5"_s), u"5400"_s);
        QCOMPARE(u.convert(u"weight"_s, u"lb"_s, u"kg"_s, u"1"_s), u"0.45359237"_s);
        QCOMPARE(u.convert(u"area"_s, u"ha"_s, u"m2"_s, u"1"_s), u"10000"_s);
        QCOMPARE(u.convert(u"volume"_s, u"gal"_s, u"l"_s, u"1"_s), u"3.785411784"_s);
        QCOMPARE(u.convert(u"energy"_s, u"kcal"_s, u"kJ"_s, u"1"_s), u"4.184"_s);
        QCOMPARE(u.convert(u"pressure"_s, u"atm"_s, u"hPa"_s, u"1"_s), u"1013.25"_s);
        QCOMPARE(u.format(u.convert(u"angle"_s, u"deg"_s, u"rad"_s, u"180"_s)), u"3.141592653589793"_s);
        QCOMPARE(u.convert(u"angle"_s, u"grad"_s, u"deg"_s, u"100"_s), u"90"_s);
        QCOMPARE(u.convert(u"length"_s, u"nope"_s, u"cm"_s, u"1"_s), QString());
        QCOMPARE(u.format(u"1234567.25"_s), u"1,234,567.25"_s);
        QCOMPARE(u.formatTyped(u"1234."_s), u"1,234."_s);
        QCOMPARE(u.categories().size(), 11);
        for (const QVariant &c : u.categories()) {
            const QString id = c.toMap().value(u"id"_s).toString();
            QVERIFY2(u.units(id).size() >= 4, qPrintable(id));
            const QStringList d = u.defaultUnits(id);
            QVERIFY2(!u.convert(id, d.value(0), d.value(1), u"1"_s).isEmpty(), qPrintable(id));
        }
    }
    void dates()
    {
        Units u;
        QVariantMap d = u.dateDifference(QDate(2024, 1, 31), QDate(2024, 3, 1));
        QCOMPARE(d.value(u"years"_s).toInt(), 0);
        QCOMPARE(d.value(u"months"_s).toInt(), 1);
        QCOMPARE(d.value(u"days"_s).toInt(), 1);
        QCOMPARE(d.value(u"totalDays"_s).toInt(), 30);
        d = u.dateDifference(QDate(2026, 12, 9), QDate(2000, 1, 1));   // either order
        QCOMPARE(d.value(u"years"_s).toInt(), 26);
        QCOMPARE(d.value(u"months"_s).toInt(), 11);
        QCOMPARE(d.value(u"weeks"_s).toInt(), 1);
        QCOMPARE(d.value(u"days"_s).toInt(), 1);
        QCOMPARE(d.value(u"totalDays"_s).toInt(), 9839);
        QVERIFY(u.dateDifference(QDate(2026, 5, 5), QDate(2026, 5, 5)).value(u"same"_s).toBool());
        QCOMPARE(u.addToDate(QDate(2024, 2, 29), 1, 0, 0, false), QDate(2025, 2, 28));
        QCOMPARE(u.addToDate(QDate(2026, 3, 1), 0, 0, 1, true), QDate(2026, 2, 28));
        QCOMPARE(u.addToDate(QDate(2026, 1, 1), 0, 1, 100, false), QDate(2026, 5, 12));
    }
};

QTEST_GUILESS_MAIN(EngineTest)
#include "enginetest.moc"
