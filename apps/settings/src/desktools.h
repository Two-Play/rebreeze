/*
    Backend of the own pages "Notifications", "Search" and "Activities"
    for what plain config reads cannot do: the apps and services that send
    notifications and their events (.notifyrc files), the search history
    of KRunner (a state file) and the private flag of activities (a
    feature of the activity manager, set over D-Bus with a variant).

    In QML: DeskTools (import ReBreeze.Settings).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantList>

class DeskTools : public QObject
{
    Q_OBJECT
public:
    explicit DeskTools(QObject *parent = nullptr);

    // ---- Notifications ----
    // apps and system services that send notifications, like KDE's module:
    // [{id, type: "app"|"service", desktopEntry, notifyRc, name, icon}];
    // id is the desktop entry for apps and the notifyrc name for services
    Q_INVOKABLE QVariantList notificationSources() const;
    // events of a notifyrc ("konsole"): [{id, name, comment, actions,
    // defaultActions, sound, defaultSound}]; actions like ["Popup", "Sound"]
    Q_INVOKABLE QVariantList notificationEvents(const QString &notifyRc) const;
    // changes one event in ~/.config/<notifyRc>.notifyrc and tells the
    // running apps (KNotification re-reads it)
    Q_INVOKABLE void setNotificationEvent(const QString &notifyRc, const QString &eventId, const QStringList &actions, const QString &sound);
    Q_INVOKABLE void resetNotificationEvents(const QString &notifyRc);
    // a sound file for a sound name or path ("" if none is found)
    Q_INVOKABLE QString soundFile(const QString &sound) const;
    // local path of a file dialog URL
    Q_INVOKABLE QString localFile(const QUrl &url) const;

    // ---- Search (KRunner) ----
    // activities that have a search history (keys of the history group)
    Q_INVOKABLE QStringList searchHistoryKeys() const;
    // forget the history of one activity, or of all with ""
    Q_INVOKABLE void clearSearchHistory(const QString &activity);

    // ---- Activities ----
    // a private activity remembers no files and apps
    Q_INVOKABLE bool activityPrivate(const QString &activity) const;
    Q_INVOKABLE void setActivityPrivate(const QString &activity, bool on);

Q_SIGNALS:
    void changed();
};
