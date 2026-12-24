/*
    The calculator's settings (rebreeze-calculatorrc): the page that was
    open (a calculator mode, the date calculation or a converter), the
    angle unit, the programmer's base and word size, the units chosen in
    each converter, and whether the app draws its own title bar.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KSharedConfig>

#include <QObject>
#include <QVariant>

class QWindow;

class Config : public QObject
{
    Q_OBJECT
    // standard, scientific, programmer, date or a converter category
    // (length, area, …)
    Q_PROPERTY(QString page READ page WRITE setPage NOTIFY changed)
    Q_PROPERTY(int angleUnit READ angleUnit WRITE setAngleUnit NOTIFY changed)
    Q_PROPERTY(int radix READ radix WRITE setRadix NOTIFY changed)
    Q_PROPERTY(int wordSize READ wordSize WRITE setWordSize NOTIFY changed)
    // the app draws its own title bar with rounded corners, like Files
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY changed)

public:
    explicit Config(QObject *parent = nullptr);

    QString page() const;
    void setPage(const QString &v);
    int angleUnit() const;
    void setAngleUnit(int v);
    int radix() const;
    void setRadix(int v);
    int wordSize() const;
    void setWordSize(int v);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool v);

    // [from, to] last chosen in a converter, empty if none
    Q_INVOKABLE QStringList units(const QString &category) const;
    Q_INVOKABLE void setUnits(const QString &category, const QString &from, const QString &to);
    // drops the platform window, so it is made anew with the other frame
    Q_INVOKABLE void releaseWindow(QWindow *window);

Q_SIGNALS:
    void changed();

private:
    template<typename T>
    T read(const char *key, const T &def) const;
    template<typename T>
    void write(const char *key, const T &value);

    KSharedConfigPtr m_config;
};

#ifdef REBREEZE_TEST_HOOKS
// development only: pictures, keys and the clipboard for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE void setClipboardText(const QString &text);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    // a key press sent to the window, as from the keyboard
    Q_INVOKABLE void press(QWindow *window, int key, int modifiers, const QString &text);
};
#endif
