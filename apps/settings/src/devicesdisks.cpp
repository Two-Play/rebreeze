/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "devicesdisks.h"
#include "registry.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QTimer>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DevicesDisks)

namespace
{
const QString service = u"org.kde.kded6"_s;
const QString root = u"/modules/smart/devices"_s;
const QString iface = u"org.kde.kded.smart.Device"_s;
}

DevicesDisks::DevicesDisks(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    // any change of a drive or the list (empty path: all objects)
    bus.connect(service, QString(), u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this, SLOT(changedLater()));
    bus.connect(service, root, u"org.freedesktop.DBus.ObjectManager"_s, u"InterfacesAdded"_s, this, SLOT(changedLater()));
    bus.connect(service, root, u"org.freedesktop.DBus.ObjectManager"_s, u"InterfacesRemoved"_s, this, SLOT(changedLater()));
    refresh();
}

void DevicesDisks::changedLater()
{
    // several signals come at once: read once
    if (m_pending) return;
    m_pending = true;
    QTimer::singleShot(200, this, [this] {
        m_pending = false;
        refresh();
    });
}

void DevicesDisks::refresh()
{
    m_drives.clear();
    auto bus = QDBusConnection::sessionBus();
    // do not start kded just to ask (it would start all its modules)
    m_valid = bus.interface() && bus.interface()->isServiceRegistered(service);
    if (m_valid) {
        QDBusMessage msg = QDBusMessage::createMethodCall(service, root, u"org.freedesktop.DBus.ObjectManager"_s, u"GetManagedObjects"_s);
        const QDBusMessage reply = bus.call(msg, QDBus::Block, 5000);
        m_valid = reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty();
        if (m_valid) {
            // a{oa{sa{sv}}}
            const QDBusArgument arg = reply.arguments().first().value<QDBusArgument>();
            arg.beginMap();
            while (!arg.atEnd()) {
                QDBusObjectPath path;
                QMap<QString, QVariantMap> ifaces;
                arg.beginMapEntry();
                arg >> path;
                arg.beginMap();
                while (!arg.atEnd()) {
                    QString name;
                    QVariantMap props;
                    arg.beginMapEntry();
                    arg >> name >> props;
                    arg.endMapEntry();
                    ifaces.insert(name, props);
                }
                arg.endMap();
                arg.endMapEntry();
                if (!ifaces.contains(iface)) continue;
                const QVariantMap p = ifaces.value(iface);
                QStringList instabilities;
                const QVariant inst = p.value(u"instabilities"_s);
                if (inst.canConvert<QDBusArgument>()) inst.value<QDBusArgument>() >> instabilities;
                else instabilities = inst.toStringList();
                m_drives << QVariantMap{{u"object"_s, path.path()},
                                        {u"product"_s, p.value(u"product"_s).toString()},
                                        {u"path"_s, p.value(u"path"_s).toString()},
                                        {u"failed"_s, p.value(u"failed"_s).toBool()},
                                        {u"instabilities"_s, instabilities},
                                        {u"ignore"_s, p.value(u"ignore"_s).toBool()},
                                        {u"report"_s, p.value(u"advancedReport"_s).toString()}};
            }
            arg.endMap();
        }
    }
    std::sort(m_drives.begin(), m_drives.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"path"_s).toString() < b.toMap().value(u"path"_s).toString();
    });
    Q_EMIT drivesChanged();
}

void DevicesDisks::setMonitored(const QString &object, bool monitored)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, object, u"org.freedesktop.DBus.Properties"_s, u"Set"_s);
    msg.setArguments({iface, u"ignore"_s, QVariant::fromValue(QDBusVariant(!monitored))});
    QDBusConnection::sessionBus().call(msg, QDBus::Block, 5000);
    refresh();
}
