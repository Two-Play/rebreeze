/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "sys.h"
#include "async.h"

#include <KConfig>
#include <KPluginMetaData>
#include <KApplicationTrader>
#include <KDesktopFile>
#include <KService>
#include <KConfigGroup>
#include <KSharedConfig>

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDir>
#include <QDirIterator>
#include <QMetaMethod>
#include <QFile>
#include <QJSEngine>
#include <QJSValue>
#include <QMimeDatabase>
#include <QKeySequence>
#include <QDBusObjectPath>
#include <QDBusMetaType>
#include <QStyleFactory>
#include <QFontDatabase>
#include <QLocale>
#include <QJsonObject>
#include <QJsonDocument>
#include <QColor>
#include <QProcess>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QSet>
#include <QRegularExpression>
#include <QUrl>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
KConfigGroup groupOf(KConfig &config, const QString &path)
{
    const QStringList parts = path.split(u'/', Qt::SkipEmptyParts);
    if (parts.isEmpty()) {
        return config.group(QString());
    }
    KConfigGroup g = config.group(parts.first());
    for (int i = 1; i < parts.size(); ++i) {
        g = g.group(parts.at(i));
    }
    return g;
}

QDBusConnection busOf(const QString &bus)
{
    return bus == u"system" ? QDBusConnection::systemBus() : QDBusConnection::sessionBus();
}

// D-Bus answers in QML-friendly types
QVariant plain(const QVariant &v)
{
    if (v.canConvert<QDBusVariant>()) {
        return plain(v.value<QDBusVariant>().variant());
    }
    if (v.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = v.value<QDBusArgument>();
        if (arg.currentType() == QDBusArgument::MapType) {
            QVariantMap map;
            arg >> map;
            for (auto it = map.begin(); it != map.end(); ++it) {
                it.value() = plain(it.value());
            }
            return map;
        }
        if (arg.currentType() == QDBusArgument::StructureType) {
            QVariantList fields;
            arg.beginStructure();
            while (!arg.atEnd()) {
                fields << plain(arg.asVariant());
            }
            arg.endStructure();
            return fields;
        }
        if (arg.currentType() == QDBusArgument::ArrayType) {
            QVariantList list;
            arg.beginArray();
            while (!arg.atEnd()) {
                list << plain(arg.asVariant());
            }
            arg.endArray();
            return list;
        }
    }
    if (v.metaType() == QMetaType::fromType<QDBusObjectPath>()) {
        return v.value<QDBusObjectPath>().path();
    }
    return v;
}
}

Sys::Sys(QObject *parent)
    : QObject(parent)
{
}

int Sys::revision() const
{
    return m_revision;
}

void Sys::touch()
{
    ++m_revision;
    Q_EMIT changed();
}

QVariant Sys::read(const QString &file, const QString &group, const QString &key, const QVariant &fallback) const
{
    KConfig config(file, KConfig::FullConfig);
    const KConfigGroup g = groupOf(config, group);
    if (!g.hasKey(key)) {
        return fallback;
    }
    const QString raw = g.readEntry(key, QString());
    // typed like the fallback, so QML gets numbers and booleans
    switch (fallback.typeId()) {
    case QMetaType::Bool:
        return g.readEntry(key, fallback.toBool());
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::LongLong:
        return g.readEntry(key, fallback.toInt());
    case QMetaType::Double:
        return g.readEntry(key, fallback.toDouble());
    case QMetaType::QStringList:
        return g.readEntry(key, fallback.toStringList());
    default:
        return raw;
    }
}

void Sys::write(const QString &file, const QString &group, const QString &key, const QVariant &input)
{
    // a JS array from QML arrives as QJSValue: make it a list
    const QVariant value = input.metaType() == QMetaType::fromType<QJSValue>() ? input.value<QJSValue>().toVariant() : input;
    KConfig config(file, KConfig::SimpleConfig);
    KConfigGroup g = groupOf(config, group);
    if (value.typeId() == QMetaType::QVariantList || value.typeId() == QMetaType::QStringList) {
        g.writeEntry(key, value.toStringList(), KConfig::Notify);
    } else if (value.typeId() == QMetaType::Double && value.toDouble() == qRound(value.toDouble())) {
        // QML numbers are doubles: write 600, not 600.0
        g.writeEntry(key, qRound(value.toDouble()), KConfig::Notify);
    } else {
        g.writeEntry(key, value, KConfig::Notify);
    }
    config.sync();
    ++m_revision;
    Q_EMIT changed();
}

void Sys::reset(const QString &file, const QString &group, const QString &key)
{
    KConfig config(file, KConfig::SimpleConfig);
    KConfigGroup g = groupOf(config, group);
    g.deleteEntry(key, KConfig::Notify);
    config.sync();
    ++m_revision;
    Q_EMIT changed();
}

static void writeValue(KConfigGroup &g, const QString &key, const QVariant &value)
{
    if (value.typeId() == QMetaType::QVariantList || value.typeId() == QMetaType::QStringList) {
        g.writeEntry(key, value.toStringList(), KConfig::Notify);
    } else if (value.typeId() == QMetaType::Double && value.toDouble() == qRound(value.toDouble())) {
        g.writeEntry(key, qRound(value.toDouble()), KConfig::Notify);
    } else {
        g.writeEntry(key, value, KConfig::Notify);
    }
}

void Sys::writeAll(const QString &file, const QVariantMap &groups)
{
    KConfig config(file, KConfig::SimpleConfig);
    for (auto it = groups.cbegin(); it != groups.cend(); ++it) {
        KConfigGroup g = groupOf(config, it.key());
        if (!it.value().isValid() || it.value().isNull()) {
            g.deleteGroup(KConfig::Notify);
            continue;
        }
        const QVariantMap values = it.value().toMap();
        for (auto v = values.cbegin(); v != values.cend(); ++v) writeValue(g, v.key(), v.value());
    }
    config.sync();
    ++m_revision;
    Q_EMIT changed();
}

void Sys::removeGroup(const QString &file, const QString &group)
{
    KConfig config(file, KConfig::SimpleConfig);
    KConfigGroup g = groupOf(config, group);
    g.deleteGroup(KConfig::Notify);
    config.sync();
    ++m_revision;
    Q_EMIT changed();
}

