/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "netconnections.h"
#include "registry.h"

#include <QCollator>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QSettings>
#include <QSet>
#include <QUrl>
#include <QUuid>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(NetConnections)

typedef QMap<QString, QVariantMap> NetSettingsMap;
typedef QMap<QString, QString> NetStringMap;
typedef QList<QVariantMap> NetMapList;
Q_DECLARE_METATYPE(NetSettingsMap)
Q_DECLARE_METATYPE(NetStringMap)
Q_DECLARE_METATYPE(NetMapList)

namespace
{
const QString nm = u"org.freedesktop.NetworkManager"_s;
const QString nmPath = u"/org/freedesktop/NetworkManager"_s;
const QString settingsPath = u"/org/freedesktop/NetworkManager/Settings"_s;
const QString settingsIface = u"org.freedesktop.NetworkManager.Settings"_s;
const QString connIface = u"org.freedesktop.NetworkManager.Settings.Connection"_s;
const QString propsIface = u"org.freedesktop.DBus.Properties"_s;

// settings that can hold secrets (GetSecrets is asked for each one present)
const QStringList secretSettings = {u"802-11-wireless-security"_s, u"802-1x"_s, u"vpn"_s, u"wireguard"_s, u"gsm"_s,
                                    u"cdma"_s, u"pppoe"_s, u"adsl"_s, u"macsec"_s};

// the D-Bus type of the keys the editor changes; "ay:text" (SSID), "ay:mac"
// (hardware address) and "ay:cert" (file path) are byte arrays shown as text
const QHash<QString, QString> &types()
{
    static const QHash<QString, QString> t = [] {
        QHash<QString, QString> h;
        auto add = [&h](const QString &setting, std::initializer_list<std::pair<const char *, const char *>> keys) {
            for (const auto &k : keys) {
                h.insert(setting + u'.' + QLatin1String(k.first), QLatin1String(k.second));
            }
        };
        add(u"connection"_s, {{"id", "s"}, {"uuid", "s"}, {"type", "s"}, {"interface-name", "s"}, {"autoconnect", "b"},
                              {"autoconnect-priority", "i"}, {"autoconnect-retries", "i"}, {"permissions", "as"},
                              {"metered", "i"}, {"zone", "s"}, {"secondaries", "as"}, {"master", "s"}, {"slave-type", "s"},
                              {"controller", "s"}, {"port-type", "s"}, {"autoconnect-slaves", "i"}, {"autoconnect-ports", "i"}});
        add(u"802-11-wireless"_s, {{"ssid", "ay:text"}, {"mode", "s"}, {"band", "s"}, {"channel", "u"}, {"bssid", "ay:mac"},
                                   {"mac-address", "ay:mac"}, {"cloned-mac-address", "ay:mac"}, {"assigned-mac-address", "s"},
                                   {"mtu", "u"}, {"hidden", "b"}, {"powersave", "u"}, {"mac-address-randomization", "u"}});
        add(u"802-11-wireless-security"_s, {{"key-mgmt", "s"}, {"auth-alg", "s"}, {"psk", "s"}, {"psk-flags", "u"},
                                            {"wep-key0", "s"}, {"wep-key1", "s"}, {"wep-key2", "s"}, {"wep-key3", "s"},
                                            {"wep-key-type", "u"}, {"wep-key-flags", "u"}, {"wep-tx-keyidx", "u"},
                                            {"leap-username", "s"}, {"leap-password", "s"}, {"leap-password-flags", "u"},
                                            {"proto", "as"}, {"pairwise", "as"}, {"group", "as"}, {"pmf", "i"}});
        add(u"802-1x"_s, {{"eap", "as"}, {"identity", "s"}, {"anonymous-identity", "s"}, {"password", "s"},
                          {"password-flags", "u"}, {"phase2-auth", "s"}, {"phase2-autheap", "s"}, {"ca-cert", "ay:cert"},
                          {"client-cert", "ay:cert"}, {"private-key", "ay:cert"}, {"private-key-password", "s"},
                          {"private-key-password-flags", "u"}, {"domain-suffix-match", "s"}, {"domain-match", "s"},
                          {"system-ca-certs", "b"}, {"pac-file", "s"}, {"phase1-fast-provisioning", "s"},
                          {"phase1-peapver", "s"}, {"altsubject-matches", "as"}});
        add(u"802-3-ethernet"_s, {{"mac-address", "ay:mac"}, {"cloned-mac-address", "ay:mac"}, {"assigned-mac-address", "s"},
                                  {"mtu", "u"}, {"speed", "u"}, {"duplex", "s"}, {"auto-negotiate", "b"},
                                  {"wake-on-lan", "u"}, {"wake-on-lan-password", "s"}, {"port", "s"}});
        for (const QString ip : {u"ipv4"_s, u"ipv6"_s}) {
            add(ip, {{"method", "s"}, {"address-data", "aa{sv}"}, {"gateway", "s"}, {"dns-data", "as"}, {"dns-search", "as"},
                     {"route-data", "aa{sv}"}, {"ignore-auto-dns", "b"}, {"ignore-auto-routes", "b"}, {"never-default", "b"},
                     {"may-fail", "b"}, {"dhcp-hostname", "s"}, {"dhcp-send-hostname", "b"}, {"dhcp-client-id", "s"},
                     {"route-metric", "x"}, {"dns-priority", "i"}, {"ip6-privacy", "i"}, {"addr-gen-mode", "i"},
                     {"dhcp-timeout", "i"}, {"required-timeout", "i"}, {"dhcp-duid", "s"}, {"token", "s"}});
        }
        add(u"vpn"_s, {{"service-type", "s"}, {"data", "a{ss}"}, {"secrets", "a{ss}"}, {"user-name", "s"},
                       {"persistent", "b"}, {"timeout", "u"}});
        add(u"wireguard"_s, {{"private-key", "s"}, {"private-key-flags", "u"}, {"listen-port", "u"}, {"fwmark", "u"},
                             {"mtu", "u"}, {"peer-routes", "b"}, {"peers", "aa{sv}"}});
        add(u"bridge"_s, {{"stp", "b"}, {"priority", "u"}, {"forward-delay", "u"}, {"hello-time", "u"}, {"max-age", "u"},
                          {"ageing-time", "u"}, {"interface-name", "s"}, {"mac-address", "ay:mac"}});
        add(u"bridge-port"_s, {{"priority", "u"}, {"path-cost", "u"}, {"hairpin-mode", "b"}});
        add(u"bond"_s, {{"options", "a{ss}"}, {"interface-name", "s"}});
        add(u"vlan"_s, {{"parent", "s"}, {"id", "u"}, {"flags", "u"}, {"interface-name", "s"}});
        add(u"team"_s, {{"config", "s"}, {"interface-name", "s"}});
        add(u"team-port"_s, {{"config", "s"}});
        add(u"infiniband"_s, {{"mac-address", "ay:hw"}, {"mtu", "u"}, {"transport-mode", "s"}, {"p-key", "i"}, {"parent", "s"}});
        add(u"macsec"_s, {{"parent", "s"}, {"mode", "i"}, {"encrypt", "b"}, {"mka-cak", "s"}, {"mka-cak-flags", "u"},
                          {"mka-ckn", "s"}, {"port", "i"}, {"validation", "i"}, {"send-sci", "b"}, {"offload", "i"}});
        add(u"gsm"_s, {{"apn", "s"}, {"username", "s"}, {"password", "s"}, {"password-flags", "u"}, {"number", "s"},
                       {"pin", "s"}, {"pin-flags", "u"}, {"network-id", "s"}, {"home-only", "b"}, {"auto-config", "b"}});
        add(u"pppoe"_s, {{"username", "s"}, {"password", "s"}, {"password-flags", "u"}, {"service", "s"}, {"parent", "s"}});
        add(u"ppp"_s, {{"refuse-eap", "b"}, {"refuse-pap", "b"}, {"refuse-chap", "b"}, {"refuse-mschap", "b"}, {"refuse-mschapv2", "b"},
                       {"require-mppe", "b"}, {"require-mppe-128", "b"}, {"mppe-stateful", "b"}, {"nobsdcomp", "b"}, {"nodeflate", "b"},
                       {"no-vj-comp", "b"}, {"noauth", "b"}, {"lcp-echo-failure", "u"}, {"lcp-echo-interval", "u"}, {"mtu", "u"}, {"mru", "u"}});
        add(u"proxy"_s, {{"method", "i"}, {"pac-url", "s"}, {"pac-script", "s"}, {"browser-only", "b"}});
        // entries of the aa{sv} lists
        add(u"address-data"_s, {{"address", "s"}, {"prefix", "u"}});
        add(u"route-data"_s, {{"dest", "s"}, {"prefix", "u"}, {"next-hop", "s"}, {"metric", "u"}, {"table", "u"}});
        add(u"peers"_s, {{"public-key", "s"}, {"endpoint", "s"}, {"allowed-ips", "as"}, {"preshared-key", "s"},
                         {"preshared-key-flags", "u"}, {"persistent-keepalive", "u"}});
        return h;
    }();
    return t;
}

QDBusConnection bus()
{
    return QDBusConnection::systemBus();
}

// a D-Bus argument as plain QML values (lists and maps)
QVariant walk(const QDBusArgument &arg)
{
    switch (arg.currentType()) {
    case QDBusArgument::ArrayType: {
        if (arg.currentSignature() == u"ay"_s) {
            QByteArray b;
            arg >> b;
            return b;
        }
        QVariantList out;
        arg.beginArray();
        while (!arg.atEnd()) {
            out << walk(arg);
        }
        arg.endArray();
        return out;
    }
    case QDBusArgument::MapType: {
        QVariantMap out;
        arg.beginMap();
        while (!arg.atEnd()) {
            arg.beginMapEntry();
            const QVariant key = walk(arg);
            const QVariant value = walk(arg);
            arg.endMapEntry();
            out.insert(key.toString(), value);
        }
        arg.endMap();
        return out;
    }
    case QDBusArgument::StructureType: {
        QVariantList out;
        arg.beginStructure();
        while (!arg.atEnd()) {
            out << walk(arg);
        }
        arg.endStructure();
        return out;
    }
    case QDBusArgument::VariantType: {
        QDBusVariant v;
        arg >> v;
        const QVariant inner = v.variant();
        return inner.canConvert<QDBusArgument>() ? walk(inner.value<QDBusArgument>()) : inner;
    }
    default: {
        const QVariant v = arg.asVariant();
        if (v.canConvert<QDBusObjectPath>()) {
            return v.value<QDBusObjectPath>().path();
        }
        return v;
    }
    }
}

QString macText(const QByteArray &b)
{
    QStringList parts;
    for (const char c : b) {
        parts << u"%1"_s.arg(uchar(c), 2, 16, QChar(u'0')).toUpper();
    }
    return parts.join(u':');
}

// a hardware address; size 0 = any length (InfiniBand: 20 bytes)
QByteArray macBytes(const QString &text, int size = 6)
{
    QByteArray out;
    for (const QString &part : text.trimmed().split(u':', Qt::SkipEmptyParts)) {
        bool ok = false;
        const uint v = part.toUInt(&ok, 16);
        if (!ok || v > 255) {
            return {};
        }
        out.append(char(v));
    }
    return size == 0 || out.size() == size ? out : QByteArray();
}

// a received D-Bus value as its own copy of a registered type: a
// QDBusArgument is read only once (its copies share the read position),
// so it could not be shown and later sent back. Unknown kinds (only the
// old address and route forms use them) become invalid and are left out.
QVariant materialize(const QVariant &v)
{
    if (v.userType() != qMetaTypeId<QDBusArgument>()) {
        return v;
    }
    const QDBusArgument arg = v.value<QDBusArgument>();
    const QString sig = arg.currentSignature();
    if (sig == u"aa{sv}"_s) {
        NetMapList list = qdbus_cast<NetMapList>(arg);
        for (QVariantMap &m : list) {
            for (auto it = m.begin(); it != m.end(); ++it) {
                it.value() = materialize(it.value());
            }
        }
        return QVariant::fromValue(list);
    }
    if (sig == u"a{ss}"_s) {
        return QVariant::fromValue(qdbus_cast<NetStringMap>(arg));
    }
    if (sig == u"a{sv}"_s) {
        return qdbus_cast<QVariantMap>(arg);
    }
    if (sig == u"au"_s) {
        return QVariant::fromValue(qdbus_cast<QList<uint>>(arg));
    }
    if (sig == u"aau"_s) {
        return QVariant::fromValue(qdbus_cast<QList<QList<uint>>>(arg));
    }
    if (sig == u"aay"_s) {
        return QVariant::fromValue(qdbus_cast<QList<QByteArray>>(arg));
    }
    return {};
}

NetSettingsMap materialize(const NetSettingsMap &map)
{
    NetSettingsMap out;
    for (auto s = map.begin(); s != map.end(); ++s) {
        QVariantMap group;
        for (auto k = s.value().begin(); k != s.value().end(); ++k) {
            const QVariant v = materialize(k.value());
            if (v.isValid()) {
                group.insert(k.key(), v);
            }
        }
        out.insert(s.key(), group);
    }
    return out;
}

// one value as QML sees it
QVariant plainValue(const QString &setting, const QString &key, const QVariant &value)
{
    const QString type = types().value(setting + u'.' + key);
    if (value.userType() == qMetaTypeId<QDBusArgument>()) {
        return walk(value.value<QDBusArgument>());
    }
    if (value.userType() == qMetaTypeId<NetMapList>()) {
        QVariantList out;
        for (const QVariantMap &m : value.value<NetMapList>()) {
            QVariantMap entry;
            for (auto it = m.begin(); it != m.end(); ++it) {
                entry.insert(it.key(), plainValue(key, it.key(), it.value()));
            }
            out << entry;
        }
        return out;
    }
    if (value.userType() == qMetaTypeId<NetStringMap>()) {
        QVariantMap out;
        const NetStringMap m = value.value<NetStringMap>();
        for (auto it = m.begin(); it != m.end(); ++it) {
            out.insert(it.key(), it.value());
        }
        return out;
    }
    if (value.userType() == qMetaTypeId<QList<uint>>()) {
        QVariantList out;
        for (uint u : value.value<QList<uint>>()) {
            out << u;
        }
        return out;
    }
    if (value.userType() == qMetaTypeId<QList<QList<uint>>>() || value.userType() == qMetaTypeId<QList<QByteArray>>()) {
        // only old forms (addresses, IPv6 DNS as bytes) use these
        return {};
    }
    if (value.userType() == QMetaType::QByteArray) {
        const QByteArray b = value.toByteArray();
        if (type == u"ay:text"_s) {
            return QString::fromUtf8(b);
        }
        if (type == u"ay:mac"_s || type == u"ay:hw"_s) {
            return macText(b);
        }
        if (type == u"ay:cert"_s) {
            // "file:///path\0" or the certificate itself (shown as such)
            if (b.startsWith("file://")) {
                QByteArray p = b.mid(7);
                while (p.endsWith('\0')) {
                    p.chop(1);
                }
                return QString::fromUtf8(p);
            }
            return b.isEmpty() ? QString() : u"(blob)"_s;
        }
        return QString::fromLatin1(b.toHex());
    }
    if (value.canConvert<QDBusObjectPath>() && value.userType() == qMetaTypeId<QDBusObjectPath>()) {
        return value.value<QDBusObjectPath>().path();
    }
    return value;
}

QVariant typedFrom(const QString &type, const QVariant &v, const QString &listName = {});

// a list of maps (aa{sv}) with the types of its entries
QVariant typedList(const QString &listName, const QVariant &v)
{
    NetMapList out;
    for (const QVariant &item : v.toList()) {
        const QVariantMap in = item.toMap();
        QVariantMap entry;
        for (auto it = in.begin(); it != in.end(); ++it) {
            if (it.value().isNull()) {
                continue;
            }
            const QString t = types().value(listName + u'.' + it.key(), u"s"_s);
            entry.insert(it.key(), typedFrom(t, it.value()));
        }
        out << entry;
    }
    return QVariant::fromValue(out);
}

// a QML value as the D-Bus type NetworkManager expects
QVariant typedFrom(const QString &type, const QVariant &v, const QString &listName)
{
    if (type == u"s"_s) {
        return v.toString();
    }
    if (type == u"b"_s) {
        return v.toBool();
    }
    if (type == u"i"_s) {
        return int(v.toDouble());
    }
    if (type == u"u"_s) {
        return uint(qMax(0.0, v.toDouble()));
    }
    if (type == u"x"_s) {
        return qlonglong(v.toDouble());
    }
    if (type == u"t"_s) {
        return qulonglong(v.toDouble());
    }
    if (type == u"as"_s) {
        QStringList out;
        if (v.userType() == QMetaType::QString) {
            out = v.toString().split(u',', Qt::SkipEmptyParts);
            for (QString &s : out) {
                s = s.trimmed();
            }
        } else {
            for (const QVariant &s : v.toList()) {
                out << s.toString();
            }
        }
        return out;
    }
    if (type == u"ay:text"_s) {
        return v.toString().toUtf8();
    }
    if (type == u"ay:mac"_s) {
        return macBytes(v.toString());
    }
    if (type == u"ay:hw"_s) {
        return macBytes(v.toString(), 0);
    }
    if (type == u"ay:cert"_s) {
        QByteArray b = "file://" + v.toString().toUtf8();
        b.append('\0');
        return b;
    }
    if (type == u"aa{sv}"_s) {
        return typedList(listName, v);
    }
    if (type == u"a{ss}"_s) {
        NetStringMap out;
        const QVariantMap in = v.toMap();
        for (auto it = in.begin(); it != in.end(); ++it) {
            out.insert(it.key(), it.value().toString());
        }
        return QVariant::fromValue(out);
    }
    return v;
}

// QML value for a key of a setting: the type from the table, else the
// type the key had, else guessed from the value
QVariant typed(const QString &setting, const QString &key, const QVariant &value, const QVariant &old)
{
    const QString type = types().value(setting + u'.' + key);
    if (!type.isEmpty()) {
        return typedFrom(type, value, key);
    }
    if (old.isValid() && old.userType() != qMetaTypeId<QDBusArgument>()) {
        QVariant v = value;
        if (v.convert(old.metaType())) {
            return v;
        }
    }
    switch (value.typeId()) {
    case QMetaType::Double:
        return int(value.toDouble());
    case QMetaType::QVariantList:
        return typedFrom(u"as"_s, value);
    default:
        return value;
    }
}

NetSettingsMap readSettings(const QString &path, const QString &method, const QVariantList &args = {})
{
    QDBusMessage msg = QDBusMessage::createMethodCall(nm, path, connIface, method);
    msg.setArguments(args);
    const QDBusMessage reply = bus().call(msg, QDBus::Block, 4000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    return qdbus_cast<NetSettingsMap>(reply.arguments().first());
}

QVariantMap allProps(const QString &path, const QString &iface)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(nm, path, propsIface, u"GetAll"_s);
    msg.setArguments({iface});
    const QDBusMessage reply = bus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    return qdbus_cast<QVariantMap>(reply.arguments().first());
}

QStringList paths(const QVariant &v)
{
    QStringList out;
    if (v.userType() == qMetaTypeId<QDBusArgument>()) {
        for (const QDBusObjectPath &p : qdbus_cast<QList<QDBusObjectPath>>(v)) {
            out << p.path();
        }
    } else {
        for (const QDBusObjectPath &p : v.value<QList<QDBusObjectPath>>()) {
            out << p.path();
        }
    }
    return out;
}

// the plain map of typed settings
QVariantMap plainSettings(const NetSettingsMap &typedMap)
{
    QVariantMap out;
    for (auto s = typedMap.begin(); s != typedMap.end(); ++s) {
        QVariantMap group;
        for (auto k = s.value().begin(); k != s.value().end(); ++k) {
            group.insert(k.key(), plainValue(s.key(), k.key(), k.value()));
        }
        out.insert(s.key(), group);
    }
    return out;
}

NetSettingsMap toNet(const QVariantMap &typedMap)
{
    NetSettingsMap out;
    for (auto it = typedMap.begin(); it != typedMap.end(); ++it) {
        out.insert(it.key(), it.value().toMap());
    }
    return out;
}

// NetworkManager fills the old forms (addresses, routes, dns) from the
// newer ones; sending both lets the old one win, so they are left out
void dropLegacy(NetSettingsMap &map)
{
    for (const QString ip : {u"ipv4"_s, u"ipv6"_s}) {
        if (!map.contains(ip)) {
            continue;
        }
        QVariantMap &g = map[ip];
        g.remove(u"addresses"_s);
        g.remove(u"routes"_s);
        if (g.contains(u"dns-data"_s)) {
            g.remove(u"dns"_s);
        }
    }
}
}

