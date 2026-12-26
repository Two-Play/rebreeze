/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "netdevices.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>
#include <KDesktopFile>

#include <QCollator>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(NetDevices)

typedef QMap<QString, QVariantMap> NetIfaceMap;
typedef QMap<QDBusObjectPath, NetIfaceMap> NetObjectMap;
Q_DECLARE_METATYPE(NetIfaceMap)
Q_DECLARE_METATYPE(NetObjectMap)

namespace
{
const QString rc = u"kded_device_automounterrc"_s;

QString sizeText(qulonglong bytes)
{
    return QLocale().formattedDataSize(qint64(bytes), 1, QLocale::DataSizeSIFormat);
}
}

NetDevices::NetDevices(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<NetIfaceMap>();
    qDBusRegisterMetaType<NetObjectMap>();
}

int NetDevices::revision() const
{
    return m_revision;
}

QVariantList NetDevices::automountDevices() const
{
    QHash<QString, QVariantMap> out;
    // attached volumes with a file system, from UDisks2 (what Solid sees)
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.UDisks2"_s, u"/org/freedesktop/UDisks2"_s,
                                                      u"org.freedesktop.DBus.ObjectManager"_s, u"GetManagedObjects"_s);
    const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 4000);
    if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
        const NetObjectMap objects = qdbus_cast<NetObjectMap>(reply.arguments().first());
        for (auto it = objects.begin(); it != objects.end(); ++it) {
            const NetIfaceMap &ifaces = it.value();
            if (!ifaces.contains(u"org.freedesktop.UDisks2.Filesystem"_s)) {
                continue;
            }
            const QVariantMap block = ifaces.value(u"org.freedesktop.UDisks2.Block"_s);
            if (block.value(u"HintIgnore"_s).toBool()) {
                continue;
            }
            const QString drivePath = block.value(u"Drive"_s).value<QDBusObjectPath>().path();
            const QVariantMap drive = objects.value(QDBusObjectPath(drivePath)).value(u"org.freedesktop.UDisks2.Drive"_s);
            const bool removable = drive.value(u"Removable"_s).toBool() || drive.value(u"MediaRemovable"_s).toBool();
            // system partitions are never mounted by the automounter
            if (block.value(u"HintSystem"_s).toBool() && !removable) {
                continue;
            }
            const QString label = block.value(u"IdLabel"_s).toString();
            const QString name = !label.isEmpty() ? label
                                                  : u"%1 %2"_s.arg(sizeText(block.value(u"Size"_s).toULongLong()),
                                                                   drive.value(u"Model"_s).toString()).trimmed();
            out.insert(it.key().path(), QVariantMap{{u"udi"_s, it.key().path()},
                                                    {u"name"_s, name},
                                                    {u"icon"_s, removable ? u"drive-removable-media"_s : u"drive-harddisk"_s},
                                                    {u"attached"_s, true}});
        }
    }
    // devices the automounter remembers
    KConfig config(rc, KConfig::SimpleConfig);
    const KConfigGroup devices(&config, u"Devices"_s);
    for (const QString &udi : devices.groupList()) {
        const KConfigGroup g = devices.group(udi);
        QVariantMap d = out.value(udi);
        d.insert(u"udi"_s, udi);
        if (!d.contains(u"name"_s) || d.value(u"name"_s).toString().isEmpty()) {
            d.insert(u"name"_s, g.readEntry("LastNameSeen", udi.section(u'/', -1)));
        }
        if (!d.contains(u"icon"_s)) {
            d.insert(u"icon"_s, g.readEntry("Icon", u"drive-removable-media"_s));
        }
        d.insert(u"attached"_s, d.value(u"attached"_s, false));
        d.insert(u"known"_s, true);
        d.insert(u"login"_s, g.readEntry("ForceLoginAutomount", false));
        d.insert(u"attach"_s, g.readEntry("ForceAttachAutomount", false));
        d.insert(u"everMounted"_s, g.readEntry("EverMounted", false));
        out.insert(udi, d);
    }
    QVariantList list;
    for (QVariantMap d : std::as_const(out)) {
        for (const char *k : {"known", "login", "attach", "everMounted"}) {
            if (!d.contains(QLatin1String(k))) {
                d.insert(QLatin1String(k), false);
            }
        }
        list << d;
    }
    QCollator collator;
    collator.setNumericMode(true);
    std::sort(list.begin(), list.end(), [&collator](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        if (x.value(u"attached"_s) != y.value(u"attached"_s)) {
            return x.value(u"attached"_s).toBool();
        }
        return collator.compare(x.value(u"name"_s).toString(), y.value(u"name"_s).toString()) < 0;
    });
    return list;
}

void NetDevices::setAutomount(const QString &udi, const QString &which, bool on)
{
    KConfig config(rc, KConfig::SimpleConfig);
    KConfigGroup g = KConfigGroup(&config, u"Devices"_s).group(udi);
    g.writeEntry(which == u"login"_s ? "ForceLoginAutomount" : "ForceAttachAutomount", on, KConfig::Notify);
    config.sync();
    ++m_revision;
    Q_EMIT changed();
}

void NetDevices::forget(const QString &udi)
{
    KConfig config(rc, KConfig::SimpleConfig);
    KConfigGroup(&config, u"Devices"_s).group(udi).deleteGroup(KConfig::Notify);
    config.sync();
    ++m_revision;
    Q_EMIT changed();
}