QStringList Sys::groups(const QString &file, const QString &group) const
{
    KConfig config(file, KConfig::FullConfig);
    return group.isEmpty() ? config.groupList() : groupOf(config, group).groupList();
}

namespace
{
// arguments typed like the method expects them: QML only has doubles,
// D-Bus wants "u", "i", "b" … (the signature comes from introspection)
QVariantList typedArgs(QDBusInterface &iface, const QString &method, const QVariantList &args)
{
    const QMetaObject *meta = iface.metaObject();
    for (int i = meta->methodOffset(); i < meta->methodCount(); ++i) {
        const QMetaMethod m = meta->method(i);
        if (QString::fromLatin1(m.name()) != method || m.parameterCount() != args.size()) {
            continue;
        }
        QVariantList out;
        for (int p = 0; p < args.size(); ++p) {
            QVariant v = args.at(p);
            const QMetaType type = m.parameterMetaType(p);
            if (type.isValid() && v.metaType() != type && v.canConvert(type)) {
                v.convert(type);
            }
            out << v;
        }
        return out;
    }
    return args;
}
}

QVariant Sys::call(const QString &bus, const QString &service, const QString &path, const QString &iface,
                   const QString &method, const QVariantList &args)
{
    QDBusInterface target(service, path, iface, busOf(bus));
    target.setTimeout(5000);
    const QDBusMessage reply = target.callWithArgumentList(QDBus::Block, method, typedArgs(target, method, args));
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    return plain(reply.arguments().first());
}

void Sys::callAsync(const QString &bus, const QString &service, const QString &path, const QString &iface,
                    const QString &method, const QVariantList &args)
{
    QDBusInterface target(service, path, iface, busOf(bus));
    target.setInteractiveAuthorizationAllowed(true);
    target.setTimeout(120000);
    const QDBusPendingCall call = target.asyncCallWithArgumentList(method, typedArgs(target, method, args));
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, method](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<> reply = *w;
        Q_EMIT callFinished(method, !reply.isError(), reply.isError() ? reply.error().message() : QString());
    });
}

QVariant Sys::prop(const QString &bus, const QString &service, const QString &path, const QString &iface,
                       const QString &name) const
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    msg.setArguments({iface, name});
    const QDBusMessage reply = busOf(bus).call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    return plain(reply.arguments().first());
}

bool Sys::setProp(const QString &bus, const QString &service, const QString &path, const QString &iface,
                      const QString &name, const QVariant &value, const QString &type)
{
    // QML numbers are doubles; the property may want another type
    QVariant typed = value;
    if (type == u"u") typed = QVariant::fromValue(uint(value.toDouble()));
    else if (type == u"i") typed = QVariant::fromValue(int(value.toDouble()));
    else if (type == u"b") typed = QVariant::fromValue(value.toBool());
    else if (type == u"s") typed = QVariant::fromValue(value.toString());
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Set"_s);
    msg.setArguments({iface, name, QVariant::fromValue(QDBusVariant(typed))});
    msg.setInteractiveAuthorizationAllowed(true);
    const QDBusMessage reply = busOf(bus).call(msg, QDBus::Block, 30000);
    const bool ok = reply.type() == QDBusMessage::ReplyMessage;
    // the revision also goes up after a failure: the pages read the real
    // value again and so take a switch back that did not work
    ++m_revision;
    Q_EMIT changed();
    if (!ok) {
        Q_EMIT callFinished(u"setProp"_s, false, reply.errorMessage());
    }
    return ok;
}

void Sys::setPropAsync(const QString &bus, const QString &service, const QString &path, const QString &iface,
                       const QString &name, const QVariant &value, const QString &type)
{
    QVariant typed = value;
    if (type == u"u") typed = QVariant::fromValue(uint(value.toDouble()));
    else if (type == u"i") typed = QVariant::fromValue(int(value.toDouble()));
    else if (type == u"b") typed = QVariant::fromValue(value.toBool());
    else if (type == u"s") typed = QVariant::fromValue(value.toString());
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Set"_s);
    msg.setArguments({iface, name, QVariant::fromValue(QDBusVariant(typed))});
    msg.setInteractiveAuthorizationAllowed(true);
    // long: the system may ask for a password first
    Async::call(this, busOf(bus), msg, [this](const Async::Reply &r) {
        ++m_revision;
        Q_EMIT changed();
        Q_EMIT callFinished(u"setProp"_s, r.ok, r.error);
    }, 120000);
}

void Sys::callThen(QObject *owner, const QString &bus, const QString &service, const QString &path, const QString &iface,
                   const QString &method, const QVariantList &args, const QJSValue &then)
{
    if (!owner) return;
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, iface, method);
    for (const QVariant &a : args) {
        const bool whole = a.typeId() == QMetaType::Double && a.toDouble() == double(int(a.toDouble()));
        msg << (whole ? QVariant(int(a.toDouble())) : a);
    }
    Async::call(owner, busOf(bus), msg, [owner, then](const Async::Reply &r) {
        QJSEngine *engine = qjsEngine(owner);
        if (!engine || !then.isCallable()) return;
        const QJSValue value = r.ok && !r.arguments.isEmpty() ? engine->toScriptValue(plain(r.arguments.first())) : QJSValue();
        QJSValue(then).call({value, QJSValue(r.error)});
    }, 5000);
}

void Sys::emitSignal(const QString &path, const QString &iface, const QString &name, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createSignal(path, iface, name);
    for (const QVariant &a : args) {
        msg << (a.typeId() == QMetaType::Double ? QVariant(int(a.toDouble())) : a);
    }
    QDBusConnection::sessionBus().send(msg);
}

QStringList Sys::fontFamilies(bool fixed) const
{
    QStringList out;
    for (const QString &f : QFontDatabase::families()) {
        if (QFontDatabase::isPrivateFamily(f)) continue;
        if (fixed && !QFontDatabase::isFixedPitch(f)) continue;
        out << f;
    }
    return out;
}

static QStringList keyNames(const QList<int> &keys)
{
    QStringList out;
    for (int k : keys) {
        if (k != 0) out << QKeySequence(k).toString(QKeySequence::PortableText);
    }
    return out;
}

