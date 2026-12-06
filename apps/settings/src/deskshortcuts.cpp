/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "deskshortcuts.h"
#include "registry.h"

#include <KApplicationTrader>
#include <KConfig>
#include <KConfigGroup>
#include <KDesktopFile>
#include <KLocalizedString>
#include <KService>
#include <KShell>

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QKeySequence>
#include <QHash>
#include <QLibrary>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>

#include <algorithm>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DeskShortcuts)

namespace
{
const QString service = u"org.kde.kglobalaccel"_s;
const QString commonPrefix = u"@common/"_s;

/*
    The common shortcuts (KStandardShortcut) live in KConfigGui, which this
    app does not link. Its functions are looked up at run time instead;
    the enum is passed as int, which is how the C++ ABI passes it anyway.
*/
struct Standard {
    using NameFn = QString (*)(int);
    using CategoryFn = int (*)(int);
    using ShortcutFn = const QList<QKeySequence> &(*)(int);
    using DefaultFn = QList<QKeySequence> (*)(int);
    using SaveFn = void (*)(int, const QList<QKeySequence> &);
    NameFn name = nullptr;
    NameFn label = nullptr;
    CategoryFn category = nullptr;
    ShortcutFn shortcut = nullptr;
    DefaultFn defaults = nullptr;
    SaveFn save = nullptr;
    bool ok = false;

    static Standard &get()
    {
        static Standard s;
        static bool loaded = false;
        if (!loaded) {
            loaded = true;
            QLibrary lib(u"KF6ConfigGui"_s, 6);
            if (lib.load()) {
                s.name = reinterpret_cast<NameFn>(lib.resolve("_ZN17KStandardShortcut4nameENS_16StandardShortcutE"));
                s.label = reinterpret_cast<NameFn>(lib.resolve("_ZN17KStandardShortcut5labelENS_16StandardShortcutE"));
                s.category = reinterpret_cast<CategoryFn>(lib.resolve("_ZN17KStandardShortcut8categoryENS_16StandardShortcutE"));
                s.shortcut = reinterpret_cast<ShortcutFn>(lib.resolve("_ZN17KStandardShortcut8shortcutENS_16StandardShortcutE"));
                s.defaults = reinterpret_cast<DefaultFn>(lib.resolve("_ZN17KStandardShortcut24hardcodedDefaultShortcutENS_16StandardShortcutE"));
                s.save = reinterpret_cast<SaveFn>(lib.resolve("_ZN17KStandardShortcut12saveShortcutENS_16StandardShortcutERK5QListI12QKeySequenceE"));
                s.ok = s.name && s.label && s.category && s.shortcut && s.defaults && s.save;
            }
        }
        return s;
    }
    // ids of the shortcuts KDE shows (AccelNone = 0 and hidden ones have
    // no category); the list ends where names run out
    QList<int> ids() const
    {
        QList<int> out;
        if (!ok) return out;
        for (int i = 1; i < 200; ++i) {
            if (name(i).isEmpty()) break;
            if (category(i) >= 0) out << i;
        }
        return out;
    }
};

// KStandardShortcut::Category: File, Edit, Navigation, View, Settings, Help
QString categoryId(int c)
{
    static const QStringList ids = {u"file"_s, u"edit"_s, u"navigation"_s, u"view"_s, u"settings"_s, u"help"_s};
    return c >= 0 && c < ids.size() ? ids.at(c) : u"other"_s;
}
QString categoryName(const QString &id)
{
    if (id == u"file") return i18nc("@title common shortcuts", "Files");
    if (id == u"edit") return i18nc("@title common shortcuts", "Editing");
    if (id == u"navigation") return i18nc("@title common shortcuts", "Moving around");
    if (id == u"view") return i18nc("@title common shortcuts", "View");
    if (id == u"settings") return i18nc("@title common shortcuts", "Settings");
    if (id == u"help") return i18nc("@title common shortcuts", "Help");
    return i18nc("@title common shortcuts", "Other");
}

QStringList portable(const QList<QKeySequence> &keys)
{
    QStringList out;
    for (const QKeySequence &k : keys) {
        if (!k.isEmpty()) out << k.toString(QKeySequence::PortableText);
    }
    return out;
}
QStringList portable(const QList<int> &keys)
{
    QStringList out;
    for (int k : keys) {
        if (k != 0) out << QKeySequence(k).toString(QKeySequence::PortableText);
    }
    return out;
}
QList<QKeySequence> sequences(const QStringList &keys)
{
    QList<QKeySequence> out;
    for (const QString &k : keys) {
        const QKeySequence seq = QKeySequence::fromString(k, QKeySequence::PortableText);
        if (!seq.isEmpty()) out << seq;
    }
    return out;
}

QDBusMessage accelCall(const QString &method, const QVariantList &args = {})
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s, method);
    msg.setArguments(args);
    return QDBusConnection::sessionBus().call(msg, QDBus::Block, 5000);
}