NetConnections::NetConnections(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<NetSettingsMap>();
    qDBusRegisterMetaType<NetStringMap>();
    qDBusRegisterMetaType<NetMapList>();
    qDBusRegisterMetaType<QList<QDBusObjectPath>>();
    qDBusRegisterMetaType<QList<uint>>();
    qDBusRegisterMetaType<QList<QList<uint>>>();
    qDBusRegisterMetaType<QList<QByteArray>>();

    m_refresh.setSingleShot(true);
    m_refresh.setInterval(250);
    connect(&m_refresh, &QTimer::timeout, this, &NetConnections::doRefresh);

    auto b = bus();
    b.connect(nm, settingsPath, settingsIface, u"NewConnection"_s, this, SLOT(scheduleRefresh()));
    b.connect(nm, settingsPath, settingsIface, u"ConnectionRemoved"_s, this, SLOT(scheduleRefresh()));
    b.connect(nm, nmPath, propsIface, u"PropertiesChanged"_s, this, SLOT(scheduleRefresh()));
    b.connect(nm, QString(), connIface, u"Updated"_s, this, SLOT(scheduleRefresh()));
    doRefresh();
}

QVariantList NetConnections::list() const
{
    return m_list;
}

QVariantList NetConnections::devices() const
{
    return m_devices;
}