QVariantList Sys::shortcuts() const
{
    QVariantList out;
    QDBusInterface accel(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s);
    const QDBusMessage comps = accel.call(u"allComponents"_s);
    if (comps.type() != QDBusMessage::ReplyMessage || comps.arguments().isEmpty()) return out;
    const QList<QDBusObjectPath> paths = qdbus_cast<QList<QDBusObjectPath>>(comps.arguments().first());
    for (const QDBusObjectPath &path : paths) {
        QDBusMessage call = QDBusMessage::createMethodCall(u"org.kde.kglobalaccel"_s, path.path(), u"org.kde.kglobalaccel.Component"_s, u"allShortcutInfos"_s);
        const QDBusMessage reply = QDBusConnection::sessionBus().call(call);
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) continue;
        const QDBusArgument arg = reply.arguments().first().value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            QString contextUnique, contextName, component, componentName, action, name;
            QList<int> keys, defaults;
            arg.beginStructure();
            // order of KGlobalShortcutInfo on the bus
            arg >> action >> name >> component >> componentName >> contextUnique >> contextName;
            arg >> keys >> defaults;
            arg.endStructure();
            if (contextUnique != u"default"_s) continue;
            out << QVariantMap{{u"component"_s, component}, {u"componentName"_s, componentName.isEmpty() ? component : componentName},
                               {u"action"_s, action}, {u"name"_s, name.isEmpty() ? action : name},
                               {u"keys"_s, keyNames(keys)}, {u"defaults"_s, keyNames(defaults)}};
        }
        arg.endArray();
    }
    return out;
}

bool Sys::setShortcut(const QString &component, const QString &action, const QStringList &keys)
{
    QList<int> ints;
    for (const QString &k : keys) {
        const QKeySequence seq = QKeySequence::fromString(k, QKeySequence::PortableText);
        if (!seq.isEmpty()) ints << seq[0].toCombined();
    }
    QDBusInterface accel(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s);
    // actionId: component unique, action unique, component friendly, action friendly
    const QStringList id = {component, action, QString(), QString()};
    const QDBusMessage reply = accel.call(u"setForeignShortcut"_s, id, QVariant::fromValue(ints));
    return reply.type() == QDBusMessage::ReplyMessage;
}

QString Sys::keyText(const QVariant &sequence) const
{
    const QKeySequence seq = sequence.canConvert<QKeySequence>() ? sequence.value<QKeySequence>()
                                                                 : QKeySequence::fromString(sequence.toString(), QKeySequence::PortableText);
    return seq.toString(QKeySequence::NativeText);
}

QString Sys::keyPortable(const QVariant &sequence) const
{
    const QKeySequence seq = sequence.canConvert<QKeySequence>() ? sequence.value<QKeySequence>()
                                                                 : QKeySequence::fromString(sequence.toString(), QKeySequence::PortableText);
    return seq.toString(QKeySequence::PortableText);
}

QVariantList Sys::kwinScripts() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString lang = QLocale().name().section(u'_', 0, 0);
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"kwin/scripts"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            QFile meta(fi.absoluteFilePath() + u"/metadata.json"_s);
            if (seen.contains(fi.fileName()) || !meta.open(QIODevice::ReadOnly)) continue;
            const QJsonObject plugin = QJsonDocument::fromJson(meta.readAll()).object().value(u"KPlugin"_s).toObject();
            const QString id = plugin.value(u"Id"_s).toString(fi.fileName());
            seen.insert(fi.fileName());
            auto local = [&](const QString &key) {
                return plugin.value(key + u'[' + lang + u']').toString(plugin.value(key).toString());
            };
            out << QVariantMap{{u"id"_s, id}, {u"name"_s, local(u"Name"_s).isEmpty() ? id : local(u"Name"_s)},
                               {u"description"_s, local(u"Description"_s)}, {u"icon"_s, plugin.value(u"Icon"_s).toString()},
                               {u"byDefault"_s, plugin.value(u"EnabledByDefault"_s).toBool()}};
        }
    }
    return out;
}

QVariantList Sys::kdedModules() const
{
    QVariantList out;
    for (const KPluginMetaData &m : KPluginMetaData::findPlugins(u"kf6/kded"_s)) {
        const QJsonObject raw = m.rawData();
        const bool startup = raw.value(u"X-KDE-Kded-autoload"_s).toVariant().toBool();
        const bool onDemand = raw.value(u"X-KDE-Kded-load-on-demand"_s).toVariant().toBool();
        if (!startup && !onDemand) continue;
        out << QVariantMap{{u"id"_s, m.pluginId()}, {u"name"_s, m.name().isEmpty() ? m.pluginId() : m.name()},
                           {u"description"_s, m.description()}, {u"startup"_s, startup}, {u"onDemand"_s, onDemand}};
    }
    return out;
}

QVariantList Sys::virtualKeyboards() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList({u"*.desktop"_s}, QDir::Files, QDir::Name)) {
            if (seen.contains(fi.fileName())) continue;
            seen.insert(fi.fileName());
            KDesktopFile file(fi.absoluteFilePath());
            if (!file.desktopGroup().readEntry("X-KDE-Wayland-VirtualKeyboard", false)) continue;
            out << QVariantMap{{u"value"_s, fi.absoluteFilePath()}, {u"text"_s, file.readName()}};
        }
    }
    return out;
}

QVariantList Sys::searchProviders() const
{
    QVariantList out;
    QSet<QString> seen;
    // the user's own folder comes first, so it overrides the system's
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"kf6/searchproviders"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList({u"*.desktop"_s}, QDir::Files, QDir::Name)) {
            const QString id = fi.completeBaseName();
            if (seen.contains(id)) continue;
            seen.insert(id);
            KDesktopFile file(fi.absoluteFilePath());
            const KConfigGroup g = file.desktopGroup();
            if (g.readEntry("Hidden", false)) continue;
            out << QVariantMap{{u"id"_s, id}, {u"name"_s, file.readName()}, {u"keys"_s, g.readEntry("Keys", QStringList())}};
        }
    }
    return out;
}

static QVariantMap mimeInfo(const QMimeType &m)
{
    return {{u"name"_s, m.name()}, {u"comment"_s, m.comment()}, {u"patterns"_s, m.globPatterns()},
            {u"icon"_s, m.iconName()}, {u"genericIcon"_s, m.genericIconName()}};
}

