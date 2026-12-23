/*
    The calculator itself, for the Standard, Scientific and Programmer
    modes: the number being typed, the pending operators with brackets
    and precedence, the functions, the result, history and memory, and
    which key does what. Behaves like the Windows calculator: in Standard
    mode every operator works on the running total (2 + 3 × 4 = 20), in
    Scientific and Programmer mode multiplication comes before addition
    (2 + 3 × 4 = 14); pressing = again repeats the last operation.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "decimal.h"

#include <QObject>
#include <QVariant>

class Engine : public QObject
{
    Q_OBJECT
    // 0 Standard, 1 Scientific, 2 Programmer; switching starts afresh
    Q_PROPERTY(int mode READ mode WRITE setMode NOTIFY modeChanged)
    // the big number (or the error message)
    Q_PROPERTY(QString display READ display NOTIFY changed)
    // the line above it: what is being calculated ("12 + 3 =")
    Q_PROPERTY(QString expression READ expression NOTIFY changed)
    Q_PROPERTY(bool error READ hasError NOTIFY changed)
    // the current number in C notation, for tests and the clipboard
    Q_PROPERTY(QString value READ value NOTIFY changed)
    // brackets opened and not yet closed
    Q_PROPERTY(int openBrackets READ openBrackets NOTIFY changed)
    // 0 degrees, 1 radians, 2 gradians
    Q_PROPERTY(int angleUnit READ angleUnit WRITE setAngleUnit NOTIFY settingsChanged)
    // F-E: results in scientific notation
    Q_PROPERTY(bool scientificNotation READ scientificNotation WRITE setScientificNotation NOTIFY settingsChanged)
    // Programmer: 16, 10, 8 or 2
    Q_PROPERTY(int radix READ radix WRITE setRadix NOTIFY settingsChanged)
    // Programmer: 64 (QWORD), 32 (DWORD), 16 (WORD) or 8 (BYTE)
    Q_PROPERTY(int wordSize READ wordSize WRITE setWordSize NOTIFY settingsChanged)
    // Programmer: 0 arithmetic, 1 logical, 2 rotating shifts
    Q_PROPERTY(int shiftMode READ shiftMode WRITE setShiftMode NOTIFY settingsChanged)
    // Programmer: the current number in all four bases
    Q_PROPERTY(QString hexText READ hexText NOTIFY changed)
    Q_PROPERTY(QString decText READ decText NOTIFY changed)
    Q_PROPERTY(QString octText READ octText NOTIFY changed)
    Q_PROPERTY(QString binText READ binText NOTIFY changed)
    // newest first: [{expression, result, programmer}]
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)
    // newest first: [{text}]
    Q_PROPERTY(QVariantList memory READ memory NOTIFY memoryChanged)
    // digits shown and typed at most (16 Standard, 32 Scientific)
    Q_PROPERTY(int digits READ digits NOTIFY modeChanged)

public:
    enum Mode { Standard, Scientific, Programmer };
    Q_ENUM(Mode)

    explicit Engine(QObject *parent = nullptr);

    int mode() const { return m_mode; }
    void setMode(int mode);
    QString display() const;
    QString expression() const;
    bool hasError() const { return !m_error.isEmpty(); }
    QString value() const;
    int openBrackets() const { return int(m_bracketStart.size()); }
    int angleUnit() const { return m_angleUnit; }
    void setAngleUnit(int unit);
    bool scientificNotation() const { return m_scientific; }
    void setScientificNotation(bool on);
    int radix() const { return m_radix; }
    void setRadix(int radix);
    int wordSize() const { return m_wordSize; }
    void setWordSize(int bits);
    int shiftMode() const { return m_shiftMode; }
    void setShiftMode(int mode);
    QString hexText() const { return radixText(16); }
    QString decText() const { return radixText(10); }
    QString octText() const { return radixText(8); }
    QString binText() const { return radixText(2); }
    QVariantList history() const;
    QVariantList memory() const;
    int digits() const { return m_mode == Scientific ? 32 : 16; }

    // the separators of the language (the tests set them)
    void setSeparators(QChar point, QChar group);

    // ---- what the buttons do ----
    Q_INVOKABLE void digit(int d);
    Q_INVOKABLE void point();
    // add sub mul div mod pow root logy exp and or xor nand nor lsh rsh
    Q_INVOKABLE void binary(const QString &op);
    // sqr cube sqrt cbrt inv abs fact pow10 pow2 exp log ln floor ceil
    // negate not; sin cos tan sec csc cot and asin … acot, sinh … acoth
    Q_INVOKABLE void unary(const QString &fn);
    // pi e rand
    Q_INVOKABLE void constant(const QString &name);
    Q_INVOKABLE void equals();
    Q_INVOKABLE void clear();
    Q_INVOKABLE void clearEntry();
    Q_INVOKABLE void backspace();
    Q_INVOKABLE void negate();
    Q_INVOKABLE void percent();
    Q_INVOKABLE void openBracket();
    Q_INVOKABLE void closeBracket();

    Q_INVOKABLE void memoryStore();
    Q_INVOKABLE void memoryRecall(int index = 0);
    Q_INVOKABLE void memoryAdd(int index = 0);
    Q_INVOKABLE void memorySubtract(int index = 0);
    Q_INVOKABLE void memoryClear(int index = -1);   // -1: all
    Q_INVOKABLE void recallHistory(int index);
    Q_INVOKABLE void clearHistory();

    // what Ctrl+C copies (no group separators), and pasting a number or
    // a simple expression ("12.5 * (3 + 4)"); false if it is no number
    Q_INVOKABLE QString copyText() const;
    Q_INVOKABLE bool paste(const QString &text);
    // the same with the system clipboard
    Q_INVOKABLE void copyToClipboard() const;
    Q_INVOKABLE bool pasteFromClipboard();
    // a key press: true if the calculator used it
    Q_INVOKABLE bool key(int key, int modifiers, const QString &text);
    // whether a digit can be typed in the current base
    Q_INVOKABLE bool digitAllowed(int d) const;

Q_SIGNALS:
    void changed();
    void modeChanged();
    void settingsChanged();
    void historyChanged();
    void memoryChanged();

private:
    struct Entry {
        QString expression;
        QString result;
        Decimal value;
        bool programmer;
    };
    enum class Failure { DivideByZero, Undefined, Invalid, Overflow };

    bool typedChar(QChar c);
    void typeExpression(const QString &text, const QString &signs);
    void startNegative();
    Decimal entryValue() const;
    QString entryText() const;
    QString formatValue(const Decimal &v) const;
    QString formatTyped() const;
    QString radixText(int radix) const;
    QString radixDigits(const Decimal &v, int radix, bool grouped) const;
    QString symbol(const QString &op) const;
    int precedence(const QString &op) const;
    bool rightAssociative(const QString &op) const;
    Decimal wrap(const Decimal &v) const;
    bool calculate(const QString &op, const Decimal &a, const Decimal &b, Decimal *r);
    bool function(const QString &fn, const Decimal &v, Decimal *r);
    bool trig(const QString &fn, const Decimal &v, Decimal *r);
    bool reduceTop();
    bool fail(Failure f);
    bool checked(Decimal *r);
    void startFresh();
    void setCurrent(const Decimal &v, const QString &text = QString());
    QString normalizeNumber(QString text) const;

    int m_mode = Standard;
    int m_angleUnit = 0;
    bool m_scientific = false;
    int m_radix = 10;
    int m_wordSize = 64;
    int m_shiftMode = 0;
    QChar m_point = u'.';
    QChar m_group = u',';

    // the number being typed: digits in the current base, '.' as point
    QString m_typed;
    bool m_typing = false;
    // the shown number when not typing, and how it came about ("√(9)")
    Decimal m_current;
    QString m_currentText;
    // a number was given since the last operator
    bool m_haveEntry = false;
    // pending operands and operators ("(" included), and the expression
    std::vector<Decimal> m_operands;
    QStringList m_ops;
    QStringList m_tokens;
    std::vector<int> m_bracketStart;   // index into m_tokens of each "("
    bool m_afterEquals = false;
    QString m_doneExpression;          // "12 + 3 =" after =
    QString m_lastOp;
    Decimal m_lastOperand;
    QString m_error;

    QList<Entry> m_history;
    QList<Decimal> m_memory;
};
