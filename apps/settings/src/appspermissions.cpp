/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appspermissions.h"
#include "registry.h"

#include <KDesktopFile>
#include <KService>

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMap>
#include <QProcess>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsPermissions)

using PermissionMap = QMap<QString, QStringList>;

namespace
{
const QString store = u"org.freedesktop.impl.portal.PermissionStore"_s;
const QString storePath = u"/org/freedesktop/impl/portal/PermissionStore"_s;
const QStringList contextKeys{u"shared"_s, u"sockets"_s, u"devices"_s, u"features"_s, u"filesystems"_s, u"persistent"_s};

// a small GKeyFile reader and writer (the format of Flatpak's metadata
// and overrides), keeping the order of groups and keys
struct KeyFile {
    QList<QPair<QString, QList<QPair<QString, QString>>>> groups;

    static KeyFile read(const QString &path)
    {
        KeyFile k;
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly)) return k;
        for (const QString &raw : QString::fromUtf8(f.readAll()).split(u'\n')) {
            const QString line = raw.trimmed();
            if (line.isEmpty() || line.startsWith(u'#')) continue;
            if (line.startsWith(u'[') && line.endsWith(u']')) {
                k.groups.append({line.mid(1, line.size() - 2), {}});
                continue;
            }
            const int i = line.indexOf(u'=');
            if (i <= 0 || k.groups.isEmpty()) continue;
            k.groups.last().second.append({line.left(i).trimmed(), line.mid(i + 1)});
        }
        return k;
    }
    QString value(const QString &group, const QString &key) const
    {
        for (const auto &g : groups) {
            if (g.first != group) continue;
            for (const auto &kv : g.second) {
                if (kv.first == key) return kv.second;
            }
        }
        return {};
    }
    QMap<QString, QString> group(const QString &name) const
    {
        QMap<QString, QString> out;
        for (const auto &g : groups) {
            if (g.first != name) continue;
            for (const auto &kv : g.second) out.insert(kv.first, kv.second);
        }
        return out;
    }
    QStringList list(const QString &group, const QString &key) const
    {
        return value(group, key).split(u';', Qt::SkipEmptyParts);
    }
    void set(const QString &group, const QString &key, const QString &value)
    {
        for (auto &g : groups) {
            if (g.first != group) continue;
            for (auto &kv : g.second) {
                if (kv.first == key) {
                    kv.second = value;
                    return;
                }
            }
            g.second.append({key, value});
            return;
        }
        groups.append({group, {{key, value}}});
    }
    void remove(const QString &group, const QString &key)
    {
        for (auto &g : groups) {
            if (g.first != group) continue;
            for (int i = 0; i < g.second.size(); ++i) {
                if (g.second.at(i).first == key) g.second.removeAt(i--);
            }
        }
    }
    bool write(const QString &path)
    {
        QString text;
        for (const auto &g : groups) {
            if (g.second.isEmpty()) continue;
            if (!text.isEmpty()) text += u'\n';
            text += u'[' + g.first + u"]\n"_s;
            for (const auto &kv : g.second) text += kv.first + u'=' + kv.second + u'\n';
        }
        if (text.isEmpty()) return QFile::remove(path) || !QFile::exists(path);
        QDir().mkpath(QFileInfo(path).absolutePath());
        QSaveFile f(path);
        if (!f.open(QIODevice::WriteOnly)) return false;
        f.write(text.toUtf8());
        return f.commit();
    }
};

QString userFlatpakDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/flatpak"_s;
}

QString systemFlatpakDir()
{
    const QString env = qEnvironmentVariable("FLATPAK_SYSTEM_DIR");
    return env.isEmpty() ? u"/var/lib/flatpak"_s : env;
}

// the metadata of an installed app (the user's installation first)
QString metadataOf(const QString &appId)
{
    for (const QString &dir : {userFlatpakDir(), systemFlatpakDir()}) {
        const QString path = dir + u"/app/"_s + appId + u"/current/active/metadata"_s;
        if (QFile::exists(path)) return path;
    }
    return {};
}

// the parts of a key file the page shows
QVariantMap permissionsOf(const KeyFile &k)
{
    QVariantMap out;
    for (const QString &key : contextKeys) out.insert(key, k.list(u"Context"_s, key));
    auto toMap = [](const QMap<QString, QString> &m) {
        QVariantMap v;
        for (auto it = m.cbegin(); it != m.cend(); ++it) v.insert(it.key(), it.value());
        return v;
    };
    out.insert(u"session"_s, toMap(k.group(u"Session Bus Policy"_s)));
    out.insert(u"system"_s, toMap(k.group(u"System Bus Policy"_s)));
    out.insert(u"environment"_s, toMap(k.group(u"Environment"_s)));
    return out;
}

