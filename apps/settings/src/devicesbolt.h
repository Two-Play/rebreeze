/*
    Thunderbolt for the "Thunderbolt" page (replaces kcm_bolt): the
    devices boltd knows, allowing one once or always (enrolling it, like
    the KDE module), taking the trust back (forgetting it), and turning
    Thunderbolt authorization on or off (AuthMode). All through boltd on
    the system bus; polkit asks for a password where needed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class DevicesBolt : public QObject
{
    Q_OBJECT
    // boltd runs
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // "enabled" or "disabled"
    Q_PROPERTY(QString authMode READ authMode NOTIFY changed)
    // "none", "dponly", "user", "secure", "usbonly", "unknown"
    Q_PROPERTY(QString securityLevel READ securityLevel NOTIFY changed)
    // [{object, uid, name, vendor, type, status, stored, policy, label,
    //   connectTime, authorizeTime, storeTime (ms since 1970, 0 = never),
    //   generation}] without the computer itself (hosts)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
public:
    explicit DevicesBolt(QObject *parent = nullptr);

    bool available() const { return m_available; }
    QString authMode() const { return m_authMode; }
    QString securityLevel() const { return m_securityLevel; }
    QVariantList devices() const { return m_devices; }
    bool busy() const { return m_busy > 0; }

    Q_INVOKABLE void refresh();
    // allow a connected device until it is unplugged
    Q_INVOKABLE void authorize(const QString &uid);
    // allow it now and every time it is plugged in
    Q_INVOKABLE void trust(const QString &uid);
    // take the trust back (it needs allowing again next time)
    Q_INVOKABLE void forget(const QString &uid);
    Q_INVOKABLE void setAuthEnabled(bool enabled);

Q_SIGNALS:
    void changed();
    // the answer of a change ("" = done)
    void done(const QString &action, const QString &error);

private Q_SLOTS:
    void changedLater();

private:
    void call(const QString &action, const QString &path, const QString &iface, const QString &method, const QVariantList &args);
    bool m_available = false;
    QString m_authMode;
    QString m_securityLevel;
    QVariantList m_devices;
    int m_busy = 0;
    bool m_pending = false;
};