QList<QDBusObjectPath> componentPaths()
{
    const QDBusMessage reply = accelCall(u"allComponents"_s);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    return qdbus_cast<QList<QDBusObjectPath>>(reply.arguments().first());
}

QVariant componentProperty(const QString &path, const QString &name)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    msg.setArguments({u"org.kde.kglobalaccel.Component"_s, name});
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return {};
    return reply.arguments().first().value<QDBusVariant>().variant();
}

struct Info {
    QString component, componentName, action, name;
    QList<int> keys, defaults;
};
QList<Info> shortcutInfos(const QString &path)
{
    QList<Info> out;
    QDBusMessage call = QDBusMessage::createMethodCall(service, path, u"org.kde.kglobalaccel.Component"_s, u"allShortcutInfos"_s);
    const QDBusMessage reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 5000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return out;
    const QDBusArgument arg = reply.arguments().first().value<QDBusArgument>();
    arg.beginArray();
    while (!arg.atEnd()) {
        Info info;
        QString contextUnique, contextName;
        arg.beginStructure();
        // order of KGlobalShortcutInfo on the bus
        arg >> info.action >> info.name >> info.component >> info.componentName >> contextUnique >> contextName;
        arg >> info.keys >> info.defaults;
        arg.endStructure();
        if (contextUnique == u"default") out << info;
    }
    arg.endArray();
    return out;
}

// the desktop file of an app or command group ("" if none)
QString desktopPath(const QString &component)
{
    if (!component.endsWith(u".desktop")) return {};
    QString path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"kglobalaccel/"_s + component);
    if (path.isEmpty()) path = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, component);
    return path;
}
}

DeskShortcuts::DeskShortcuts(QObject *parent)
    : QObject(parent)
{
}

QVariantList DeskShortcuts::components() const
{
    QVariantList out;
    for (const QDBusObjectPath &p : componentPaths()) {
        const QString id = componentProperty(p.path(), u"uniqueName"_s).toString();
        if (id.isEmpty()) continue;
        QString name = componentProperty(p.path(), u"friendlyName"_s).toString();
        QDBusMessage call = QDBusMessage::createMethodCall(service, p.path(), u"org.kde.kglobalaccel.Component"_s, u"isActive"_s);
        const QDBusMessage active = QDBusConnection::sessionBus().call(call, QDBus::Block, 3000);
        QString type = u"system"_s, icon, exec;
        const QString file = desktopPath(id);
        if (!file.isEmpty()) {
            KDesktopFile desktop(file);
            const bool command = desktop.desktopGroup().readEntry("X-KDE-GlobalAccel-CommandShortcut", false);
            type = command ? u"command"_s : u"app"_s;
            icon = desktop.readIcon();
            exec = desktop.desktopGroup().readEntry("Exec");
            if (name.isEmpty()) name = desktop.readName();
        } else if (const KService::Ptr s = KService::serviceByDesktopName(id)) {
            // system parts that are also apps (KWin, Spectacle, …) bring an icon
            icon = s->icon();
        }
        if (icon.isEmpty()) icon = type == u"command" ? u"system-run"_s : u"preferences-desktop-keyboard"_s;
        out << QVariantMap{{u"id"_s, id}, {u"name"_s, name.isEmpty() ? id : name}, {u"icon"_s, icon}, {u"type"_s, type},
                           {u"active"_s, active.arguments().value(0).toBool()}, {u"exec"_s, exec}};
    }
    const Standard &std = Standard::get();
    QSet<QString> categories;
    for (int i : std.ids()) categories.insert(categoryId(std.category(i)));
    for (const QString &c : {u"file"_s, u"edit"_s, u"navigation"_s, u"view"_s, u"settings"_s, u"help"_s, u"other"_s}) {
        if (!categories.contains(c)) continue;
        out << QVariantMap{{u"id"_s, commonPrefix + c}, {u"name"_s, categoryName(c)}, {u"icon"_s, u"applications-all"_s},
                           {u"type"_s, u"common"_s}, {u"active"_s, true}, {u"exec"_s, QString()}};
    }
    return out;
}