QVariantList Sys::mimeTypes(const QString &query, int limit) const
{
    QVariantList out;
    const QString q = query.trimmed().toLower();
    if (q.isEmpty()) return out;
    QList<QMimeType> all = QMimeDatabase().allMimeTypes();
    std::sort(all.begin(), all.end(), [](const QMimeType &a, const QMimeType &b) { return a.comment().localeAwareCompare(b.comment()) < 0; });
    for (const QMimeType &m : std::as_const(all)) {
        if (m.isDefault()) continue;
        bool hit = m.name().contains(q) || m.comment().toLower().contains(q);
        for (const QString &p : m.globPatterns()) hit = hit || p.toLower().contains(q);
        if (!hit) continue;
        out << mimeInfo(m);
        if (out.size() >= limit) break;
    }
    return out;
}

QVariantList Sys::mimeTypesNamed(const QStringList &names) const
{
    QVariantList out;
    const QMimeDatabase db;
    for (const QString &n : names) {
        const QMimeType m = db.mimeTypeForName(n);
        if (m.isValid()) out << mimeInfo(m);
    }
    return out;
}

static QString localeText(const QString &code)
{
    const QLocale l(code);
    if (l.language() == QLocale::C) return code;
    QString lang = l.nativeLanguageName();
    if (!lang.isEmpty()) lang[0] = lang[0].toUpper();
    const QString land = l.nativeTerritoryName();
    return code.contains(u'_') && !land.isEmpty() ? lang + u" (" + land + u')' : lang;
}

QVariantList Sys::languages() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"locale"_s, QStandardPaths::LocateDirectory)) {
        for (const QString &code : QDir(base).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (seen.contains(code) || code.contains(u'@')) continue;
            if (!QFile::exists(base + u'/' + code + u"/LC_MESSAGES/plasmashell.mo"_s) && code != u"en_US"_s) continue;
            seen.insert(code);
            out << QVariantMap{{u"value"_s, code}, {u"text"_s, localeText(code)}};
        }
    }
    if (!seen.contains(u"en_US"_s)) out << QVariantMap{{u"value"_s, u"en_US"_s}, {u"text"_s, localeText(u"en_US"_s)}};
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"text"_s).toString().localeAwareCompare(b.toMap().value(u"text"_s).toString()) < 0;
    });
    return out;
}

QVariantList Sys::regions() const
{
    QVariantList out;
    QSet<QString> seen;
    QProcess p;
    p.start(u"locale"_s, {u"-a"_s});
    p.waitForFinished(5000);
    for (const QString &line : QString::fromUtf8(p.readAllStandardOutput()).split(u'\n')) {
        if (!line.endsWith(u".utf8"_s) || !line.contains(u'_')) continue;
        const QString code = line.section(u'.', 0, 0);
        if (code.contains(u'@') || seen.contains(code)) continue;
        seen.insert(code);
        out << QVariantMap{{u"value"_s, code + u".UTF-8"_s}, {u"text"_s, localeText(code)}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"text"_s).toString().localeAwareCompare(b.toMap().value(u"text"_s).toString()) < 0;
    });
    return out;
}

QVariantList Sys::dictionaries() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &dir : {u"/usr/share/hunspell"_s, u"/usr/share/myspell"_s}) {
        for (const QString &f : QDir(dir).entryList({u"*.dic"_s}, QDir::Files)) {
            const QString code = f.chopped(4);
            if (seen.contains(code) || code.startsWith(u"hyph"_s)) continue;
            seen.insert(code);
            out << QVariantMap{{u"value"_s, code}, {u"text"_s, localeText(code)}};
        }
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"text"_s).toString().localeAwareCompare(b.toMap().value(u"text"_s).toString()) < 0;
    });
    return out;
}

QVariantList Sys::soundThemes() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"sounds"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            const QString index = fi.absoluteFilePath() + u"/index.theme"_s;
            if (seen.contains(fi.fileName()) || !QFile::exists(index)) continue;
            const KConfig config(index, KConfig::SimpleConfig);   // must outlive the group
            const KConfigGroup g = config.group(u"Sound Theme"_s);
            if (g.readEntry("Hidden", false)) continue;
            seen.insert(fi.fileName());
            QString sample;
            for (const QString &name : {u"dialog-information"_s, u"message-new-instant"_s, u"bell"_s, u"complete"_s}) {
                for (const QString &ext : {u".oga"_s, u".ogg"_s, u".wav"_s}) {
                    const QString f = fi.absoluteFilePath() + u"/stereo/"_s + name + ext;
                    if (sample.isEmpty() && QFile::exists(f)) sample = f;
                }
            }
            out << QVariantMap{{u"id"_s, fi.fileName()}, {u"name"_s, g.readEntry("Name", fi.fileName())}, {u"sample"_s, sample}};
        }
    }
    return out;
}

QVariantList Sys::searchPlugins() const
{
    QVariantList out;
    auto add = [&out](const KPluginMetaData &m) {
        if (!m.isValid() || m.pluginId().isEmpty()) return;
        out << QVariantMap{{u"id"_s, m.pluginId()}, {u"name"_s, m.name().isEmpty() ? m.pluginId() : m.name()},
                           {u"description"_s, m.description()}, {u"icon"_s, m.iconName()},
                           {u"byDefault"_s, m.isEnabledByDefault()}};
    };
    for (const KPluginMetaData &m : KPluginMetaData::findPlugins(u"kf6/krunner"_s)) add(m);
    // runners other programs offer over D-Bus (file search, …)
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"krunner/dbusplugins"_s, QStandardPaths::LocateDirectory)) {
        for (const QString &f : QDir(dir).entryList({u"*.desktop"_s, u"*.json"_s}, QDir::Files)) {
            if (f.endsWith(u".json"_s)) {
                add(KPluginMetaData::fromJsonFile(dir + u'/' + f));
                continue;
            }
            KDesktopFile file(dir + u'/' + f);
            const KConfigGroup g = file.desktopGroup();
            const QString id = g.readEntry("X-KDE-PluginInfo-Name", f.chopped(8));
            out << QVariantMap{{u"id"_s, id}, {u"name"_s, file.readName()}, {u"description"_s, file.readComment()},
                               {u"icon"_s, file.readIcon()}, {u"byDefault"_s, g.readEntry("X-KDE-PluginInfo-EnabledByDefault", true)}};
        }
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QStringList Sys::widgetStyles() const
{
    return QStyleFactory::keys();
}

QStringList Sys::gtkThemes() const
{
    QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"themes"_s, QStandardPaths::LocateDirectory);
    dirs.prepend(QDir::homePath() + u"/.themes"_s);
    QSet<QString> seen;
    for (const QString &dir : std::as_const(dirs)) {
        for (const QString &theme : QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString base = dir + u'/' + theme;
            if (QFile::exists(base + u"/gtk-3.0/gtk.css"_s) || QFile::exists(base + u"/gtk-4.0/gtk.css"_s)) seen.insert(theme);
        }
    }
    // Breeze is built in (it comes with KDE's GTK config) and Adwaita with GTK
    seen.insert(u"Breeze"_s);
    seen.insert(u"Adwaita"_s);
    QStringList out(seen.begin(), seen.end());
    std::sort(out.begin(), out.end(), [](const QString &a, const QString &b) { return a.localeAwareCompare(b) < 0; });
    return out;
}