int NetConnections::revision() const
{
    return m_revision;
}

QString NetConnections::lastError() const
{
    return m_lastError;
}

QVariantList NetConnections::vpnPlugins() const
{
    // the VPN services NetworkManager knows (its plugin description files)
    QVariantList out;
    QSet<QString> seen;
    for (const QString &dir : {u"/usr/lib64/NetworkManager/VPN"_s, u"/usr/lib/NetworkManager/VPN"_s, u"/etc/NetworkManager/VPN"_s}) {
        for (const QFileInfo &fi : QDir(dir).entryInfoList({u"*.name"_s}, QDir::Files)) {
            QSettings s(fi.filePath(), QSettings::IniFormat);
            const QString service = s.value(u"VPN Connection/service"_s).toString();
            if (service.isEmpty() || seen.contains(service)) {
                continue;
            }
            seen.insert(service);
            out << QVariantMap{{u"service"_s, service}, {u"name"_s, s.value(u"VPN Connection/name"_s).toString()}};
        }
    }
    return out;
}

void NetConnections::refresh()
{
    doRefresh();
}

void NetConnections::scheduleRefresh()
{
    m_refresh.start();
}

void NetConnections::doRefresh()
{
    // active connections: settings path → state
    QHash<QString, QPair<QString, uint>> active;
    const QVariantMap nmProps = allProps(nmPath, u"org.freedesktop.NetworkManager"_s);
    for (const QString &ac : paths(nmProps.value(u"ActiveConnections"_s))) {
        const QVariantMap p = allProps(ac, u"org.freedesktop.NetworkManager.Connection.Active"_s);
        const QString conn = p.value(u"Connection"_s).value<QDBusObjectPath>().path();
        active.insert(conn, {ac, p.value(u"State"_s).toUInt()});
    }

    QDBusMessage msg = QDBusMessage::createMethodCall(nm, settingsPath, settingsIface, u"ListConnections"_s);
    const QDBusMessage reply = bus().call(msg, QDBus::Block, 4000);
    QStringList conns;
    if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
        conns = paths(reply.arguments().first());
    }

    QVariantList list;
    for (const QString &path : conns) {
        const NetSettingsMap s = readSettings(path, u"GetSettings"_s);
        const QVariantMap c = s.value(u"connection"_s);
        const QString type = c.value(u"type"_s).toString();
        if (type == u"loopback"_s) {
            continue;
        }
        QVariantMap item{
            {u"path"_s, path},
            {u"uuid"_s, c.value(u"uuid"_s)},
            {u"id"_s, c.value(u"id"_s)},
            {u"type"_s, type},
            {u"iface"_s, c.value(u"interface-name"_s).toString()},
            {u"autoconnect"_s, c.value(u"autoconnect"_s, true)},
            {u"timestamp"_s, double(c.value(u"timestamp"_s).toULongLong())},
            {u"master"_s, c.value(u"controller"_s, c.value(u"master"_s)).toString()},
            {u"slaveType"_s, c.value(u"port-type"_s, c.value(u"slave-type"_s)).toString()},
            {u"vpnType"_s, s.value(u"vpn"_s).value(u"service-type"_s).toString().section(u'.', -1)},
            {u"active"_s, active.contains(path)},
            {u"state"_s, active.value(path).second},
            {u"activePath"_s, active.value(path).first},
        };
        if (type == u"802-11-wireless"_s) {
            item.insert(u"ssid"_s, QString::fromUtf8(s.value(u"802-11-wireless"_s).value(u"ssid"_s).toByteArray()));
            item.insert(u"mode"_s, s.value(u"802-11-wireless"_s).value(u"mode"_s));
        }
        list << item;
    }
    QCollator collator;
    collator.setNumericMode(true);
    std::sort(list.begin(), list.end(), [&collator](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        if (x.value(u"type"_s) != y.value(u"type"_s)) {
            return x.value(u"type"_s).toString() < y.value(u"type"_s).toString();
        }
        return collator.compare(x.value(u"id"_s).toString(), y.value(u"id"_s).toString()) < 0;
    });
    m_list = list;

    QVariantList devs;
    QDBusMessage dmsg = QDBusMessage::createMethodCall(nm, nmPath, u"org.freedesktop.NetworkManager"_s, u"GetDevices"_s);
    const QDBusMessage dreply = bus().call(dmsg, QDBus::Block, 3000);
    if (dreply.type() == QDBusMessage::ReplyMessage && !dreply.arguments().isEmpty()) {
        for (const QString &d : paths(dreply.arguments().first())) {
            const QVariantMap p = allProps(d, u"org.freedesktop.NetworkManager.Device"_s);
            devs << QVariantMap{{u"path"_s, d},
                                {u"iface"_s, p.value(u"Interface"_s)},
                                {u"type"_s, p.value(u"DeviceType"_s).toUInt()},
                                {u"hw"_s, p.value(u"HwAddress"_s)},
                                {u"managed"_s, p.value(u"Managed"_s)}};
        }
    }
    m_devices = devs;
    ++m_revision;
    Q_EMIT changed();
}