QString NetDevices::localDir() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/solid/actions"_s;
}

QVariantList NetDevices::actions() const
{
    const QString local = localDir();
    QSet<QString> systemIds;
    QHash<QString, QString> files; // id → path, the first (local) wins
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"solid/actions"_s,
                                                        QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(dir).entryInfoList({u"*.desktop"_s}, QDir::Files)) {
            if (QFileInfo(dir).canonicalFilePath() != QFileInfo(local).canonicalFilePath()) {
                systemIds.insert(fi.fileName());
            }
            if (!files.contains(fi.fileName())) {
                files.insert(fi.fileName(), fi.filePath());
            }
        }
    }
    QVariantList out;
    for (auto it = files.begin(); it != files.end(); ++it) {
        KDesktopFile file(it.value());
        const KConfigGroup entry = file.desktopGroup();
        if (entry.readEntry("Hidden", false)) {
            continue;
        }
        const QString predicate = entry.readEntry("X-KDE-Solid-Predicate");
        const bool isLocal = it.value().startsWith(local + u'/');
        for (const QString &action : entry.readEntry("Actions", QStringList())) {
            const KConfigGroup g = file.actionGroup(action);
            out << QVariantMap{{u"id"_s, it.key()},
                               {u"action"_s, action},
                               {u"name"_s, g.readEntry("Name")},
                               {u"icon"_s, g.readEntry("Icon")},
                               {u"exec"_s, g.readEntry("Exec")},
                               {u"predicate"_s, predicate},
                               {u"local"_s, isLocal},
                               {u"system"_s, systemIds.contains(it.key())}};
        }
    }
    QCollator collator;
    std::sort(out.begin(), out.end(), [&collator](const QVariant &a, const QVariant &b) {
        return collator.compare(a.toMap().value(u"name"_s).toString(), b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QString NetDevices::saveAction(const QString &id, const QString &action, const QVariantMap &values)
{
    if (id.isEmpty() || id.contains(u'/') || id.startsWith(u'.')) return u"Not a valid action name"_s;
    const QString target = localDir() + u'/' + id;
    QDir().mkpath(localDir());
    if (!QFile::exists(target)) {
        // a system action: change a copy of it
        const QString source = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"solid/actions/"_s + id);
        if (source.isEmpty() || !QFile::copy(source, target)) {
            return u"Could not copy %1"_s.arg(id);
        }
        QFile(target).setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
    }
    KDesktopFile file(target);
    KConfigGroup g = file.actionGroup(action);
    if (values.contains(u"name"_s)) {
        // the translated names would hide the new one
        for (const QString &key : g.keyList()) {
            if (key.startsWith(u"Name["_s)) {
                g.deleteEntry(key);
            }
        }
        g.writeEntry("Name", values.value(u"name"_s).toString());
    }
    if (values.contains(u"icon"_s)) {
        g.writeEntry("Icon", values.value(u"icon"_s).toString());
    }
    if (values.contains(u"exec"_s)) {
        g.writeEntry("Exec", values.value(u"exec"_s).toString());
    }
    if (values.contains(u"predicate"_s)) {
        KConfigGroup entry = file.desktopGroup();
        entry.writeEntry("X-KDE-Solid-Predicate", values.value(u"predicate"_s).toString());
    }
    file.sync();
    ++m_revision;
    Q_EMIT changed();
    return {};
}

QString NetDevices::addAction(const QVariantMap &values)
{
    QDir().mkpath(localDir());
    QString base = values.value(u"name"_s).toString().toLower();
    base.replace(QRegularExpression(u"[^a-z0-9]+"_s), u"-"_s);
    base = u"rebreeze-"_s + (base.isEmpty() ? u"action"_s : base);
    QString id = base + u".desktop"_s;
    for (int n = 2; QFile::exists(localDir() + u'/' + id); ++n) {
        id = u"%1-%2.desktop"_s.arg(base).arg(n);
    }
    {
        KDesktopFile file(localDir() + u'/' + id);
        KConfigGroup entry = file.desktopGroup();
        entry.writeEntry("Type", u"Service"_s);
        entry.writeEntry("Actions", QStringList{u"open"_s});
        entry.writeEntry("X-KDE-Solid-Predicate", values.value(u"predicate"_s).toString());
        file.sync();
    }
    saveAction(id, u"open"_s, values);
    return id;
}

void NetDevices::removeAction(const QString &id)
{
    if (id.isEmpty() || id.contains(u'/') || id.startsWith(u'.')) return;
    QFile::remove(localDir() + u'/' + id);
    ++m_revision;
    Q_EMIT changed();
}

QVariantList NetDevices::deviceTypes() const
{
    QVariantList out;
    const QString dir = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"solid/devices"_s, QStandardPaths::LocateDirectory);
    for (const QFileInfo &fi : QDir(dir).entryInfoList({u"*.desktop"_s}, QDir::Files, QDir::Name)) {
        KDesktopFile file(fi.filePath());
        const KConfigGroup entry = file.desktopGroup();
        QVariantList props;
        for (const QString &p : entry.readEntry("Actions", QStringList())) {
            props << QVariantMap{{u"id"_s, p}, {u"name"_s, file.actionGroup(p).readEntry("Name", p)}};
        }
        out << QVariantMap{{u"type"_s, entry.readEntry("X-KDE-Solid-Actions-Type")}, {u"props"_s, props}};
    }
    return out;
}
