/*
    What the calendar needs from the desktop:

    - notifications with buttons (org.freedesktop.Notifications): the
      ReBreeze notification service's or Plasma's, for the reminders
    - the colour theme of the window (light, dark or the system's)
    - bringing the window to the front
    - one instance: a second start hands its day or files to the running
      one (org.kde.rebreeze.calendar on the session bus)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QObject>
#include <QVariantMap>

class QWindow;

class System : public QObject
{
    Q_OBJECT
    // started as the background part (--background): no window at first,
    // and closing the window does not quit
    Q_PROPERTY(bool background READ background WRITE setBackground NOTIFY backgroundChanged)
    Q_PROPERTY(bool startsHidden READ startsHidden CONSTANT)
    // the background part is installed (calendar.sh install)
    Q_PROPERTY(bool backgroundInstalled READ backgroundInstalled CONSTANT)

public:
    explicit System(bool background, QObject *parent = nullptr);

    bool background() const { return m_background; }
    void setBackground(bool on);
    bool startsHidden() const { return m_startsHidden; }
    bool backgroundInstalled() const;

    // built with KColorScheme: the app can have a theme of its own
    Q_INVOKABLE bool canTheme() const;
    Q_INVOKABLE void applyTheme(const QString &theme);
    Q_INVOKABLE void activate(QWindow *window);
    // http, https and mailto only
    Q_INVOKABLE bool openLink(const QString &url);
    // tests: answer a notification as the server would
    Q_INVOKABLE void invokeAction(uint id, const QString &action) { onActionInvoked(id, action); }

public Q_SLOTS:
    // a reminder (Reminders::due): a notification with "Open"
    void remind(const QVariantMap &occurrence);

Q_SIGNALS:
    void backgroundChanged();
    // "Open" on a reminder: show that day
    void openRequested(const QString &day);

private Q_SLOTS:
    void onActionInvoked(uint id, const QString &action);
    void onClosed(uint id, uint reason);

private:
    void runKWinScript(const QString &code);

    bool m_background;
    const bool m_startsHidden;
    // the day each shown reminder belongs to
    QHash<uint, QString> m_shown;
    uint m_fakeId = 0;
    int m_scriptCount = 0;
};

// on the session bus as org.kde.rebreeze.calendar /Calendar: a second
// start brings the running calendar's window up instead of starting another
class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Calendar")
public:
    using QObject::QObject;
public Q_SLOTS:
    // day: "yyyy-MM-dd" or empty; files: calendar files to import
    Q_SCRIPTABLE void activate(const QString &token, const QString &day, const QStringList &files);
    // a window is open and the background part was asked for: keep running when it closes
    Q_SCRIPTABLE void background();
Q_SIGNALS:
    void activateRequested(const QString &day, const QStringList &files);
    void backgroundRequested();
};