QVariantMap NetConnections::load(const QString &path)
{
    NetSettingsMap s = materialize(readSettings(path, u"GetSettings"_s));
    if (s.isEmpty()) {
        return {};
    }
    // the stored secrets; NetworkManager never asks the user for this call
    for (const QString &setting : secretSettings) {
        if (!s.contains(setting)) {
            continue;
        }
        const QVariantMap secrets = materialize(readSettings(path, u"GetSecrets"_s, {setting})).value(setting);
        for (auto it = secrets.begin(); it != secrets.end(); ++it) {
            if (it.key() == u"peers"_s && it.value().userType() == qMetaTypeId<NetMapList>()) {
                // WireGuard returns only the keys of each peer: add them to
                // the peer with the same public key
                NetMapList peers = s[setting].value(u"peers"_s).value<NetMapList>();
                for (const QVariantMap &secret : it.value().value<NetMapList>()) {
                    for (QVariantMap &peer : peers) {
                        if (peer.value(u"public-key"_s) == secret.value(u"public-key"_s)) {
                            peer.insert(secret);
                        }
                    }
                }
                s[setting].insert(u"peers"_s, QVariant::fromValue(peers));
                continue;
            }
            s[setting].insert(it.key(), it.value());
        }
    }
    QVariantMap keep;
    for (auto it = s.begin(); it != s.end(); ++it) {
        keep.insert(it.key(), it.value());
    }
    m_typed.insert(path, keep);
    return plainSettings(s);
}