// "~/Games:ro" → "~/Games"; "!home" → "home"
QString fsPath(QString entry)
{
    if (entry.startsWith(u'!')) entry.remove(0, 1);
    for (const QString suffix : {u":ro"_s, u":rw"_s, u":create"_s}) {
        if (entry.endsWith(suffix)) return entry.chopped(suffix.size());
    }
    return entry;
}

QDBusMessage storeCall(const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(store, storePath, store, method);
    msg.setArguments(args);
    return QDBusConnection::sessionBus().call(msg, QDBus::Block, 5000);
}

PermissionMap lookup(const QString &table, const QString &id)
{
    const QDBusMessage reply = storeCall(u"Lookup"_s, {table, id});
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    return qdbus_cast<PermissionMap>(reply.arguments().first());
}

QString runCommand(const QString &program, const QStringList &args)
{
    QProcess p;
    p.start(program, args);
    if (!p.waitForFinished(10000)) {
        p.kill();
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}
}

AppsPermissions::AppsPermissions(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<PermissionMap>();
}

void AppsPermissions::bump()
{
    ++m_revision;
    Q_EMIT changed();
}

QVariantList AppsPermissions::flatpakApps() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const auto &[dir, installation] : {std::pair{userFlatpakDir(), u"user"_s}, std::pair{systemFlatpakDir(), u"system"_s}}) {
        for (const QString &id : QDir(dir + u"/app"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            if (seen.contains(id) || !QFile::exists(dir + u"/app/"_s + id + u"/current/active/metadata"_s)) continue;
            seen.insert(id);
            QString name = id;
            QString icon = id;
            const QString desktop = dir + u"/exports/share/applications/"_s + id + u".desktop"_s;
            if (QFile::exists(desktop)) {
                KDesktopFile file(desktop);
                name = file.readName();
                icon = file.readIcon();
            }
            out << QVariantMap{{u"id"_s, id}, {u"name"_s, name}, {u"icon"_s, icon}, {u"installation"_s, installation}, {u"path"_s, dir + u"/app/"_s + id}};
        }
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QVariantList AppsPermissions::otherApps() const
{
    QSet<QString> ids;
    const QList<std::pair<QString, QString>> fixed{{u"notifications"_s, u"notification"_s}, {u"devices"_s, u"camera"_s}, {u"location"_s, u"location"_s},
                                                   {u"screenshot"_s, u"screenshot"_s}, {u"wallpaper"_s, u"wallpaper"_s}, {u"background"_s, u"background"_s},
                                                   {u"gamemode"_s, u"gamemode"_s}, {u"realtime"_s, u"realtime"_s}, {u"inhibit"_s, u"inhibit"_s},
                                                   {u"kde-authorized"_s, u"remote-desktop"_s}};
    for (const auto &[table, id] : fixed) {
        const PermissionMap map = lookup(table, id);
        for (auto it = map.cbegin(); it != map.cend(); ++it) ids.insert(it.key());
    }
    QVariantList out;
    for (const QString &id : std::as_const(ids)) {
        if (id.isEmpty() || !metadataOf(id).isEmpty()) continue;
        const KService::Ptr s = KService::serviceByDesktopName(id);
        out << QVariantMap{{u"id"_s, id}, {u"name"_s, s ? s->name() : id}, {u"icon"_s, s ? s->icon() : u"application-x-executable"_s}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QString AppsPermissions::overrideFile(const QString &appId) const
{
    return userFlatpakDir() + u"/overrides/"_s + appId;
}

QVariantMap AppsPermissions::flatpak(const QString &appId) const
{
    return {{u"base"_s, permissionsOf(KeyFile::read(metadataOf(appId)))},
            {u"override"_s, permissionsOf(KeyFile::read(overrideFile(appId)))},
            {u"system"_s, permissionsOf(KeyFile::read(systemFlatpakDir() + u"/overrides/"_s + appId))},
            {u"global"_s, permissionsOf(KeyFile::read(userFlatpakDir() + u"/overrides/global"_s))},
            {u"runtime"_s, KeyFile::read(metadataOf(appId)).value(u"Application"_s, u"runtime"_s)}};
}

void AppsPermissions::setContext(const QString &appId, const QString &key, const QString &item, int state)
{
    KeyFile k = KeyFile::read(overrideFile(appId));
    QStringList list = k.list(u"Context"_s, key);
    list.removeAll(item);
    list.removeAll(u'!' + item);
    if (state == 1) list << item;
    else if (state == 0) list << u'!' + item;
    if (list.isEmpty()) k.remove(u"Context"_s, key);
    else k.set(u"Context"_s, key, list.join(u';') + u';');
    k.write(overrideFile(appId));
    bump();
}

void AppsPermissions::setFilesystem(const QString &appId, const QString &path, const QString &mode)
{
    KeyFile k = KeyFile::read(overrideFile(appId));
    QStringList list = k.list(u"Context"_s, u"filesystems"_s);
    for (int i = 0; i < list.size(); ++i) {
        if (fsPath(list.at(i)) == path) list.removeAt(i--);
    }
    if (mode == u"deny") list << u'!' + path;
    else if (mode == u"ro" || mode == u"create") list << path + u':' + mode;
    else if (mode == u"rw") list << path;
    if (list.isEmpty()) k.remove(u"Context"_s, u"filesystems"_s);
    else k.set(u"Context"_s, u"filesystems"_s, list.join(u';') + u';');
    k.write(overrideFile(appId));
    bump();
}

void AppsPermissions::setBus(const QString &appId, bool system, const QString &name, const QString &policy)
{
    KeyFile k = KeyFile::read(overrideFile(appId));
    const QString group = system ? u"System Bus Policy"_s : u"Session Bus Policy"_s;
    if (policy.isEmpty()) k.remove(group, name);
    else k.set(group, name, policy);
    k.write(overrideFile(appId));
    bump();
}

void AppsPermissions::setEnvironment(const QString &appId, const QString &name, const QVariant &value)
{
    KeyFile k = KeyFile::read(overrideFile(appId));
    if (value.isNull() || !value.isValid()) k.remove(u"Environment"_s, name);
    else k.set(u"Environment"_s, name, value.toString());
    k.write(overrideFile(appId));
    bump();
}

void AppsPermissions::resetFlatpak(const QString &appId)
{
    QFile::remove(overrideFile(appId));
    bump();
}

QStringList AppsPermissions::portal(const QString &table, const QString &id, const QString &appId) const
{
    return lookup(table, id).value(appId);
}

void AppsPermissions::setPortal(const QString &table, const QString &id, const QString &appId, const QStringList &permissions)
{
    storeCall(u"SetPermission"_s, {table, true, id, appId, permissions});
    bump();
}

void AppsPermissions::resetPortal(const QString &table, const QString &id, const QString &appId)
{
    storeCall(u"DeletePermission"_s, {table, id, appId});
    bump();
}

QStringList AppsPermissions::sessions(const QString &table, const QString &appId) const
{
    QStringList out;
    const QDBusMessage reply = storeCall(u"List"_s, {table});
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return out;
    for (const QString &id : reply.arguments().first().toStringList()) {
        if (lookup(table, id).contains(appId)) out << id;
    }
    return out;
}

void AppsPermissions::revokeSession(const QString &table, const QString &id, const QString &appId)
{
    storeCall(u"DeletePermission"_s, {table, id, appId});
    bump();
}

bool AppsPermissions::hasSnap() const
{
    return !QStandardPaths::findExecutable(u"snap"_s).isEmpty();
}

QVariantList AppsPermissions::snaps() const
{
    QVariantList out;
    if (!hasSnap()) return out;
    const QStringList lines = runCommand(u"snap"_s, {u"list"_s}).split(u'\n', Qt::SkipEmptyParts);
    for (int i = 1; i < lines.size(); ++i) {
        const QString name = lines.at(i).section(u' ', 0, 0, QString::SectionSkipEmpty);
        if (!name.isEmpty()) out << QVariantMap{{u"name"_s, name}};
    }
    return out;
}

QVariantList AppsPermissions::snapConnections(const QString &snap) const
{
    QVariantList out;
    if (!hasSnap()) return out;
    const QStringList lines = runCommand(u"snap"_s, {u"connections"_s, u"--all"_s, snap}).split(u'\n', Qt::SkipEmptyParts);
    for (int i = 1; i < lines.size(); ++i) {
        const QStringList f = lines.at(i).split(u' ', Qt::SkipEmptyParts);
        if (f.size() < 3) continue;
        // Interface  Plug  Slot  Notes
        if (!f.at(1).startsWith(snap + u':')) continue;
        out << QVariantMap{{u"interface"_s, f.at(0)}, {u"plug"_s, f.at(1)}, {u"slot"_s, f.at(2)},
                           {u"connected"_s, f.at(2) != u"-"}, {u"manual"_s, f.size() > 3 && f.at(3).contains(u"manual"_s)}};
    }
    return out;
}

void AppsPermissions::setSnapConnection(const QString &plug, bool connected)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, plug](int code, QProcess::ExitStatus status) {
        if (code != 0 || status != QProcess::NormalExit) {
            const QString err = QString::fromLocal8Bit(p->readAllStandardError()).trimmed();
            qWarning("snap: %s", qUtf8Printable(err));
            Q_EMIT snapFailed(plug, err.isEmpty() ? QStringLiteral("snap exit code %1").arg(code) : err);
        }
        p->deleteLater();
        bump();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, plug](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        qWarning("snap could not be started");
        Q_EMIT snapFailed(plug, QStringLiteral("snap could not be started"));
        p->deleteLater();
        bump();   // the page reads the real state again
    });
    p->start(u"snap"_s, {connected ? u"connect"_s : u"disconnect"_s, plug});
}
