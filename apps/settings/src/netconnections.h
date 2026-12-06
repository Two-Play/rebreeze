/*
    The saved network connections of NetworkManager, for the connection
    editor of the "Network" page: list, read (with the stored secrets),
    change, add, remove, activate, import and export, all over NetworkManager's
    D-Bus interface (Settings / Settings.Connection), like plasma-nm does.

    NetworkManager keeps a connection as nested maps (a{sa{sv}}) with
    exact D-Bus types (ay, au, aa{sv}, …) that QML cannot express. QML
    gets and gives plain values ({"802-11-wireless": {ssid: "Home", …}});
    this class keeps the typed map of the connection being edited and
    converts every change back to the type NetworkManager expects.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariant>

class NetConnections : public QObject
{
    Q_OBJECT
    // [{path, uuid, id, type, iface, autoconnect, timestamp, vpnType,
    //   master, slaveType, active, state}], sorted by kind and name
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)
    // network devices: [{path, iface, type, hw, managed}]
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    // VPN plugins of NetworkManager: [{service, name}]
    Q_PROPERTY(QVariantList vpnPlugins READ vpnPlugins CONSTANT)
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    // the last error message of a change ("" after a success)
    Q_PROPERTY(QString lastError READ lastError NOTIFY finished)
public:
    explicit NetConnections(QObject *parent = nullptr);

    QVariantList list() const;
    QVariantList devices() const;
    QVariantList vpnPlugins() const;
    int revision() const;
    QString lastError() const;

    // the settings of a saved connection in plain values, secrets included
    // ({setting: {key: value}}); also remembers the typed original
    Q_INVOKABLE QVariantMap load(const QString &path);
    // change keys: {setting: {key: value | null}}, a setting null removes
    // it, {setting: {__replace: true, …}} replaces it whole; asynchronous (may ask for a password), finished() when done
    Q_INVOKABLE void update(const QString &path, const QVariantMap &changes);
    // a new connection from plain values; uuid is added when missing;
    // finished(op "add", ok, path)
    Q_INVOKABLE void add(const QVariantMap &settings);
    Q_INVOKABLE void remove(const QString &path);
    Q_INVOKABLE void activate(const QString &path);
    Q_INVOKABLE void deactivate(const QString &path);
    // .ovpn / WireGuard .conf / other VPN files (nmcli import);
    // finished("import", ok, message)
    Q_INVOKABLE void importVpn(const QString &file);
    // VPN (through its plugin) or WireGuard (.conf written here); returns
    // "" or an error
    Q_INVOKABLE QString exportTo(const QString &path, const QString &file);
    Q_INVOKABLE QString newUuid() const;
    Q_INVOKABLE QString userName() const;
    Q_INVOKABLE void refresh();
    // how a value would be sent to NetworkManager: "<D-Bus signature> <value>"
    // (bytes in hex); nothing is sent. For checks of the editor.
    Q_INVOKABLE QString wireForm(const QString &setting, const QString &key, const QVariant &value) const;

Q_SIGNALS:
    void changed();
    void finished(const QString &op, bool ok, const QString &detail);

private Q_SLOTS:
    void scheduleRefresh();

private:
    void doRefresh();
    void callAsync(const QString &op, const QString &path, const QString &iface, const QString &method, const QVariantList &args);

    QVariantList m_list;
    QVariantList m_devices;
    // typed settings of loaded connections, by path
    QHash<QString, QVariantMap> m_typed;
    QString m_lastError;
    QTimer m_refresh;
    int m_revision = 0;
};