void NetConnections::update(const QString &path, const QVariantMap &changes)
{
    if (!m_typed.contains(path)) {
        load(path);
    }
    NetSettingsMap map = toNet(m_typed.value(path));
    for (auto s = changes.begin(); s != changes.end(); ++s) {
        if (s.value().isNull()) {
            map.remove(s.key());
            continue;
        }
        QVariantMap &group = map[s.key()];
        const QVariantMap keys = s.value().toMap();
        // "__replace": the setting gets exactly these keys (e.g. another
        // kind of Wi-Fi security, whose old keys would not fit)
        if (keys.value(u"__replace"_s).toBool()) {
            group.clear();
        }
        for (auto k = keys.begin(); k != keys.end(); ++k) {
            if (k.key() == u"__replace"_s) {
                continue;
            }
            if (k.value().isNull()) {
                group.remove(k.key());
            } else {
                group.insert(k.key(), typed(s.key(), k.key(), k.value(), group.value(k.key())));
            }
        }
    }
    dropLegacy(map);
    QVariantMap keep;
    for (auto it = map.begin(); it != map.end(); ++it) {
        keep.insert(it.key(), it.value());
    }
    m_typed.insert(path, keep);
    callAsync(u"update"_s, path, connIface, u"Update"_s, {QVariant::fromValue(map)});
}

