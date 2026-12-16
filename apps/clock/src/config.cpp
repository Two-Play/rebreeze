/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include "clocksource.h"

#include <KConfigGroup>

#include <QGuiApplication>
#include <QKeyEvent>
#include <QLocale>
#include <QQuickWindow>

#include <algorithm>

using namespace Qt::StringLiterals;

Config *Config::s_instance = nullptr;

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-clockrc"_s))
{
    s_instance = this;
}

Config *Config::instance()
{
    if (!s_instance) new Config;
    return s_instance;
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

void Config::reload()
{
    m_config->reparseConfiguration();
    Q_EMIT changed();
}

int Config::timeFormat() const
{
    const int v = read("TimeFormat", 0);
    return v == 12 || v == 24 ? v : 0;
}

void Config::setTimeFormat(int v)
{
    write("TimeFormat", v == 12 || v == 24 ? v : 0);
}

bool Config::localeUses24()
{
    // "h:mm AP" and the like: the language counts 12 hours
    const QString f = QLocale().timeFormat(QLocale::ShortFormat);
    return !f.contains(u'a', Qt::CaseInsensitive);
}

bool Config::use24() const
{
    const int f = timeFormat();
    return f == 0 ? localeUses24() : f == 24;
}

QString Config::defaultSound() const
{
    return read("DefaultSound", QString());
}

void Config::setDefaultSound(const QString &v)
{
    write("DefaultSound", v);
}

int Config::snoozeMinutes() const
{
    return std::clamp(read("SnoozeMinutes", 10), 1, 60);
}

void Config::setSnoozeMinutes(int v)
{
    write("SnoozeMinutes", std::clamp(v, 1, 60));
}

int Config::ringMinutes() const
{
    return std::clamp(read("RingMinutes", 10), 1, 60);
}

void Config::setRingMinutes(int v)
{
    write("RingMinutes", std::clamp(v, 1, 60));
}

QString Config::theme() const
{
    const QString v = read("Theme", u"system"_s);
    return v == u"light" || v == u"dark" ? v : u"system"_s;
}

void Config::setTheme(const QString &v)
{
    write("Theme", v == u"light" || v == u"dark" ? v : u"system"_s);
}

bool Config::ownTitleBar() const
{
    return read("OwnTitleBar", false);
}

void Config::setOwnTitleBar(bool v)
{
    write("OwnTitleBar", v);
}

QString Config::page() const
{
    static const QStringList pages{u"alarms"_s, u"timer"_s, u"stopwatch"_s, u"world"_s, u"focus"_s};
    const QString v = read("Page", u"alarms"_s);
    return pages.contains(v) ? v : u"alarms"_s;
}

void Config::setPage(const QString &v)
{
    // the settings are no place to come back to
    if (v != u"settings"_s) write("Page", v);
}

QString Config::worldFace() const
{
    return read("WorldFace", u"analog"_s) == u"digital" ? u"digital"_s : u"analog"_s;
}

void Config::setWorldFace(const QString &v)
{
    write("WorldFace", v == u"digital" ? v : u"analog"_s);
}

int Config::focusWork() const
{
    return std::clamp(read("FocusWork", 25), 1, 180);
}

void Config::setFocusWork(int v)
{
    write("FocusWork", std::clamp(v, 1, 180));
}

int Config::focusBreak() const
{
    return std::clamp(read("FocusBreak", 5), 1, 60);
}

void Config::setFocusBreak(int v)
{
    write("FocusBreak", std::clamp(v, 1, 60));
}

int Config::focusLongBreak() const
{
    return std::clamp(read("FocusLongBreak", 15), 1, 120);
}

void Config::setFocusLongBreak(int v)
{
    write("FocusLongBreak", std::clamp(v, 1, 120));
}

int Config::focusRounds() const
{
    return std::clamp(read("FocusRounds", 4), 1, 12);
}

void Config::setFocusRounds(int v)
{
    write("FocusRounds", std::clamp(v, 1, 12));
}

int Config::focusGoal() const
{
    return std::clamp(read("FocusGoal", 8), 1, 24);
}

void Config::setFocusGoal(int v)
{
    write("FocusGoal", std::clamp(v, 1, 24));
}

QString Config::timeText(qint64 ms) const
{
    return Format::time(ClockSource::instance()->toLocal(ms), use24());
}

QString Config::timeOfDay(int hour, int minute) const
{
    return Format::time(hour, minute, use24());
}

QString Config::format(qint64 ms, const QString &pattern) const
{
    return QLocale().toString(ClockSource::instance()->toLocal(ms), pattern);
}

QString Config::until(qint64 ms) const
{
    return Format::until(ms - ClockSource::instance()->nowMs());
}

QString Config::countdown(qint64 ms) const
{
    return Format::countdown(ms);
}

void Config::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

// ---- tests -------------------------------------------------------------------

bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return false;
    // A window that was just recreated (own title bar on or off) may not be
    // exposed yet; grabbing it then races the render thread.
    QElapsedTimer waited;
    waited.start();
    while (!quick->isExposed() && waited.elapsed() < 3000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    if (!quick->isExposed()) return false;
    return quick->grabWindow().save(path);
}

void TestTools::press(QWindow *window, int key, int modifiers, const QString &text)
{
    if (!window) return;
    QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &press);
    QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &release);
}

QString TestTools::readConfig(const QString &group, const QString &key) const
{
    // a fresh read of the file, not the app's cached copy
    KConfig file(u"rebreeze-clockrc"_s, KConfig::SimpleConfig);
    return file.group(group).readEntry(key, QString());
}

void TestTools::writeConfig(const QString &file, const QString &group, const QString &key, const QString &value)
{
    KConfig config(file, KConfig::SimpleConfig);
    KConfigGroup g = config.group(group);
    if (value.isEmpty()) g.deleteEntry(key);
    else g.writeEntry(key, value);
    config.sync();
}