namespace {
const QString kGtkBegin = u"/* ReBreeze GTK theme: begin */"_s;
const QString kGtkEnd = u"/* ReBreeze GTK theme: end */"_s;
// folders of the user's themes that Flatpak apps get to read
const QStringList kThemeDirs = {u"~/.themes:ro"_s, u"xdg-data/themes:ro"_s};

// the folder of an installed theme that has GTK 4 styles, or ""
QString gtk4ThemeDir(const QString &theme)
{
    QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"themes"_s, QStandardPaths::LocateDirectory);
    dirs.prepend(QDir::homePath() + u"/.themes"_s);
    for (const QString &dir : std::as_const(dirs)) {
        const QString base = dir + u'/' + theme + u"/gtk-4.0"_s;
        if (QFile::exists(base + u"/gtk.css"_s)) return base;
    }
    return {};
}

// a GKeyFile as sections of key=value lines, kept in their order
struct KeyFile {
    QList<QPair<QString, QList<QPair<QString, QString>>>> sections;
    bool read(const QString &path)
    {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly)) return false;
        for (const QString &raw : QString::fromUtf8(f.readAll()).split(u'\n')) {
            const QString line = raw.trimmed();
            if (line.isEmpty() || line.startsWith(u'#')) continue;
            if (line.startsWith(u'[') && line.endsWith(u']')) { sections.append({line.mid(1, line.size() - 2), {}}); continue; }
            const qsizetype eq = line.indexOf(u'=');
            if (eq < 0 || sections.isEmpty()) continue;
            sections.last().second.append({line.left(eq).trimmed(), line.mid(eq + 1).trimmed()});
        }
        return true;
    }
    QString value(const QString &section, const QString &key) const
    {
        for (const auto &s : sections)
            if (s.first == section)
                for (const auto &kv : s.second)
                    if (kv.first == key) return kv.second;
        return {};
    }
    void set(const QString &section, const QString &key, const QString &value)
    {
        for (auto &s : sections) {
            if (s.first != section) continue;
            for (qsizetype i = 0; i < s.second.size(); ++i) {
                if (s.second[i].first != key) continue;
                if (value.isEmpty()) s.second.removeAt(i);
                else s.second[i].second = value;
                return;
            }
            if (!value.isEmpty()) s.second.append({key, value});
            return;
        }
        if (!value.isEmpty()) sections.append({section, {{key, value}}});
    }
    bool write(const QString &path) const
    {
        QString out;
        for (const auto &s : sections) {
            if (s.second.isEmpty()) continue;
            if (!out.isEmpty()) out += u'\n';
            out += u'[' + s.first + u"]\n"_s;
            for (const auto &kv : s.second) out += kv.first + u'=' + kv.second + u'\n';
        }
        QDir().mkpath(QFileInfo(path).absolutePath());
        if (out.isEmpty()) return !QFile::exists(path) || QFile::remove(path);
        QSaveFile f(path);
        if (!f.open(QIODevice::WriteOnly)) return false;
        f.write(out.toUtf8());
        return f.commit();
    }
};

QString flatpakOverrides()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/flatpak/overrides/global"_s;
}
}

void Sys::applyGtkTheme(const QString &theme, bool flatpak)
{
    const bool builtIn = theme.isEmpty() || theme == u"Breeze"_s || theme == u"Adwaita"_s || theme == u"Default"_s;
    const QString gtk4 = builtIn ? QString() : gtk4ThemeDir(theme);
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const bool dark = KConfig(config + u"/gtk-4.0/settings.ini"_s, KConfig::SimpleConfig)
                          .group(u"Settings"_s).readEntry("gtk-application-prefer-dark-theme", false);

    // GTK 4: libadwaita apps only take the user's own gtk.css; the theme is
    // imported there in a marked block, after KDE's colours
    {
        const QString path = config + u"/gtk-4.0/gtk.css"_s;
        QString css;
        QFile in(path);
        if (in.open(QIODevice::ReadOnly)) css = QString::fromUtf8(in.readAll());
        in.close();
        const qsizetype b = css.indexOf(kGtkBegin);
        const qsizetype e = css.indexOf(kGtkEnd);
        if (b >= 0 && e > b) {
            qsizetype end = e + kGtkEnd.size();
            if (end < css.size() && css.at(end) == u'\n') ++end;
            css.remove(b, end - b);
        }
        if (!gtk4.isEmpty()) {
            const QString file = dark && QFile::exists(gtk4 + u"/gtk-dark.css"_s) ? gtk4 + u"/gtk-dark.css"_s : gtk4 + u"/gtk.css"_s;
            if (!css.isEmpty() && !css.endsWith(u'\n')) css += u'\n';
            css += kGtkBegin + u"\n@import url(\""_s + QUrl::fromLocalFile(file).toString() + u"\");\n"_s + kGtkEnd + u'\n';
        }
        if (!css.trimmed().isEmpty() || QFile::exists(path)) {
            QDir().mkpath(config + u"/gtk-4.0"_s);
            QSaveFile out(path);
            if (out.open(QIODevice::WriteOnly)) {
                out.write(css.toUtf8());
                out.commit();
            }
        }
    }

    // Flatpak: the theme folders read-only and the theme by name; the
    // built-in themes come through the portal by themselves
    KeyFile overrides;
    // a file that exists but cannot be read stays as it is (it would be written back empty)
    const bool overridesRead = overrides.read(flatpakOverrides());
    const bool overridesUsable = overridesRead || !QFile::exists(flatpakOverrides());
    const QString fsBefore = overrides.value(u"Context"_s, u"filesystems"_s);
    const QString envBefore = overrides.value(u"Environment"_s, u"GTK_THEME"_s);
    QStringList fs = fsBefore.split(u';', Qt::SkipEmptyParts);
    const bool give = flatpak && !builtIn;
    for (const QString &d : kThemeDirs) {
        fs.removeAll(d);
        if (give) fs.append(d);
    }
    overrides.set(u"Context"_s, u"filesystems"_s, fs.isEmpty() ? QString() : fs.join(u';') + u';');
    overrides.set(u"Environment"_s, u"GTK_THEME"_s, give ? theme : QString());
    // written only when something changes (the file may hold other overrides)
    if (overridesUsable && (overrides.value(u"Context"_s, u"filesystems"_s) != fsBefore || overrides.value(u"Environment"_s, u"GTK_THEME"_s) != envBefore))
        overrides.write(flatpakOverrides());
    touch();
}