QVariantList DeskShortcuts::actions() const
{
    QVariantList out;
    for (const QDBusObjectPath &p : componentPaths()) {
        for (const Info &info : shortcutInfos(p.path())) {
            out << QVariantMap{{u"component"_s, info.component}, {u"action"_s, info.action},
                               {u"name"_s, info.name.isEmpty() ? info.action : info.name},
                               {u"keys"_s, portable(info.keys)}, {u"defaults"_s, portable(info.defaults)}};
        }
    }
    const Standard &std = Standard::get();
    for (int i : std.ids()) {
        out << QVariantMap{{u"component"_s, commonPrefix + categoryId(std.category(i))}, {u"action"_s, std.name(i)},
                           {u"name"_s, std.label(i)}, {u"keys"_s, portable(std.shortcut(i))}, {u"defaults"_s, portable(std.defaults(i))}};
    }
    return out;
}

bool DeskShortcuts::setKeys(const QString &component, const QString &action, const QStringList &keys)
{
    if (component.startsWith(commonPrefix)) {
        const Standard &std = Standard::get();
        for (int i : std.ids()) {
            if (std.name(i) == action) {
                // writes kdeglobals [Shortcuts] and tells running apps
                std.save(i, sequences(keys));
                Q_EMIT changed();
                return true;
            }
        }
        return false;
    }
    QList<int> ints;
    for (const QKeySequence &seq : sequences(keys)) ints << seq[0].toCombined();
    // actionId: component unique, action unique, component friendly, action friendly
    const QStringList id = {component, action, QString(), QString()};
    const QDBusMessage reply = accelCall(u"setForeignShortcut"_s, {id, QVariant::fromValue(ints)});
    Q_EMIT changed();
    return reply.type() == QDBusMessage::ReplyMessage;
}

void DeskShortcuts::registerAction(const QString &component, const QString &componentName, const QString &action, const QString &actionName)
{
    accelCall(u"doRegister"_s, {QStringList{component, action, componentName, actionName}});
}

QVariantList DeskShortcuts::apps() const
{
    QVariantList out;
    const KService::List services = KApplicationTrader::query([](const KService::Ptr &s) {
        return !s->noDisplay() && !s->exec().isEmpty();
    });
    for (const KService::Ptr &s : services) {
        out << QVariantMap{{u"id"_s, s->storageId()}, {u"name"_s, s->name()}, {u"icon"_s, s->icon()}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QString DeskShortcuts::addApp(const QString &desktopFile)
{
    if (desktopFile.isEmpty()) return {};
    QString name;
    if (const KService::Ptr s = KService::serviceByStorageId(desktopFile)) name = s->name();
    // like KDE's module: registering a dummy action makes kglobalaccel
    // read the desktop file and offer its actions ("Launch", …)
    accelCall(u"doRegister"_s, {QStringList{desktopFile, QString(), name, QString()}});
    accelCall(u"unregister"_s, {desktopFile, QString()});
    Q_EMIT changed();
    return desktopFile;
}

QString DeskShortcuts::commandName(const QString &command) const
{
    const QStringList args = KShell::splitArgs(command.trimmed());
    return args.isEmpty() ? QString() : QFileInfo(args.first()).fileName();
}

QString DeskShortcuts::quotedPath(const QUrl &url) const
{
    return KShell::quoteArg(url.isLocalFile() ? url.toLocalFile() : url.toString());
}

QString DeskShortcuts::localFile(const QUrl &url) const
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString();
}

QString DeskShortcuts::addCommand(const QString &command, const QString &name)
{
    QString program = commandName(command);
    program.replace(QRegularExpression(u"[^A-Za-z0-9_.-]"_s), u"_"_s);
    if (program.isEmpty()) program = u"command"_s;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation);
    QDir().mkpath(dir);
    QString file = u"net.local."_s + program + u".desktop"_s;
    for (int i = 1; QFile::exists(dir + u'/' + file); ++i) {
        file = u"net.local.%1-%2.desktop"_s.arg(program).arg(i);
    }
    {
        KDesktopFile desktop(dir + u'/' + file);
        KConfigGroup g = desktop.desktopGroup();
        g.writeEntry("Type", u"Application"_s);
        g.writeEntry("Exec", command);
        g.writeEntry("Name", name.isEmpty() ? command : name);
        g.writeEntry("NoDisplay", true);
        g.writeEntry("StartupNotify", false);
        g.writeEntry("X-KDE-GlobalAccel-CommandShortcut", true);
        desktop.sync();
    }
    return addApp(file);
}

void DeskShortcuts::editCommand(const QString &component, const QString &command, const QString &name)
{
    const QString path = desktopPath(component);
    if (path.isEmpty()) return;
    {
        KDesktopFile desktop(path);
        KConfigGroup g = desktop.desktopGroup();
        g.writeEntry("Exec", command);
        g.writeEntry("Name", name.isEmpty() ? command : name);
        desktop.sync();
    }
    // like KDE's module: the file holds the command; registering again
    // gives the group its new name (keys stay)
    accelCall(u"doRegister"_s, {QStringList{component, u"_launch"_s, name.isEmpty() ? command : name, QString()}});
    Q_EMIT changed();
}

void DeskShortcuts::removeComponent(const QString &component)
{
    for (const QVariant &v : actions()) {
        const QVariantMap a = v.toMap();
        if (a.value(u"component"_s).toString() == component) accelCall(u"unregister"_s, {component, a.value(u"action"_s).toString()});
    }
    // a command's hidden desktop file goes too (only our own, writable one)
    const QString path = desktopPath(component);
    if (!path.isEmpty() && path.startsWith(QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation))) {
        KDesktopFile desktop(path);
        const bool command = desktop.desktopGroup().readEntry("X-KDE-GlobalAccel-CommandShortcut", false);
        if (command) QFile::remove(path);
    }
    Q_EMIT changed();
}