void NetConnections::add(const QVariantMap &settings)
{
    NetSettingsMap map;
    for (auto s = settings.begin(); s != settings.end(); ++s) {
        QVariantMap group;
        const QVariantMap keys = s.value().toMap();
        for (auto k = keys.begin(); k != keys.end(); ++k) {
            if (!k.value().isNull()) {
                group.insert(k.key(), typed(s.key(), k.key(), k.value(), {}));
            }
        }
        map.insert(s.key(), group);
    }
    if (map.value(u"connection"_s).value(u"uuid"_s).toString().isEmpty()) {
        map[u"connection"_s].insert(u"uuid"_s, newUuid());
    }
    callAsync(u"add"_s, settingsPath, settingsIface, u"AddConnection"_s, {QVariant::fromValue(map)});
}

void NetConnections::remove(const QString &path)
{
    m_typed.remove(path);
    callAsync(u"remove"_s, path, connIface, u"Delete"_s, {});
}

void NetConnections::activate(const QString &path)
{
    callAsync(u"activate"_s, nmPath, u"org.freedesktop.NetworkManager"_s, u"ActivateConnection"_s,
              {QVariant::fromValue(QDBusObjectPath(path)), QVariant::fromValue(QDBusObjectPath(u"/"_s)),
               QVariant::fromValue(QDBusObjectPath(u"/"_s))});
}

