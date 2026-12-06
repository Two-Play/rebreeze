/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "pointer.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDBusVariant>

using namespace Qt::StringLiterals;

namespace
{
// KWin; tests can point it at a stand-in with REBREEZE_INPUT_SERVICE
const QString service = qEnvironmentVariableIsSet("REBREEZE_INPUT_SERVICE") ? qEnvironmentVariable("REBREEZE_INPUT_SERVICE") : u"org.kde.KWin"_s;
const QString root = u"/org/kde/KWin/InputDevice"_s;
const QString deviceIface = u"org.kde.KWin.InputDevice"_s;
const QString propsIface = u"org.freedesktop.DBus.Properties"_s;

QVariant read(const QString &sysName, const QString &prop)
{
    QDBusInterface props(service, root + u'/' + sysName, propsIface);
    const QDBusReply<QDBusVariant> reply = props.call(u"Get"_s, deviceIface, prop);
    return reply.isValid() ? reply.value().variant() : QVariant();
}
}

Pointer::Pointer(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(service, root, u"org.kde.KWin.InputDeviceManager"_s, u"deviceAdded"_s, this, SLOT(refresh()));
    bus.connect(service, root, u"org.kde.KWin.InputDeviceManager"_s, u"deviceRemoved"_s, this, SLOT(refresh()));
    refresh();
}

void Pointer::refresh()
{
    m_mice.clear();
    m_touchpads.clear();
    m_miceInfo.clear();
    m_touchpadsInfo.clear();

    QDBusInterface manager(service, root, u"org.kde.KWin.InputDeviceManager"_s);
    const QDBusReply<QStringList> reply = manager.call(u"ListPointers"_s);
    const QStringList pointers = reply.isValid() ? reply.value() : QStringList();
    for (const QString &sys : pointers) {
        const QString name = read(sys, u"name"_s).toString();
        const QVariantMap info{{u"name"_s, name}, {u"sysName"_s, sys}};
        if (read(sys, u"touchpad"_s).toBool()) {
            // game controllers (e.g. the DualSense) also report a touchpad
            if (name.contains(u"Controller"_s, Qt::CaseInsensitive)) {
                continue;
            }
            m_touchpads << sys;
            m_touchpadsInfo << info;
        } else if (read(sys, u"supportsPointerAcceleration"_s).toBool() && !read(sys, u"isVirtual"_s).toBool()) {
            // real mice; extra pointer nodes of keyboards and mice ("… Keyboard",
            // "… Consumer Control") cannot be configured and are left out
            m_mice << sys;
            m_miceInfo << info;
        }
    }
    ++m_revision;
    Q_EMIT changed();
}

QStringList Pointer::devices(const QString &kind) const
{
    return kind == u"touchpad" ? m_touchpads : m_mice;
}

QVariantList Pointer::mice() const
{
    return m_miceInfo;
}

QVariantList Pointer::touchpads() const
{
    return m_touchpadsInfo;
}

int Pointer::revision() const
{
    return m_revision;
}

QVariant Pointer::get(const QString &kind, const QString &prop) const
{
    const QStringList devs = devices(kind);
    return devs.isEmpty() ? QVariant() : read(devs.first(), prop);
}

bool Pointer::supports(const QString &kind, const QString &supportsProp) const
{
    const QStringList devs = devices(kind);
    return std::any_of(devs.cbegin(), devs.cend(), [&](const QString &sys) {
        return read(sys, supportsProp).toBool();
    });
}

void Pointer::set(const QString &kind, const QString &prop, const QVariant &value)
{
    for (const QString &sys : devices(kind)) {
        QDBusInterface props(service, root + u'/' + sys, propsIface);
        props.call(u"Set"_s, deviceIface, prop, QVariant::fromValue(QDBusVariant(value)));
    }
    ++m_revision;
    Q_EMIT changed();
}
