/*
    Backend of the own page "Keyboard shortcuts" (replaces kcm_keys):
    every global shortcut of kglobalaccel, the common shortcuts of all
    apps (copy, paste, … in kdeglobals), shortcuts that start an app or a
    command, and shortcut schemes (import and export, .kksrc files).

    In QML: DeskShortcuts (import ReBreeze.Settings).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantList>

class DeskShortcuts : public QObject
{
    Q_OBJECT
public:
    explicit DeskShortcuts(QObject *parent = nullptr);

    // all shortcut groups: [{id, name, icon, type, active, exec}]; type is
    // "app", "command", "system" or "common" (the common ones have ids
    // "@common/<category>")
    Q_INVOKABLE QVariantList components() const;
    // all actions: [{component, action, name, keys, defaults}]; keys as
    // portable text ("Meta+E")
    Q_INVOKABLE QVariantList actions() const;
    // set the keys of an action ([] = none); common ones go to kdeglobals
    Q_INVOKABLE bool setKeys(const QString &component, const QString &action, const QStringList &keys);
    // makes sure an action exists before its keys are set (e.g. the switch
    // shortcut of a new activity): component and action ids and names
    Q_INVOKABLE void registerAction(const QString &component, const QString &componentName, const QString &action, const QString &actionName);

    // installed apps for the picker: [{id: "org.kde.dolphin.desktop", name, icon}]
    Q_INVOKABLE QVariantList apps() const;
    // adds the shortcuts of an app (its desktop file); returns the group id
    Q_INVOKABLE QString addApp(const QString &desktopFile);
    // a command or script that gets a shortcut of its own (like KDE: a
    // hidden desktop file "net.local.<program>.desktop"); returns the group id
    Q_INVOKABLE QString addCommand(const QString &command, const QString &name);
    Q_INVOKABLE void editCommand(const QString &component, const QString &command, const QString &name);
    // forgets all shortcuts of a group (and the file of a command)
    Q_INVOKABLE void removeComponent(const QString &component);
    // the program part of a command ("konsole -e top" → "konsole"), for a
    // name proposal
    Q_INVOKABLE QString commandName(const QString &command) const;
    // a local file path from a file dialog URL, quoted for a command line
    Q_INVOKABLE QString quotedPath(const QUrl &url) const;

    // schemes that come with KDE: [{name, path}]
    Q_INVOKABLE QVariantList schemes() const;
    // writes the shortcuts of the given groups to a .kksrc file
    Q_INVOKABLE bool exportScheme(const QUrl &file, const QStringList &components) const;
    // applies a scheme file; returns the number of changed shortcuts
    Q_INVOKABLE int importScheme(const QString &file);
    Q_INVOKABLE QString localFile(const QUrl &url) const;

Q_SIGNALS:
    void changed();
};
