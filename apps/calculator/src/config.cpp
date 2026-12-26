/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"

#include <KConfigGroup>

#include <QClipboard>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QQuickWindow>

#include <algorithm>

using namespace Qt::StringLiterals;

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-calculatorrc"_s))
{
}

template<typename T>
T Config::read(const char *key, const T &def) const
{
    return m_config->group(u"General"_s).readEntry(key, def);
}

template<typename T>
void Config::write(const char *key, const T &value)
{
    KConfigGroup g = m_config->group(u"General"_s);
    if (g.hasKey(key) && g.readEntry(key, T()) == value) return;
    g.writeEntry(key, value);
    m_config->sync();
    Q_EMIT changed();
}

QString Config::page() const
{
    return read("Page", u"standard"_s);
}

void Config::setPage(const QString &v)
{
    // the settings are no place to come back to
    if (v != u"settings"_s) write("Page", v);
}

int Config::angleUnit() const
{
    return std::clamp(read("AngleUnit", 0), 0, 2);
}

void Config::setAngleUnit(int v)
{
    write("AngleUnit", v);
}

int Config::radix() const
{
    const int v = read("Radix", 10);
    return v == 2 || v == 8 || v == 16 ? v : 10;
}

void Config::setRadix(int v)
{
    write("Radix", v);
}

int Config::wordSize() const
{
    const int v = read("WordSize", 64);
    return v == 8 || v == 16 || v == 32 ? v : 64;
}

void Config::setWordSize(int v)
{
    write("WordSize", v);
}

bool Config::ownTitleBar() const
{
    return read("OwnTitleBar", false);
}

void Config::setOwnTitleBar(bool v)
{
    write("OwnTitleBar", v);
}

QStringList Config::units(const QString &category) const
{
    return m_config->group(u"Units"_s).readEntry(category.toUtf8().constData(), QStringList());
}

void Config::setUnits(const QString &category, const QString &from, const QString &to)
{
    KConfigGroup g = m_config->group(u"Units"_s);
    g.writeEntry(category.toUtf8().constData(), QStringList{from, to});
    m_config->sync();
}

void Config::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

// ---- tests -------------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

QString TestTools::clipboardText() const
{
    return QGuiApplication::clipboard()->text();
}

void TestTools::setClipboardText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

void TestTools::press(QWindow *window, int key, int modifiers, const QString &text)
{
    if (!window) return;
    QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &press);
    QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &release);
}
#endif
