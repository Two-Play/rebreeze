/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "devicesbolt.h"
#include "registry.h"

#include <KLocalizedString>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusVariant>
#include <QTimer>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DevicesBolt)

namespace
{
const QString service = u"org.freedesktop.bolt"_s;
const QString managerPath = u"/org/freedesktop/bolt"_s;
const QString managerIface = u"org.freedesktop.bolt1.Manager"_s;
const QString deviceIface = u"org.freedesktop.bolt1.Device"_s;

QVariantMap allProps(const QString &path, const QString &iface)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"GetAll"_s);
    msg << iface;
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    QVariantMap out;
    reply.arguments().first().value<QDBusArgument>() >> out;
    return out;
}

// boltd's times are seconds since 1970
qint64 ms(const QVariant &v)
{
    return qint64(v.toULongLong()) * 1000;
}
}

DevicesBolt::DevicesBolt(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::systemBus();
    bus.connect(service, managerPath, managerIface, u"DeviceAdded"_s, this, SLOT(changedLater()));
    bus.connect(service, managerPath, managerIface, u"DeviceRemoved"_s, this, SLOT(changedLater()));
    bus.connect(service, QString(), u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this, SLOT(changedLater()));
    refresh();
}

void DevicesBolt::changedLater()
{
    if (m_pending) return;
    m_pending = true;
    QTimer::singleShot(200, this, [this] {
        m_pending = false;
        refresh();
    });
}

void DevicesBolt::refresh()
{
    m_devices.clear();
    const QVariantMap manager = allProps(managerPath, managerIface);
    m_available = !manager.isEmpty();
    m_authMode = manager.value(u"AuthMode"_s).toString();
    m_securityLevel = manager.value(u"SecurityLevel"_s).toString();
    if (m_available) {
        QDBusMessage msg = QDBusMessage::createMethodCall(service, managerPath, managerIface, u"ListDevices"_s);
        const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 3000);
        QList<QDBusObjectPath> paths;
        if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty())
            reply.arguments().first().value<QDBusArgument>() >> paths;
        for (const QDBusObjectPath &p : std::as_const(paths)) {
            const QVariantMap d = allProps(p.path(), deviceIface);
            // the computer's own controller is not something to allow
            if (d.isEmpty() || d.value(u"Type"_s).toString() == u"host") continue;
            m_devices << QVariantMap{{u"object"_s, p.path()},
                                     {u"uid"_s, d.value(u"Uid"_s)},
                                     {u"name"_s, d.value(u"Name"_s)},
                                     {u"vendor"_s, d.value(u"Vendor"_s)},
                                     {u"type"_s, d.value(u"Type"_s)},
                                     {u"status"_s, d.value(u"Status"_s)},
                                     {u"stored"_s, d.value(u"Stored"_s).toBool()},
                                     {u"policy"_s, d.value(u"Policy"_s)},
                                     {u"label"_s, d.value(u"Label"_s)},
                                     {u"generation"_s, d.value(u"Generation"_s).toUInt()},
                                     {u"connectTime"_s, ms(d.value(u"ConnectTime"_s))},
                                     {u"authorizeTime"_s, ms(d.value(u"AuthorizeTime"_s))},
                                     {u"storeTime"_s, ms(d.value(u"StoreTime"_s))}};
        }
    }
    Q_EMIT changed();
}

void DevicesBolt::call(const QString &action, const QString &path, const QString &iface, const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, iface, method);
    msg.setArguments(args);
    msg.setInteractiveAuthorizationAllowed(true);
    ++m_busy;
    Q_EMIT changed();
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, action] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        --m_busy;
        refresh();
        Q_EMIT done(action, reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage() : QString());
    });
}

void DevicesBolt::authorize(const QString &uid)
{
    for (const QVariant &d : std::as_const(m_devices)) {
        const QVariantMap m = d.toMap();
        if (m.value(u"uid"_s).toString() == uid) {
            call(u"authorize"_s, m.value(u"object"_s).toString(), deviceIface, u"Authorize"_s, {QString()});
            return;
        }
    }
}

void DevicesBolt::trust(const QString &uid)
{
    // like the KDE module: default policy, authorised at boot, no key
    call(u"trust"_s, managerPath, managerIface, u"EnrollDevice"_s, {uid, u"default"_s, u"boot|nokey"_s});
}

void DevicesBolt::forget(const QString &uid)
{
    call(u"forget"_s, managerPath, managerIface, u"ForgetDevice"_s, {uid});
}

void DevicesBolt::setAuthEnabled(bool enabled)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, managerPath, u"org.freedesktop.DBus.Properties"_s, u"Set"_s);
    msg.setArguments({managerIface, u"AuthMode"_s, QVariant::fromValue(QDBusVariant(enabled ? u"enabled"_s : u"disabled"_s))});
    msg.setInteractiveAuthorizationAllowed(true);
    ++m_busy;
    Q_EMIT changed();
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        --m_busy;
        refresh();
        Q_EMIT done(u"authmode"_s, reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage() : QString());
    });
}