void NetConnections::deactivate(const QString &path)
{
    for (const QVariant &v : std::as_const(m_list)) {
        const QVariantMap c = v.toMap();
        if (c.value(u"path"_s) == path && c.value(u"active"_s).toBool()) {
            callAsync(u"deactivate"_s, nmPath, u"org.freedesktop.NetworkManager"_s, u"DeactivateConnection"_s,
                      {QVariant::fromValue(QDBusObjectPath(c.value(u"activePath"_s).toString()))});
        }
    }
}

void NetConnections::callAsync(const QString &op, const QString &path, const QString &iface, const QString &method,
                               const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(nm, path, iface, method);
    msg.setArguments(args);
    // NetworkManager asks for a password (polkit) for connections of all users
    msg.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(bus().asyncCall(msg, 120000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, op, path](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        const bool ok = reply.type() == QDBusMessage::ReplyMessage;
        m_lastError = ok ? QString() : reply.errorMessage();
        QString detail = ok ? path : m_lastError;
        if (ok && op == u"add"_s && !reply.arguments().isEmpty()) {
            detail = reply.arguments().first().value<QDBusObjectPath>().path();
        }
        if (!ok && op == u"update"_s) {
            // the typed copy may hold the refused change; read it again
            m_typed.remove(path);
        }
        Q_EMIT finished(op, ok, detail);
        scheduleRefresh();
    });
}

void NetConnections::importVpn(const QString &file)
{
    QString local = file;
    if (local.startsWith(u"file://"_s)) {
        local = QUrl(local).toLocalFile();
    }
    // the plugin by the kind of file, like plasma-nm's import
    QString type = u"openvpn"_s;
    const QString suffix = QFileInfo(local).suffix().toLower();
    QFile f(local);
    const QByteArray head = f.open(QIODevice::ReadOnly) ? f.read(65536) : QByteArray();
    if (suffix == u"conf"_s && head.contains("[Interface]") && head.contains("PrivateKey")) {
        type = u"wireguard"_s;
    } else if (suffix == u"pcf"_s) {
        type = u"vpnc"_s;
    } else if (suffix == u"pbk"_s) {
        type = u"pptp"_s;
    }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int code) {
        p->deleteLater();
        const QString out = QString::fromUtf8(p->readAllStandardOutput() + p->readAllStandardError()).trimmed();
        m_lastError = code == 0 ? QString() : out;
        Q_EMIT finished(u"import"_s, code == 0, out);
        scheduleRefresh();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError) {
        if (p->state() == QProcess::NotRunning) {
            p->deleteLater();
            Q_EMIT finished(u"import"_s, false, p->errorString());
        }
    });
    p->start(u"nmcli"_s, {u"connection"_s, u"import"_s, u"type"_s, type, u"file"_s, local});
}

