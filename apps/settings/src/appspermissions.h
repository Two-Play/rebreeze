/*
    App permissions as KDE's "Application Permissions" module handles
    them:
    - Flatpak: what an app asks for (its metadata: [Context], bus
      policies, environment) and the user's overrides on top, written to
      $XDG_DATA_HOME/flatpak/overrides/<app> (the file `flatpak override
      --user` writes). System overrides (/var/lib/flatpak/overrides) and
      the user's global override are read and shown, not changed.
    - Portal permissions in the permission store of xdg-desktop-portal
      (org.freedesktop.impl.portal.PermissionStore on the session bus):
      notifications, background, camera, location, screenshots, wallpaper,
      game mode, real time, inhibiting, remote control, and the kept
      screen sharing and remote desktop sessions.
    - Snap: the interfaces of a snap through the snap command, if snapd
      is installed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class AppsPermissions : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit AppsPermissions(QObject *parent = nullptr);
    int revision() const { return m_revision; }

    // installed Flatpak apps: [{id, name, icon, installation, path}]
    Q_INVOKABLE QVariantList flatpakApps() const;
    // apps that are not Flatpaks but have portal permissions: [{id, name, icon}]
    Q_INVOKABLE QVariantList otherApps() const;
    // the permissions of a Flatpak app:
    // {base: {shared, sockets, devices, features, filesystems, persistent:
    //   [..], session: {name: policy}, system: {..}, environment: {..}},
    //  override: the same for the user's override, system: the same for
    //  the system's override, global: the user's global override}
    Q_INVOKABLE QVariantMap flatpak(const QString &appId) const;
    // a list entry of [Context] ("shared", "network"): state 1 allow,
    // 0 deny, -1 as the app asks
    Q_INVOKABLE void setContext(const QString &appId, const QString &key, const QString &item, int state);
    // a file system entry ("home", "~/Games", "xdg-download"): mode "rw",
    // "ro", "create", "deny" or "" (as the app asks)
    Q_INVOKABLE void setFilesystem(const QString &appId, const QString &path, const QString &mode);
    // a bus name policy ("talk", "own", "see", "none", "" = as the app asks)
    Q_INVOKABLE void setBus(const QString &appId, bool system, const QString &name, const QString &policy);
    // an environment variable (null = as the app asks)
    Q_INVOKABLE void setEnvironment(const QString &appId, const QString &name, const QVariant &value);
    // forget all overrides of the user for an app
    Q_INVOKABLE void resetFlatpak(const QString &appId);
    Q_INVOKABLE QString overrideFile(const QString &appId) const;

    // portal permissions: the list for an app, or [] when not set
    Q_INVOKABLE QStringList portal(const QString &table, const QString &id, const QString &appId) const;
    Q_INVOKABLE void setPortal(const QString &table, const QString &id, const QString &appId, const QStringList &permissions);
    Q_INVOKABLE void resetPortal(const QString &table, const QString &id, const QString &appId);
    // kept sessions of a table ("screencast", "remote-desktop",
    // "input-capture") for an app: [id]
    Q_INVOKABLE QStringList sessions(const QString &table, const QString &appId) const;
    Q_INVOKABLE void revokeSession(const QString &table, const QString &id, const QString &appId);

    // snaps (if snapd is there): [{name, title}] and their connections:
    // [{interface, plug, slot, connected, manual}]
    Q_INVOKABLE bool hasSnap() const;
    Q_INVOKABLE QVariantList snaps() const;
    Q_INVOKABLE QVariantList snapConnections(const QString &snap) const;
    // connect or disconnect a plug ("snap:plug"); snapd may ask for a password
    Q_INVOKABLE void setSnapConnection(const QString &plug, bool connected);

Q_SIGNALS:
    void changed();
    // snap (dis)connect did not work: the interface (plug) and what snap said
    void snapFailed(const QString &plug, const QString &error);

private:
    void bump();
    int m_revision = 0;
};
