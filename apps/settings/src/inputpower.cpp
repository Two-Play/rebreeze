/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "inputpower.h"
#include "registry.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QDBusUnixFileDescriptor>
#include <QDataStream>
#include <QIODevice>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(InputPower)

namespace
{
const QString upower = u"org.freedesktop.UPower"_s;
const QString deviceIface = u"org.freedesktop.UPower.Device"_s;
const QString helper = u"org.kde.powerdevil.chargethresholdhelper"_s;
}

InputPower::InputPower(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::systemBus();
    bus.connect(upower, u"/org/freedesktop/UPower"_s, upower, u"DeviceAdded"_s, this, SLOT(refresh()));
    bus.connect(upower, u"/org/freedesktop/UPower"_s, upower, u"DeviceRemoved"_s, this, SLOT(refresh()));
    refresh();
}

void InputPower::refresh()
{
    m_batteries.clear();
    QDBusInterface manager(upower, u"/org/freedesktop/UPower"_s, upower, QDBusConnection::systemBus());
    const QDBusReply<QList<QDBusObjectPath>> paths = manager.call(u"EnumerateDevices"_s);
    if (paths.isValid()) {
        for (const QDBusObjectPath &p : paths.value()) {
            QDBusInterface props(upower, p.path(), u"org.freedesktop.DBus.Properties"_s, QDBusConnection::systemBus());
            const QDBusReply<QVariantMap> all = props.call(u"GetAll"_s, deviceIface);
            if (!all.isValid()) {
                continue;
            }
            const QVariantMap v = all.value();
            const uint type = v.value(u"Type"_s).toUInt();
            // 1 = line power: no battery
            if (type == 1 || !v.value(u"IsPresent"_s, true).toBool()) {
                continue;
            }
            m_batteries << QVariantMap{
                {u"path"_s, p.path()},
                {u"type"_s, type},
                {u"model"_s, v.value(u"Model"_s)},
                {u"vendor"_s, v.value(u"Vendor"_s)},
                {u"serial"_s, v.value(u"Serial"_s)},
                {u"percentage"_s, v.value(u"Percentage"_s)},
                {u"state"_s, v.value(u"State"_s)},
                {u"capacity"_s, v.value(u"Capacity"_s)},
                {u"technology"_s, v.value(u"Technology"_s)},
                {u"rechargeable"_s, v.value(u"IsRechargeable"_s)},
                {u"powerSupply"_s, v.value(u"PowerSupply"_s)},
                {u"energy"_s, v.value(u"Energy"_s)},
                {u"energyFull"_s, v.value(u"EnergyFull"_s)},
                {u"energyFullDesign"_s, v.value(u"EnergyFullDesign"_s)},
                {u"energyRate"_s, v.value(u"EnergyRate"_s)},
                {u"voltage"_s, v.value(u"Voltage"_s)},
                {u"timeToEmpty"_s, v.value(u"TimeToEmpty"_s)},
                {u"timeToFull"_s, v.value(u"TimeToFull"_s)},
            };
        }
    }
    Q_EMIT batteriesChanged();
}

QVariantList InputPower::batteries() const
{
    return m_batteries;
}

bool InputPower::busy() const
{
    return m_busy;
}

QString InputPower::error() const
{
    return m_error;
}

QVariantList InputPower::history(const QString &path, const QString &type, int seconds) const
{
    QDBusMessage msg = QDBusMessage::createMethodCall(upower, path, deviceIface, u"GetHistory"_s);
    msg << type << uint(seconds) << uint(150);
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg);
    QVariantList out;
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return out;
    }
    const auto arg = reply.arguments().constFirst().value<QDBusArgument>();
    arg.beginArray();
    while (!arg.atEnd()) {
        uint time = 0;
        double value = 0;
        uint state = 0;
        arg.beginStructure();
        arg >> time >> value >> state;
        arg.endStructure();
        if (time > 0) {
            out.prepend(QVariantMap{{u"time"_s, time}, {u"value"_s, value}});
        }
    }
    arg.endArray();
    return out;
}

void InputPower::setChargeThresholds(int start, int stop)
{
    QVariantMap args;
    if (start >= 0) {
        args.insert(u"chargeStartThreshold"_s, start);
    }
    if (stop >= 0) {
        args.insert(u"chargeStopThreshold"_s, stop);
    }
    runHelper(u"setthreshold"_s, args);
}

void InputPower::setConservationMode(bool enabled)
{
    runHelper(u"setconservationmode"_s, {{u"batteryConservationModeEnabled"_s, enabled}});
}

// KAuth's D-Bus protocol: performAction(action, caller, details, arguments);
// the helper checks the caller with polkit (which may ask for the
// password) and answers with a serialized ActionReply
void InputPower::runHelper(const QString &action, const QVariantMap &arguments)
{
    QByteArray blob;
    {
        QDataStream stream(&blob, QIODevice::WriteOnly);
        stream << arguments;
    }
    auto bus = QDBusConnection::systemBus();
    QDBusMessage msg = QDBusMessage::createMethodCall(helper, u"/"_s, u"org.kde.kf6auth"_s, u"performAction"_s);
    // the fifth argument (descriptors to pass on) must be there, even empty
    using Fds = QMap<QString, QDBusUnixFileDescriptor>;
    static const bool registered = [] {
        qDBusRegisterMetaType<Fds>();
        return true;
    }();
    Q_UNUSED(registered)
    msg << helper + u'.' + action << bus.baseService().toUtf8() << QVariantMap() << blob << QVariant::fromValue(Fds());
    m_busy = true;
    m_error.clear();
    Q_EMIT busyChanged();
    // long timeout: the user may take a while to type the password
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(msg, 5 * 60 * 1000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QByteArray> reply = *w;
        m_busy = false;
        if (reply.isError()) {
            m_error = reply.error().message();
        } else {
            QVariantMap data;
            int code = 0;
            quint32 type = 0;
            QString description;
            QDataStream stream(reply.value());
            stream >> data >> code >> type >> description;
            // ActionReply::SuccessType is 2; anything else is an error
            if (type != 2 && stream.status() == QDataStream::Ok) {
                m_error = description.isEmpty() ? QString::number(code) : description;
            }
        }
        Q_EMIT busyChanged();
        if (m_error.isEmpty()) {
            Q_EMIT chargeLimitsChanged();
        }
    });
}
