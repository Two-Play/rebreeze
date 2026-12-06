/*
    Storage devices for the "Removable media" and "Device actions" pages:

    - automounting per device, kept like KDE's module in
      kded_device_automounterrc, group [Devices][<UDI>] (the UDI is the
      UDisks2 object path Solid uses; it contains slashes, so Sys.read's
      nested groups cannot reach it);
    - Solid device actions: the .desktop files in solid/actions that offer
      "Open with …" when a device is plugged in. Changing a system action
      writes a copy to ~/.local/share/solid/actions, like KDE's module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class NetDevices : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit NetDevices(QObject *parent = nullptr);
    int revision() const;

    // known and attached volumes: [{udi, name, icon, attached, known,
    // login, attach, everMounted}]
    Q_INVOKABLE QVariantList automountDevices() const;
    // which: "login" or "attach"
    Q_INVOKABLE void setAutomount(const QString &udi, const QString &which, bool on);
    // forget a device (remove what is remembered about it)
    Q_INVOKABLE void forget(const QString &udi);

    // device actions: [{id (file name), action, name, icon, exec, predicate,
    // local, system}], one per action of a file
    Q_INVOKABLE QVariantList actions() const;
    // change one: {name, icon, exec, predicate}; returns "" or an error
    Q_INVOKABLE QString saveAction(const QString &id, const QString &action, const QVariantMap &values);
    // a new action file; returns its id
    Q_INVOKABLE QString addAction(const QVariantMap &values);
    // remove the own copy (a system action comes back as it was)
    Q_INVOKABLE void removeAction(const QString &id);
    // what a predicate can test: [{type, props: [{id, name}]}]
    Q_INVOKABLE QVariantList deviceTypes() const;

Q_SIGNALS:
    void changed();

private:
    QString localDir() const;
    int m_revision = 0;
};
