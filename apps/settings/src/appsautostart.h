/*
    What starts with the session, as KDE's "Autostart" module keeps it:
    apps and login scripts as .desktop files in ~/.config/autostart (a
    script entry has X-KDE-AutostartScript=true), logout scripts in
    ~/.config/plasma-workspace/shutdown and scripts run before the
    session starts in ~/.config/plasma-workspace/env. Every autostart
    entry runs as a systemd user unit app-<name>@autostart.service; its
    state and log come from systemctl and journalctl.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class AppsAutostart : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit AppsAutostart(QObject *parent = nullptr);
    int revision() const { return m_revision; }

    // the user's entries: [{path, file, kind ("app", "login", "logout",
    //  "prestart"), name, icon, comment, exec, enabled, executable, target}]
    Q_INVOKABLE QVariantList entries() const;
    // entries the system starts (/etc/xdg/autostart and others) that apply
    // to Plasma: [{file, path, name, icon, comment, enabled}]
    Q_INVOKABLE QVariantList systemEntries() const;
    // turn a system entry off or on: a copy in ~/.config/autostart with
    // Hidden=true, removed again when switched back on
    Q_INVOKABLE void setSystemEnabled(const QString &file, bool on);

    // add an app by its desktop id; returns the new path or ""
    Q_INVOKABLE QString addApp(const QString &desktopId);
    // add a script ("login", "logout", "prestart"); returns the path or ""
    Q_INVOKABLE QString addScript(const QString &script, const QString &kind);
    Q_INVOKABLE void remove(const QString &path);
    Q_INVOKABLE void setEnabled(const QString &path, bool on);
    Q_INVOKABLE bool makeExecutable(const QString &path);
    // properties of an app entry: {name, comment, exec, path, icon,
    //  terminal, onlyPlasma}
    Q_INVOKABLE QVariantMap properties(const QString &path) const;
    Q_INVOKABLE void setProperties(const QString &path, const QVariantMap &values);

    // systemd unit of an autostart entry (by file name)
    Q_INVOKABLE QString unitName(const QString &file) const;
    // {exists, activeState, subState, description, since, pid}
    Q_INVOKABLE QVariantMap unit(const QString &unit) const;
    Q_INVOKABLE QString logs(const QString &unit, int lines) const;
    // start or stop the unit (no password: a user unit)
    Q_INVOKABLE void startUnit(const QString &unit, bool start);

    // where the entries are kept (for tests)
    Q_INVOKABLE QString folder(const QString &kind) const;

Q_SIGNALS:
    void changed();

private:
    void bump();
    int m_revision = 0;
};
