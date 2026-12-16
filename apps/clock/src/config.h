/*
    The clock's settings (rebreeze-clockrc, [General]): 12 or 24 hours,
    the default alarm sound, snooze and ring length, the colour theme,
    the own title bar, the page that was open, the world clock's face and
    the focus sessions' lengths.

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
    // 0 as the language has it, 12 or 24
    Q_PROPERTY(int timeFormat READ timeFormat WRITE setTimeFormat NOTIFY changed)
    Q_PROPERTY(bool use24 READ use24 NOTIFY changed)
    // a sound file; empty: the system's alarm sound
    Q_PROPERTY(QString defaultSound READ defaultSound WRITE setDefaultSound NOTIFY changed)
    Q_PROPERTY(int snoozeMinutes READ snoozeMinutes WRITE setSnoozeMinutes NOTIFY changed)
    // an alarm nobody answers falls silent after this many minutes
    Q_PROPERTY(int ringMinutes READ ringMinutes WRITE setRingMinutes NOTIFY changed)
    // "system", "light" or "dark"
    Q_PROPERTY(QString theme READ theme WRITE setTheme NOTIFY changed)
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY changed)
    // alarms, timer, stopwatch, world, focus
    Q_PROPERTY(QString page READ page WRITE setPage NOTIFY changed)
    // "analog" or "digital"
    Q_PROPERTY(QString worldFace READ worldFace WRITE setWorldFace NOTIFY changed)
    // focus sessions, in minutes, and the daily goal in sessions
    Q_PROPERTY(int focusWork READ focusWork WRITE setFocusWork NOTIFY changed)
    Q_PROPERTY(int focusBreak READ focusBreak WRITE setFocusBreak NOTIFY changed)
    Q_PROPERTY(int focusLongBreak READ focusLongBreak WRITE setFocusLongBreak NOTIFY changed)
    Q_PROPERTY(int focusRounds READ focusRounds WRITE setFocusRounds NOTIFY changed)
    Q_PROPERTY(int focusGoal READ focusGoal WRITE setFocusGoal NOTIFY changed)

public:
    explicit Config(QObject *parent = nullptr);
    static Config *instance();

    int timeFormat() const;
    void setTimeFormat(int v);
    bool use24() const;
    // what the language uses when nothing is chosen
    static bool localeUses24();
    Q_INVOKABLE bool languageUses24() const { return localeUses24(); }
    QString defaultSound() const;
    void setDefaultSound(const QString &v);
    int snoozeMinutes() const;
    void setSnoozeMinutes(int v);
    int ringMinutes() const;
    void setRingMinutes(int v);
    QString theme() const;
    void setTheme(const QString &v);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool v);
    QString page() const;
    void setPage(const QString &v);
    QString worldFace() const;
    void setWorldFace(const QString &v);
    int focusWork() const;
    void setFocusWork(int v);
    int focusBreak() const;
    void setFocusBreak(int v);
    int focusLongBreak() const;
    void setFocusLongBreak(int v);
    int focusRounds() const;
    void setFocusRounds(int v);
    int focusGoal() const;
    void setFocusGoal(int v);

    // the time of day as set: "07:30" or "7:30 AM"
    Q_INVOKABLE QString timeText(qint64 ms) const;
    Q_INVOKABLE QString timeOfDay(int hour, int minute) const;
    // a moment in the clock's time zone, in a QLocale pattern ("ddd", "dddd d MMMM")
    Q_INVOKABLE QString format(qint64 ms, const QString &pattern) const;
    // "7 h 12 min" from now until then
    Q_INVOKABLE QString until(qint64 ms) const;
    Q_INVOKABLE QString countdown(qint64 ms) const;
    // drops the platform window, so it is made anew with the other frame
    Q_INVOKABLE void releaseWindow(QWindow *window);

    KSharedConfigPtr file() const { return m_config; }
    // read again from the file (tests: a round trip)
    Q_INVOKABLE void reload();

Q_SIGNALS:
    void changed();

private:
    template<typename T>
    T read(const char *key, const T &def) const;
    template<typename T>
    void write(const char *key, const T &value);

    KSharedConfigPtr m_config;
    static Config *s_instance;
};

// development only: pictures, keys and the clipboard for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    Q_INVOKABLE void press(QWindow *window, int key, int modifiers, const QString &text);
    // the settings file as written (round trips)
    Q_INVOKABLE QString readConfig(const QString &group, const QString &key) const;
    // another program's settings (plasmanotifyrc: do not disturb); empty deletes
    Q_INVOKABLE void writeConfig(const QString &file, const QString &group, const QString &key, const QString &value);
};