QVariantList DeskShortcuts::schemes() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"kcmkeys"_s, QStandardPaths::LocateDirectory)) {
        for (const QString &f : QDir(dir).entryList({u"*.kksrc"_s}, QDir::Files, QDir::Name)) {
            if (seen.contains(f)) continue;
            seen.insert(f);
            KConfig scheme(dir + u'/' + f, KConfig::SimpleConfig);
            out << QVariantMap{{u"name"_s, scheme.group(u"Settings"_s).readEntry("Name", f)}, {u"path"_s, dir + u'/' + f}};
        }
    }
    return out;
}

bool DeskShortcuts::exportScheme(const QUrl &url, const QStringList &components) const
{
    const QString path = localFile(url);
    if (path.isEmpty()) return false;
    QFile::remove(path);
    KConfig file(path, KConfig::SimpleConfig);
    const QSet<QString> wanted(components.cbegin(), components.cend());
    // the same layout as KDE's module: [component][Global Shortcuts] and
    // [StandardShortcuts], several keys separated by "; "
    for (const QVariant &v : actions()) {
        const QVariantMap a = v.toMap();
        const QString component = a.value(u"component"_s).toString();
        if (!wanted.contains(component)) continue;
        const QStringList keys = a.value(u"keys"_s).toStringList();
        const QString value = keys.isEmpty() ? u"none"_s : keys.join(u"; "_s);
        KConfigGroup g = component.startsWith(commonPrefix) ? file.group(u"StandardShortcuts"_s)
                                                            : file.group(component).group(u"Global Shortcuts"_s);
        g.writeEntry(a.value(u"action"_s).toString(), value);
    }
    return file.sync();
}

int DeskShortcuts::importScheme(const QString &path)
{
    if (!QFile::exists(path)) return -1;
    KConfig file(path, KConfig::SimpleConfig);
    int changes = 0;
    // only shortcuts that exist here change, like in KDE's module
    for (const QVariant &v : actions()) {
        const QVariantMap a = v.toMap();
        const QString component = a.value(u"component"_s).toString();
        const QString action = a.value(u"action"_s).toString();
        const KConfigGroup g = component.startsWith(commonPrefix) ? file.group(u"StandardShortcuts"_s)
                                                                  : file.group(component).group(u"Global Shortcuts"_s);
        if (!g.hasKey(action)) continue;
        QStringList keys;
        for (const QString &k : g.readEntry(action, QString()).split(QRegularExpression(u"[;\t]"_s), Qt::SkipEmptyParts)) {
            const QString t = k.trimmed();
            if (t.isEmpty() || t == u"none") continue;
            const QKeySequence seq = QKeySequence::fromString(t, QKeySequence::PortableText);
            if (!seq.isEmpty()) keys << seq.toString(QKeySequence::PortableText);
        }
        if (keys == a.value(u"keys"_s).toStringList()) continue;
        setKeys(component, action, keys);
        ++changes;
    }
    return changes;
}
