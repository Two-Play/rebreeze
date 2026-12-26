/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "inputdevices.h"
#include "registry.h"
#include "testhooks.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDir>
#include <QRectF>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(InputDevices)

namespace
{
// KWin; tests can point it at a stand-in with REBREEZE_INPUT_SERVICE (test
// build only, testhooks.h)
const QString testService = TEST_ENV("REBREEZE_INPUT_SERVICE");
const QString service = !testService.isEmpty() ? testService : u"org.kde.KWin"_s;
const QString root = u"/org/kde/KWin/InputDevice"_s;
const QString managerIface = u"org.kde.KWin.InputDeviceManager"_s;
const QString deviceIface = u"org.kde.KWin.InputDevice"_s;
const QString propsIface = u"org.freedesktop.DBus.Properties"_s;

// structs arrive as QDBusArgument; QML gets plain lists of numbers
QVariant plain(const QVariant &value)
{
    if (value.userType() != qMetaTypeId<QDBusArgument>()) {
        return value;
    }
    const auto arg = value.value<QDBusArgument>();
    QVariantList out;
    if (arg.currentType() == QDBusArgument::StructureType) {
        arg.beginStructure();
        while (!arg.atEnd()) {
            double d = 0;
            arg >> d;
            out << d;
        }
        arg.endStructure();
    }
    return out;
}

QString kindOf(const QVariantMap &p)
{
    if (p.value(u"tabletTool"_s).toBool()) {
        return u"pen"_s;
    }
    if (p.value(u"tabletPad"_s).toBool()) {
        return u"pad"_s;
    }
    if (p.value(u"touch"_s).toBool()) {
        return u"touch"_s;
    }
    if (p.value(u"touchpad"_s).toBool()) {
        return u"touchpad"_s;
    }
    // real mice; the extra pointer nodes of keyboards and mice ("… Consumer
    // Control") have nothing to configure
    if (p.value(u"pointer"_s).toBool() && p.value(u"supportsPointerAcceleration"_s).toBool() && !p.value(u"isVirtual"_s).toBool()) {
        return u"mouse"_s;
    }
    if (p.value(u"keyboard"_s).toBool() && p.value(u"alphaNumericKeyboard"_s).toBool()) {
        return u"keyboard"_s;
    }
    return u"other"_s;
}
}

InputDevices::InputDevices(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(service, root, managerIface, u"deviceAdded"_s, this, SLOT(deviceListChanged()));
    bus.connect(service, root, managerIface, u"deviceRemoved"_s, this, SLOT(deviceListChanged()));
    refresh();
}

void InputDevices::deviceListChanged()
{
    refresh();
}

void InputDevices::load(const QString &sysName)
{
    QDBusInterface props(service, root + u'/' + sysName, propsIface);
    const QDBusReply<QVariantMap> reply = props.call(u"GetAll"_s, deviceIface);
    if (!reply.isValid()) {
        m_props.remove(sysName);
        return;
    }
    QVariantMap map;
    const QVariantMap raw = reply.value();
    for (auto it = raw.cbegin(); it != raw.cend(); ++it) {
        map.insert(it.key(), plain(it.value()));
    }
    m_props.insert(sysName, map);
}

void InputDevices::refresh()
{
    QDBusInterface manager(service, root, managerIface);
    const QVariant names = manager.property("devicesSysNames");
    m_order = names.toStringList();
    m_props.clear();
    for (const QString &sys : std::as_const(m_order)) {
        load(sys);
    }
    ++m_revision;
    Q_EMIT changed();
}

QVariantList InputDevices::devices() const
{
    QVariantList out;
    for (const QString &sys : m_order) {
        const QVariantMap p = m_props.value(sys);
        if (p.isEmpty()) {
            continue;
        }
        out << QVariantMap{
            {u"sysName"_s, sys},
            {u"name"_s, p.value(u"name"_s)},
            {u"kind"_s, kindOf(p)},
            {u"group"_s, p.value(u"deviceGroupId"_s)},
        };
    }
    return out;
}

QVariantList InputDevices::ofKind(const QString &kind) const
{
    QVariantList out;
    const QVariantList all = devices();
    for (const QVariant &d : all) {
        if (d.toMap().value(u"kind"_s).toString() == kind) {
            out << d;
        }
    }
    return out;
}

int InputDevices::revision() const
{
    return m_revision;
}

QVariant InputDevices::get(const QString &sysName, const QString &prop) const
{
    return m_props.value(sysName).value(prop);
}

bool InputDevices::set(const QString &sysName, const QString &prop, const QVariant &value)
{
    // the D-Bus type must match KWin's property exactly, so the value is
    // converted to the type KWin reported for it
    const QVariant current = m_props.value(sysName).value(prop);
    QVariant typed = value;
    switch (current.userType()) {
    case QMetaType::Bool:
        typed = value.toBool();
        break;
    case QMetaType::Double:
        typed = value.toDouble();
        break;
    case QMetaType::UInt:
        typed = value.toUInt();
        break;
    case QMetaType::Int:
        typed = value.toInt();
        break;
    case QMetaType::QString:
        typed = value.toString();
        break;
    default:
        break;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(service, root + u'/' + sysName, propsIface, u"Set"_s);
    msg << deviceIface << prop << QVariant::fromValue(QDBusVariant(typed));
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg);
    load(sysName);
    ++m_revision;
    Q_EMIT changed();
    return reply.type() != QDBusMessage::ErrorMessage;
}

bool InputDevices::setArea(const QString &sysName, const QString &prop, double x, double y, double width, double height)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, root + u'/' + sysName, propsIface, u"Set"_s);
    msg << deviceIface << prop << QVariant::fromValue(QDBusVariant(QVariant::fromValue(QRectF(x, y, width, height))));
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg);
    load(sysName);
    ++m_revision;
    Q_EMIT changed();
    return reply.type() != QDBusMessage::ErrorMessage;
}

QStringList InputDevices::folders(const QString &path, const QString &pattern) const
{
    return QDir(path).entryList({pattern}, QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
}