bool Sys::gtkThemeForFlatpak() const
{
    KeyFile overrides;
    if (!overrides.read(flatpakOverrides())) return false;
    return overrides.value(u"Context"_s, u"filesystems"_s).split(u';').contains(kThemeDirs.first())
        || !overrides.value(u"Environment"_s, u"GTK_THEME"_s).isEmpty();
}

namespace {
// a GTK colour expression: #hex, a name, rgb()/rgba(), @name, alpha(),
// shade() and mix(); invalid if it is something else
QColor gtkColor(const QString &expr, const QHash<QString, QString> &defs, int depth = 0)
{
    const QString e = expr.trimmed();
    if (depth > 12 || e.isEmpty()) return {};
    if (e.startsWith(u'@')) return gtkColor(defs.value(e.mid(1)), defs, depth + 1);
    const qsizetype open = e.indexOf(u'(');
    if (open > 0 && e.endsWith(u')')) {
        const QString fn = e.left(open).trimmed();
        // the arguments, split at the commas of this level
        QStringList args;
        int level = 0;
        QString cur;
        for (const QChar c : e.mid(open + 1, e.size() - open - 2)) {
            if (c == u'(') ++level;
            if (c == u')') --level;
            if (c == u',' && level == 0) { args << cur; cur.clear(); continue; }
            cur += c;
        }
        args << cur;
        if (fn == u"rgb"_s || fn == u"rgba"_s) {
            if (args.size() < 3) return {};
            auto part = [](const QString &v) { const QString t = v.trimmed(); return t.endsWith(u'%') ? t.chopped(1).toDouble() * 2.55 : t.toDouble(); };
            QColor c(qBound(0, int(part(args[0])), 255), qBound(0, int(part(args[1])), 255), qBound(0, int(part(args[2])), 255));
            if (args.size() > 3) c.setAlphaF(qBound(0.0, args[3].trimmed().toDouble(), 1.0));
            return c;
        }
        if (fn == u"alpha"_s && args.size() == 2) {
            QColor c = gtkColor(args[0], defs, depth + 1);
            if (c.isValid()) c.setAlphaF(qBound(0.0, c.alphaF() * args[1].trimmed().toDouble(), 1.0));
            return c;
        }
        if (fn == u"shade"_s && args.size() == 2) {
            const QColor c = gtkColor(args[0], defs, depth + 1);
            const double f = args[1].trimmed().toDouble();
            if (!c.isValid()) return {};
            QColor h = c.toHsl();
            const double l = qBound(0.0, h.lightnessF() * f, 1.0);
            const double sat = qBound(0.0, h.hslSaturationF() * f, 1.0);
            return QColor::fromHslF(h.hslHueF(), sat, l, c.alphaF()).toRgb();
        }
        if (fn == u"mix"_s && args.size() == 3) {
            const QColor a = gtkColor(args[0], defs, depth + 1), b = gtkColor(args[1], defs, depth + 1);
            const double f = args[2].trimmed().toDouble();
            if (!a.isValid() || !b.isValid()) return {};
            return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * f, a.greenF() + (b.greenF() - a.greenF()) * f,
                                    a.blueF() + (b.blueF() - a.blueF()) * f, a.alphaF() + (b.alphaF() - a.alphaF()) * f);
        }
        return {};
    }
    return QColor::fromString(e);
}
}

QVariantMap Sys::gtkThemeColors(const QString &theme) const
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const bool dark = KConfig(config + u"/gtk-3.0/settings.ini"_s, KConfig::SimpleConfig)
                          .group(u"Settings"_s).readEntry("gtk-application-prefer-dark-theme", false);
    QVariantMap out;
    auto put = [&out](const char *key, const QColor &c) { if (c.isValid()) out.insert(QString::fromLatin1(key), c.name(QColor::HexArgb)); };
    // Adwaita is built into GTK: its colours as GTK 3 has them
    if (theme == u"Adwaita"_s || theme == u"Adwaita-dark"_s) {
        const bool d = dark || theme.endsWith(u"-dark"_s);
        put("bg", QColor(d ? u"#353535"_s : u"#f6f5f4"_s));
        put("fg", QColor(d ? u"#eeeeec"_s : u"#2e3436"_s));
        put("base", QColor(d ? u"#2d2d2d"_s : u"#ffffff"_s));
        put("text", QColor(d ? u"#ffffff"_s : u"#000000"_s));
        put("accent", QColor(d ? u"#15539e"_s : u"#3584e4"_s));
        put("header", QColor(d ? u"#2d2d2d"_s : u"#ebebeb"_s));
        out.insert(u"found"_s, true);
        return out;
    }
    QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"themes"_s, QStandardPaths::LocateDirectory);
    dirs.prepend(QDir::homePath() + u"/.themes"_s);
    QString css;
    for (const QString &dir : std::as_const(dirs)) {
        for (const QString sub : {u"/gtk-3.0/"_s, u"/gtk-4.0/"_s}) {
            const QString base = dir + u'/' + theme + sub;
            const QString file = dark && QFile::exists(base + u"gtk-dark.css"_s) ? base + u"gtk-dark.css"_s : base + u"gtk.css"_s;
            QFile f(file);
            if (f.open(QIODevice::ReadOnly)) { css = QString::fromUtf8(f.readAll()); break; }
        }
        if (!css.isEmpty()) break;
    }
    QHash<QString, QString> defs;
    static const QRegularExpression define(u"@define-color\\s+([\\w-]+)\\s+([^;]+);"_s);
    for (auto it = define.globalMatch(css); it.hasNext();) {
        const auto m = it.next();
        defs.insert(m.captured(1), m.captured(2));
    }
    auto pick = [&](std::initializer_list<const char *> names) {
        for (const char *n : names) {
            const QString v = defs.value(QString::fromLatin1(n));
            if (v.isEmpty()) continue;
            const QColor c = gtkColor(v, defs);
            if (c.isValid()) return c;
        }
        return QColor();
    };
    const QColor bg = pick({"theme_bg_color", "window_bg_color", "bg_color"});
    put("bg", bg);
    put("fg", pick({"theme_fg_color", "window_fg_color", "fg_color"}));
    QColor base = pick({"theme_base_color", "view_bg_color", "base_color"});
    // a see-through view colour lies on the window
    if (base.isValid() && bg.isValid() && base.alphaF() < 1.0) {
        const double a = base.alphaF();
        base = QColor::fromRgbF(bg.redF() * (1 - a) + base.redF() * a, bg.greenF() * (1 - a) + base.greenF() * a, bg.blueF() * (1 - a) + base.blueF() * a);
    }
    put("base", base);
    put("text", pick({"theme_text_color", "view_fg_color", "text_color", "theme_fg_color"}));
    put("accent", pick({"theme_selected_bg_color", "accent_bg_color", "selected_bg_color", "accent_color"}));
    QColor header = pick({"headerbar_bg_color", "theme_titlebar_background", "titlebar_bg_color"});
    if (header.isValid() && header.alphaF() < 0.5) header = QColor();
    put("header", header);
    out.insert(u"found"_s, bg.isValid());
    return out;
}

