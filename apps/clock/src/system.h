/*
    What the clock needs from the desktop:

    - notifications with buttons (org.freedesktop.Notifications), the
      ReBreeze service's or Plasma's
    - do not disturb, Plasma's setting (plasmanotifyrc, [DoNotDisturb]
      Until), which the ReBreeze notifications service shares
    - the system's sounds
    - a wake-up timer: a timerfd on the wall clock at the next alarm or
      timer. With CLOCK_REALTIME_ALARM (the program needs the capability
      CAP_WAKE_ALARM) it wakes the computer from sleep; without, it fires
      right after the computer wakes up
    - the colour theme of the window (light, dark or the system's)
    - keeping a window above the others (KWin), bringing one to the front

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigWatcher>

#include <QObject>
#include <QVariant>

class QSocketNotifier;
class QWindow;

class System : public QObject
{
    Q_OBJECT
    // started as the background part (--background): no window at first,
    // and closing the window does not quit
    // (a window that was open can be switched to this too: Instance.background)
    Q_PROPERTY(bool background READ background WRITE setBackground NOTIFY backgroundChanged)
    // the window stays hidden at the start (started with --background)
    Q_PROPERTY(bool startsHidden READ startsHidden CONSTANT)
    // the background part is installed (clock.sh install)
    Q_PROPERTY(bool backgroundInstalled READ backgroundInstalled CONSTANT)
    // alarms can wake the computer from sleep
    Q_PROPERTY(bool canWake READ canWake CONSTANT)
    Q_PROPERTY(bool doNotDisturb READ doNotDisturb NOTIFY doNotDisturbChanged)
    // {name, path} of the sounds of the system
    Q_PROPERTY(QVariantList sounds READ sounds CONSTANT)
    // the sound that plays (tests: what would play); empty when quiet
    Q_PROPERTY(QString playing READ playing WRITE setPlaying NOTIFY playingChanged)
    // no sound at all (tests)
    Q_PROPERTY(bool muted READ muted CONSTANT)

public:
    explicit System(bool background, QObject *parent = nullptr);
    ~System() override;

    bool background() const { return m_background; }
    void setBackground(bool on)
    {
        if (on == m_background) return;
        m_background = on;
        Q_EMIT backgroundChanged();
    }
    bool startsHidden() const { return m_startsHidden; }
    bool backgroundInstalled() const;
    bool canWake() const { return m_canWake; }
    bool doNotDisturb() const { return m_dnd; }
    QVariantList sounds() const;
    QString playing() const { return m_playing; }
    void setPlaying(const QString &v);
    bool muted() const { return m_muted; }

    // the sound to play for a chosen one: itself if it exists, else the
    // default of the settings, else the system's alarm sound
    Q_INVOKABLE QString resolveSound(const QString &path) const;
    Q_INVOKABLE QString soundName(const QString &path) const;
    // a sound of the sound theme by its name ("complete"), empty if none
    Q_INVOKABLE QString themeSound(const QString &name) const;
    Q_INVOKABLE QString soundUrl(const QString &path) const;
    // urgency: 0 low, 1 normal, 2 critical (shown during do not disturb)
    Q_INVOKABLE uint notify(const QString &summary, const QString &body, const QString &icon, const QStringList &actions, int urgency,
                            bool resident, uint replaces = 0);
    Q_INVOKABLE void closeNotification(uint id);
    Q_INVOKABLE void copy(const QString &text);
    Q_INVOKABLE QString clipboard() const;
    Q_INVOKABLE void applyTheme(const QString &theme);
    Q_INVOKABLE void keepAbove(QWindow *window, bool above);
    Q_INVOKABLE void activate(QWindow *window);
    // tests: answer a notification's button as the server would
    Q_INVOKABLE void invokeAction(uint id, const QString &action) { Q_EMIT notificationAction(id, action); }

    // arms the wake-up timer at the earliest of these (ms since 1970, 0: none)
    void arm(const QList<qint64> &dues);

Q_SIGNALS:
    void doNotDisturbChanged();
    void playingChanged();
    void backgroundChanged();
    void notificationAction(uint id, const QString &action);
    void notificationClosed(uint id);

private Q_SLOTS:
    void onActionInvoked(uint id, const QString &action);
    void onClosed(uint id, uint reason);

private:
    void readDoNotDisturb();
    void wakeFired();
    void runKWinScript(const QString &code);

    bool m_background;
    const bool m_startsHidden;
    bool m_muted;
    bool m_canWake = false;
    bool m_dnd = false;
    QString m_playing;
    KConfigWatcher::Ptr m_watcher;
    int m_timerFd = -1;
    QSocketNotifier *m_notifier = nullptr;
    qint64 m_wakeAt = 0;
    int m_scriptCount = 0;
    uint m_fakeId = 0;
};

// on the session bus as org.kde.rebreeze.clock /Clock: a second start
// brings the running clock's window up instead of starting another
class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Clock")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &token, const QString &page);
    // a clock window is open and the background part was asked for: keep running when it closes
    Q_SCRIPTABLE void background();
Q_SIGNALS:
    void activateRequested(const QString &page);
    void backgroundRequested();
};
