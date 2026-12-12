/*
    How updates are done: the settings shared with Discover and the
    settings page, and what an update needs afterwards (a restart of the
    computer, of the session or of an app).

    The configuration lives where Plasma keeps it, so Discover, the KDE
    module, the settings app and the store agree:

      PlasmaDiscoverUpdates [Global]
        UseUnattendedUpdates           automatic updates (Discover)
        RequiredNotificationInterval   how often to check, in seconds;
                                       -1 = never (Discover)
        LastUnattendedTrigger          Discover's last automatic run
      discoverrc [Software]
        UseOfflineUpdates              system updates at the next restart
                                       (Discover; Fedora's default is true)

    and what Discover has no key for, in a group of its own:

      PlasmaDiscoverUpdates [ReBreeze]
        SystemPackages=true            automatic updates for packages
        Flatpaks=true                  … and for Flatpaks
        CheckTime=10:00                time of day for the regular check
        Automatic=install|download     download only, or also install
        Apply=now|restart|ask          when system updates are installed
                                       (kept in step with UseOfflineUpdates)
        MeteredDownloads=false         download on metered connections
        PausedUntil=2026-12-24         no automatic updates until then
        Notifications=true
        SecurityOnly=false             notify only for security updates
      PlasmaDiscoverUpdates [ReBreezeState]   written by the store
        LastCheck, LastInstall         ISO date and time
        RestartNeeded=system|session   after updates installed at once …
        RestartBoot, RestartSession    … valid for this boot / session

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDate>
#include <QDateTime>
#include <QString>
#include <QTime>
#include <QVariantMap>

namespace UpdatePolicy
{
struct Settings {
    bool automatic = false;
    bool packages = true;
    bool flatpaks = true;
    int interval = 86400; // seconds, -1 = never
    QTime time = QTime(10, 0);
    bool install = true; // false: download only
    QString apply = QStringLiteral("restart"); // now, restart, ask
    bool meteredDownloads = false;
    QDate pausedUntil;
    bool notifications = true;
    bool securityOnly = false;

    bool paused(const QDate &today = QDate::currentDate()) const { return pausedUntil.isValid() && today <= pausedUntil; }
};

Settings read();
// image based (Silverblue, Kinoite): system updates always at the restart
bool atomic();

// restart levels, from nothing to the whole computer
enum Level { None = 0, App = 1, Session = 2, System = 3 };
QString levelName(int level);
int levelOf(const QString &name);

// what one update needs once it is installed: {level ("none", "app",
// "session", "system"), reason}. kind "package" or "flatpak"; name the
// package name or the Flatpak id; pkRestart PackageKit's restart enum
// (0 unknown, 1 none, 2 application, 3 session, 4 system, 5 security
// session, 6 security system); running: the app is open right now.
QVariantMap classify(const QString &kind, const QString &name, uint pkRestart, bool running);

// the state the store writes for the settings page and the tray
void recordCheck(const QDateTime &when = QDateTime::currentDateTime());
void recordInstall(const QDateTime &when = QDateTime::currentDateTime());
// after updates installed at once: what they still need ("" clears it)
void recordRestart(const QString &level);
// that restart, while it is still due (same boot, same session): "", "session" or "system"
QString restartNeeded();
QDateTime lastCheck();
QDateTime lastInstall();
QString bootId();

// when the next regular check is due after the last one (invalid: never)
QDateTime nextCheck(const Settings &s, const QDateTime &last, const QDateTime &now = QDateTime::currentDateTime());
// what an automatic run does now: {run (bool), why ("never", "off",
// "paused", "metered", "" when it runs), packages, flatpaks, install,
// offline}; metered: the connection is metered now
QVariantMap automaticPlan(const Settings &s, bool metered, const QDate &today = QDate::currentDate());
}