QVariantList Sys::lookAndFeels() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString lang = QLocale().name().section(u'_', 0, 0);
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"plasma/look-and-feel"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            if (seen.contains(fi.fileName())) continue;
            QFile meta(fi.absoluteFilePath() + u"/metadata.json"_s);
            if (!meta.open(QIODevice::ReadOnly)) continue;
            const QJsonObject plugin = QJsonDocument::fromJson(meta.readAll()).object().value(u"KPlugin"_s).toObject();
            const QString preview = fi.absoluteFilePath() + u"/contents/previews/preview.png"_s;
            seen.insert(fi.fileName());
            const QString splash = fi.absoluteFilePath() + u"/contents/previews/splash.png"_s;
            out << QVariantMap{{u"id"_s, fi.fileName()},
                               {u"name"_s, plugin.value(u"Name["_s + lang + u']').toString(plugin.value(u"Name"_s).toString(fi.fileName()))},
                               {u"preview"_s, QFile::exists(preview) ? preview : QString()},
                               {u"hasSplash"_s, QFileInfo::exists(fi.absoluteFilePath() + u"/contents/splash"_s)},
                               {u"splashPreview"_s, QFile::exists(splash) ? splash : QString()}};
        }
    }
    return out;
}

QVariantList Sys::wallpapers() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString lang = QLocale().name().section(u'_', 0, 0);
    const QStringList images = {u"*.jpg"_s, u"*.jpeg"_s, u"*.png"_s, u"*.webp"_s, u"*.avif"_s};
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"wallpapers"_s, QStandardPaths::LocateDirectory)) {
        const QDir dir(base);
        for (const QFileInfo &fi : dir.entryInfoList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot, QDir::Name)) {
            if (seen.contains(fi.fileName())) continue;
            QVariantMap w;
            if (fi.isDir()) {
                const QString contents = fi.absoluteFilePath() + u"/contents"_s;
                QString preview = contents + u"/screenshot.png"_s;
                if (!QFile::exists(preview)) {
                    const QFileInfoList imgs = QDir(contents + u"/images"_s).entryInfoList(images, QDir::Files, QDir::Size | QDir::Reversed);
                    if (imgs.isEmpty()) continue;
                    preview = imgs.first().absoluteFilePath();
                }
                QString name = fi.fileName();
                QFile meta(fi.absoluteFilePath() + u"/metadata.json"_s);
                if (meta.open(QIODevice::ReadOnly)) {
                    const QJsonObject plugin = QJsonDocument::fromJson(meta.readAll()).object().value(u"KPlugin"_s).toObject();
                    name = plugin.value(u"Name["_s + lang + u']').toString(plugin.value(u"Name"_s).toString(name));
                }
                w = {{u"id"_s, fi.absoluteFilePath()}, {u"name"_s, name}, {u"preview"_s, preview}};
            } else if (QDir::match(images, fi.fileName())) {
                w = {{u"id"_s, fi.absoluteFilePath()}, {u"name"_s, fi.completeBaseName()}, {u"preview"_s, fi.absoluteFilePath()}};
            } else {
                continue;
            }
            seen.insert(fi.fileName());
            out << w;
        }
    }
    return out;
}

QString Sys::run(const QString &program, const QStringList &args) const
{
    QProcess p;
    p.start(program, args);
    if (!p.waitForFinished(5000)) {
        p.kill();
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}

void Sys::start(const QString &program, const QStringList &args)
{
    QProcess::startDetached(program, args);
}

QString Sys::readFile(const QString &path) const
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool Sys::exists(const QString &path) const
{
    return QFile::exists(path);
}

bool Sys::hasData(const QString &relative) const
{
    return !QStandardPaths::locate(QStandardPaths::GenericDataLocation, relative).isEmpty();
}

bool Sys::hasProgram(const QString &program) const
{
    return !QStandardPaths::findExecutable(program).isEmpty();
}

QString Sys::monitorName(const QString &connector) const
{
    // /sys/class/drm/card1-DP-3/edid: descriptor 0xFC holds the model name
    const QStringList cards = QDir(u"/sys/class/drm"_s).entryList({u"card*-"_s + connector}, QDir::Dirs | QDir::System);
    for (const QString &card : cards) {
        QFile f(u"/sys/class/drm/"_s + card + u"/edid"_s);
        if (!f.open(QIODevice::ReadOnly)) continue;
        const QByteArray edid = f.readAll();
        for (int off = 54; off + 18 <= qMin<qsizetype>(edid.size(), 126); off += 18) {
            if (edid.at(off) == 0 && edid.at(off + 1) == 0 && uchar(edid.at(off + 3)) == 0xFC) {
                return QString::fromLatin1(edid.mid(off + 5, 13)).section(u'\n', 0, 0).trimmed();
            }
        }
    }
    return {};
}

QVariantMap Sys::appInfo(const QString &desktopId) const
{
    const QString path = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, desktopId + u".desktop"_s);
    if (path.isEmpty()) {
        return {{u"name"_s, desktopId}, {u"icon"_s, u"application-x-executable"_s}, {u"found"_s, false}};
    }
    KDesktopFile file(path);
    return {{u"name"_s, file.readName()}, {u"icon"_s, file.readIcon()}, {u"found"_s, !file.noDisplay()}};
}

