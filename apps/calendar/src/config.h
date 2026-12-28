/*
    The calendar's settings (~/.config/rebreeze-calendarrc): the view,
    week numbers, what a new event starts with, the colour theme and the
    own title bar. The calendars themselves are files (store.h).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigGroup>
#include <KSharedConfig>

#include <QObject>
#include <QVariant>

class QWindow;

class Config : public QObject
{
    Q_OBJECT
    // month, week, day or agenda
    Q_PROPERTY(QString view READ view WRITE setView NOTIFY changed)
    Q_PROPERTY(bool weekNumbers READ weekNumbers WRITE setWeekNumbers NOTIFY changed)
    // minutes before the start, -1: none
    Q_PROPERTY(int defaultReminder READ defaultReminder WRITE setDefaultReminder NOTIFY changed)
    // minutes
    Q_PROPERTY(int defaultDuration READ defaultDuration WRITE setDefaultDuration NOTIFY changed)
    Q_PROPERTY(QString defaultCalendar READ defaultCalendar WRITE setDefaultCalendar NOTIFY changed)
    // the hour the week and day views show first
    Q_PROPERTY(int dayStartsAt READ dayStartsAt WRITE setDayStartsAt NOTIFY changed)
    // system, light or dark
    Q_PROPERTY(QString theme READ theme WRITE setTheme NOTIFY changed)
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY changed)
    Q_PROPERTY(bool sidebar READ sidebar WRITE setSidebar NOTIFY changed)

public:
    explicit Config(QObject *parent = nullptr);

    QString view() const;
    void setView(const QString &v) { write("View", v); }
    bool weekNumbers() const { return read("WeekNumbers", false); }
    void setWeekNumbers(bool v) { write("WeekNumbers", v); }
    int defaultReminder() const { return qBound(-1, read("DefaultReminder", 15), 4 * 7 * 24 * 60); }
    void setDefaultReminder(int v) { write("DefaultReminder", v); }
    int defaultDuration() const { return qBound(5, read("DefaultDuration", 60), 24 * 60); }
    void setDefaultDuration(int v) { write("DefaultDuration", v); }
    QString defaultCalendar() const { return read("DefaultCalendar", QString()); }
    void setDefaultCalendar(const QString &v) { write("DefaultCalendar", v); }
    int dayStartsAt() const { return qBound(0, read("DayStartsAt", 7), 23); }
    void setDayStartsAt(int v) { write("DayStartsAt", v); }
    QString theme() const { return read("Theme", QStringLiteral("system")); }
    void setTheme(const QString &v) { write("Theme", v); }
    bool ownTitleBar() const { return read("OwnTitleBar", false); }
    void setOwnTitleBar(bool v) { write("OwnTitleBar", v); }
    bool sidebar() const { return read("Sidebar", true); }
    void setSidebar(bool v) { write("Sidebar", v); }

    // before the window gets or loses its frame: it has to be made anew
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

template<typename T>
T Config::read(const char *key, const T &def) const
{
    return m_config->group(QStringLiteral("General")).readEntry(key, def);
}

template<typename T>
void Config::write(const char *key, const T &value)
{
    KConfigGroup g = m_config->group(QStringLiteral("General"));
    if (g.hasKey(key) && g.readEntry(key, T()) == value) return;
    g.writeEntry(key, value);
    m_config->sync();
    Q_EMIT changed();
}

#ifdef REBREEZE_TEST_HOOKS
// only in the test build: what the window test needs beyond the app
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    Q_INVOKABLE void press(QWindow *window, int key, int modifiers, const QString &text);
    // the mouse, in the window's coordinates: press, move, release
    Q_INVOKABLE void mouse(QWindow *window, const QString &what, qreal x, qreal y, int modifiers = 0);
    Q_INVOKABLE void wheel(QWindow *window, qreal x, qreal y, int delta);
    // files as another program would write, read or remove them
    Q_INVOKABLE bool writeFile(const QString &path, const QString &text);
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE bool removeFile(const QString &path);
    Q_INVOKABLE bool copyFile(const QString &from, const QString &to);
    Q_INVOKABLE QString tempFolder() const;
};
#endif