QString NetConnections::exportTo(const QString &path, const QString &file)
{
    QString local = file;
    if (local.startsWith(u"file://"_s)) {
        local = QUrl(local).toLocalFile();
    }
    const QVariantMap s = load(path);
    const QVariantMap c = s.value(u"connection"_s).toMap();
    if (c.value(u"type"_s) == u"wireguard"_s) {
        // the usual wg-quick file
        const QVariantMap wg = s.value(u"wireguard"_s).toMap();
        QStringList lines{u"[Interface]"_s};
        lines << u"PrivateKey = "_s + wg.value(u"private-key"_s).toString();
        if (wg.value(u"listen-port"_s).toUInt() > 0) {
            lines << u"ListenPort = %1"_s.arg(wg.value(u"listen-port"_s).toUInt());
        }
        QStringList addresses, dns;
        for (const QString ip : {u"ipv4"_s, u"ipv6"_s}) {
            for (const QVariant &a : s.value(ip).toMap().value(u"address-data"_s).toList()) {
                addresses << u"%1/%2"_s.arg(a.toMap().value(u"address"_s).toString()).arg(a.toMap().value(u"prefix"_s).toUInt());
            }
            for (const QVariant &d : s.value(ip).toMap().value(u"dns-data"_s).toList()) {
                dns << d.toString();
            }
        }
        if (!addresses.isEmpty()) {
            lines << u"Address = "_s + addresses.join(u", "_s);
        }
        if (!dns.isEmpty()) {
            lines << u"DNS = "_s + dns.join(u", "_s);
        }
        if (wg.value(u"mtu"_s).toUInt() > 0) {
            lines << u"MTU = %1"_s.arg(wg.value(u"mtu"_s).toUInt());
        }
        if (wg.value(u"fwmark"_s).toUInt() > 0) {
            lines << u"FwMark = %1"_s.arg(wg.value(u"fwmark"_s).toUInt());
        }
        for (const QVariant &pv : wg.value(u"peers"_s).toList()) {
            const QVariantMap peer = pv.toMap();
            lines << QString() << u"[Peer]"_s << u"PublicKey = "_s + peer.value(u"public-key"_s).toString();
            if (!peer.value(u"preshared-key"_s).toString().isEmpty()) {
                lines << u"PresharedKey = "_s + peer.value(u"preshared-key"_s).toString();
            }
            QStringList ips;
            for (const QVariant &ipv : peer.value(u"allowed-ips"_s).toList()) {
                ips << ipv.toString();
            }
            lines << u"AllowedIPs = "_s + ips.join(u", "_s);
            if (!peer.value(u"endpoint"_s).toString().isEmpty()) {
                lines << u"Endpoint = "_s + peer.value(u"endpoint"_s).toString();
            }
            if (peer.value(u"persistent-keepalive"_s).toUInt() > 0) {
                lines << u"PersistentKeepalive = %1"_s.arg(peer.value(u"persistent-keepalive"_s).toUInt());
            }
        }
        QFile out(local);
        if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            return out.errorString();
        }
        // the file holds the private key
        out.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        out.write((lines.join(u'\n') + u'\n').toUtf8());
        return {};
    }
    QProcess p;
    p.start(u"nmcli"_s, {u"connection"_s, u"export"_s, c.value(u"uuid"_s).toString(), local});
    if (!p.waitForFinished(15000)) {
        return p.errorString();
    }
    return p.exitCode() == 0 ? QString() : QString::fromUtf8(p.readAllStandardError()).trimmed();
}

QString NetConnections::newUuid() const
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

QString NetConnections::userName() const
{
    return qEnvironmentVariable("USER");
}

QString NetConnections::wireForm(const QString &setting, const QString &key, const QVariant &value) const
{
    const QVariant v = typed(setting, key, value, {});
    const char *sig = QDBusMetaType::typeToSignature(v.metaType());
    QString text;
    if (v.userType() == QMetaType::QByteArray) {
        text = QString::fromLatin1(v.toByteArray().toHex());
    } else if (v.userType() == QMetaType::QStringList) {
        text = v.toStringList().join(u',');
    } else {
        text = v.toString();
    }
    return QString::fromLatin1(sig ? sig : "?") + u' ' + text;
}