QVariantList Sys::appsFor(const QString &mimeType) const
{
    const KService::List services = mimeType == u"TerminalEmulator"
        ? KApplicationTrader::query([](const KService::Ptr &s) {
              return s->categories().contains(u"TerminalEmulator"_s) && !s->noDisplay();
          })
        : KApplicationTrader::queryByMimeType(mimeType);
    QVariantList out;
    QSet<QString> seen;
    for (const KService::Ptr &s : services) {
        if (s->noDisplay() || seen.contains(s->desktopEntryName())) continue;
        seen.insert(s->desktopEntryName());
        out << QVariantMap{{u"id"_s, s->desktopEntryName()}, {u"name"_s, s->name()}, {u"icon"_s, s->icon()}};
    }
    return out;
}

void Sys::setDefaultApp(const QStringList &mimeTypes, const QString &desktopId)
{
    // the same file and groups the KDE "Default Applications" module writes
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"mimeapps.list"_s, KConfig::NoGlobals, QStandardPaths::GenericConfigLocation);
    KConfigGroup defaults(config, u"Default Applications"_s);
    KConfigGroup added(config, u"Added Associations"_s);
    const QString entry = desktopId + u".desktop"_s;
    for (const QString &mime : mimeTypes) {
        defaults.writeXdgListEntry(mime, {entry});
        QStringList list = added.readXdgListEntry(mime);
        list.removeAll(entry);
        list.prepend(entry);
        added.writeXdgListEntry(mime, list);
    }
    config->sync();
    if (mimeTypes.contains(u"x-scheme-handler/http"_s)) {
        KConfigGroup general(KSharedConfig::openConfig(u"kdeglobals"_s), u"General"_s);
        general.writeEntry("BrowserApplication", entry, KConfig::Notify);
        general.sync();
    }
    QProcess::startDetached(u"kbuildsycoca6"_s, {});
    ++m_revision;
    Q_EMIT changed();
}

QStringList Sys::listDir(const QString &path, const QString &pattern) const
{
    return QDir(path).entryList({pattern}, QDir::Files, QDir::Name);
}

QVariantMap Sys::desktopFile(const QString &path) const
{
    KDesktopFile file(path);
    const KConfigGroup g = file.desktopGroup();
    return {{u"name"_s, file.readName()},
            {u"icon"_s, file.readIcon()},
            {u"comment"_s, file.readComment()},
            {u"hidden"_s, g.readEntry("Hidden", false)},
            {u"exec"_s, g.readEntry("Exec")}};
}

QString Sys::homePath() const
{
    return QDir::homePath();
}

QString Sys::randomPassword(int length) const
{
    static const QString chars = QStringLiteral("abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789");
    QString out;
    for (int i = 0; i < qBound(8, length, 63); ++i)
        out += chars.at(int(QRandomGenerator::system()->bounded(quint32(chars.size()))));
    return out;
}

QString Sys::configPath() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
}

QVariantList Sys::colorSchemes() const
{
    QVariantList out;
    QSet<QString> seen;
    const QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"color-schemes"_s, QStandardPaths::LocateDirectory);
    for (const QString &dir : dirs) {
        for (const QString &file : QDir(dir).entryList({u"*.colors"_s}, QDir::Files, QDir::Name)) {
            const QString id = file.chopped(7);
            if (seen.contains(id)) continue;
            seen.insert(id);
            KConfig config(dir + u'/' + file, KConfig::SimpleConfig);
            const auto color = [&](const char *group, const char *key) {
                const QList<int> c = KConfigGroup(&config, QString::fromLatin1(group)).readEntry(key, QList<int>());
                return c.size() >= 3 ? QColor(c[0], c[1], c[2]).name() : QString();
            };
            QString name = KConfigGroup(&config, u"General"_s).readEntry("Name", id);
            out << QVariantMap{{u"id"_s, id},
                               {u"name"_s, name},
                               {u"window"_s, color("Colors:Window", "BackgroundNormal")},
                               {u"view"_s, color("Colors:View", "BackgroundNormal")},
                               {u"text"_s, color("Colors:Window", "ForegroundNormal")},
                               {u"accent"_s, color("Colors:View", "DecorationFocus")}};
        }
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QString Sys::themeIcon(const QString &theme, const QString &name) const
{
    QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"icons/"_s + theme, QStandardPaths::LocateDirectory);
    dirs.prepend(QDir::homePath() + u"/.icons/"_s + theme);
    QString best;
    for (const QString &dir : dirs) {
        QDirIterator it(dir, {name + u".svg"_s, name + u".png"_s}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString path = it.next();
            // prefer scalable or large versions
            if (path.contains(u"scalable"_s) || path.contains(u"/64"_s) || path.contains(u"/48"_s)) return path;
            if (best.isEmpty()) best = path;
        }
        if (!best.isEmpty()) return best;
    }
    if (!best.isEmpty()) return best;
    // not in the theme itself: look where it inherits from, like the icon loader
    static thread_local int depth = 0;
    if (depth > 4) return {};
    for (const QString &dir : dirs) {
        if (!QFile::exists(dir + u"/index.theme"_s)) continue;
        const QStringList parents = KConfig(dir + u"/index.theme"_s, KConfig::SimpleConfig).group(u"Icon Theme"_s).readEntry("Inherits", QStringList());
        for (const QString &parent : parents) {
            if (parent == theme || parent == u"hicolor"_s) continue;
            ++depth;
            const QString found = themeIcon(parent, name);
            --depth;
            if (!found.isEmpty()) return found;
        }
        break;
    }
    return {};
}
