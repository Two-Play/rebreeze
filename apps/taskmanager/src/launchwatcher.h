/*
    Tells the user when an app from the start menu could not be started,
    like Windows shows an error box. Runs in the watcher process
    (rebreeze-taskmanager --watch).

    Plasma starts apps as systemd user services; when the program is
    missing or quits right away, systemd only writes that to the journal.
    This listens to systemd's PropertiesChanged signals of app-*.service
    units and shows a notification when one fails shortly after its start
    (see LaunchFailure). "Details" opens a small window with the unit's
    last journal lines (rebreeze-taskmanager --launch-details).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "appinfo.h"
#include "launchfailure.h"

#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QVariantMap>

class LaunchWatcher : public QObject
{
    Q_OBJECT
public:
    explicit LaunchWatcher(QObject *parent = nullptr);

    // the window behind "Details" (its own process, with QApplication)
    static int showDetails(const QString &unit, const QString &title, const QString &message, const LaunchFailure::Exit &exit);

private Q_SLOTS:
    void propertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated, const QDBusMessage &msg);
    void actionInvoked(uint id, const QString &action);
    void activationToken(uint id, const QString &token);
    void notificationClosed(uint id, uint reason);

private:
    struct Shown {
        QString unit, desktopId, title, message;
        LaunchFailure::Exit exit;
        LaunchFailure::Hint hint = LaunchFailure::Hint::None;
    };
    void failed(const QString &unit, const LaunchFailure::Exit &exit);
    void notify(const QString &unit, const LaunchFailure::Exit &exit, LaunchFailure::Reason reason, LaunchFailure::Hint hint);
    void showMessage(const QString &title, const QString &body, const QString &icon);
    // the fix of a hint, then the app again
    void fix(const Shown &shown);

    AppInfo m_apps;
    // last Service properties of app units, by object path (they come
    // just before the unit's ActiveState change)
    QHash<QString, LaunchFailure::Exit> m_exits;
    // failed units already looked at (systemd repeats the state)
    QSet<QString> m_handled;
    QHash<uint, Shown> m_shown;
    QHash<uint, QString> m_tokens;
};
