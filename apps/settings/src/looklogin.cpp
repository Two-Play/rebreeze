/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "looklogin.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QDataStream>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUrl>

#include <pwd.h>

#include <algorithm>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(LookLogin)

namespace
{
const QString sddmConfDir = u"/etc/sddm.conf.d"_s;
const QString sddmConf = u"/etc/sddm.conf"_s;
const QString plasmaLoginConf = u"/etc/plasmalogin.conf"_s;

// every key of a config (nested groups too) as "Group/Sub/Key"
void collect(const KConfigGroup &group, const QString &prefix, QVariantMap &out)
{
    const QMap<QString, QString> entries = group.entryMap();
    for (auto it = entries.begin(); it != entries.end(); ++it) {
        out.insert(prefix + it.key(), it.value());
    }
    for (const QString &sub : group.groupList()) {
        collect(group.group(sub), prefix + sub + u'/', out);
    }
}
void collectFile(const QString &path, QVariantMap &out)
{
    if (!QFileInfo::exists(path)) return;
    KConfig cfg(path, KConfig::SimpleConfig);
    for (const QString &g : cfg.groupList()) {
        collect(cfg.group(g), g + u'/', out);
    }
}
// the *.conf files of a folder, sorted like the login managers read them
QStringList confFiles(const QString &dir)
{
    QStringList out;
    for (const QFileInfo &fi : QDir(dir).entryInfoList({u"*.conf"_s}, QDir::Files, QDir::Name)) {
        out << fi.absoluteFilePath();
    }
    return out;
}
// "A/B/Key" → the group A/B of cfg
KConfigGroup groupOf(KConfig &cfg, const QStringList &path)
{
    KConfigGroup g = cfg.group(path.first());
    for (int i = 1; i < path.size(); ++i) g = g.group(path.at(i));
    return g;
}
QString readText(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
QString userConfig(const QString &name)
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u'/' + name;
}
QString homeOf(const char *user)
{
    const passwd *pw = getpwnam(user);
    return pw ? QString::fromLocal8Bit(pw->pw_dir) : QString();
}
// whether the package manager owns a path (themes of the system are
// removed with it, not here)
bool packaged(const QString &path)
{
    // without rpm nothing is known: such a theme counts as packaged (not removable)
    if (QStandardPaths::findExecutable(u"rpm"_s).isEmpty()) return true;
    // asked once per path (every page read would start rpm again)
    static QHash<QString, bool> known;
    const auto cached = known.constFind(path);
    if (cached != known.constEnd()) return cached.value();
    QProcess p;
    p.start(u"rpm"_s, {u"-qf"_s, path});
    const bool finished = p.waitForFinished(3000);
    // "not owned" is exit code 1; a timeout or a crash tells nothing: packaged
    const bool owned = !finished || p.exitStatus() != QProcess::NormalExit || p.exitCode() != 1;
    if (finished) known.insert(path, owned);
    return owned;
}
}

LookLogin::LookLogin(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<QMap<QString, QDBusUnixFileDescriptor>>();
}

QString LookLogin::manager() const
{
    // the display manager systemd starts (a link to its unit)
    const QString target = QFileInfo(u"/etc/systemd/system/display-manager.service"_s).symLinkTarget();
    if (target.endsWith(u"plasmalogin.service"_s)) return u"plasmalogin"_s;
    if (target.endsWith(u"sddm.service"_s)) return u"sddm"_s;
    // no link: ask systemd which of both is enabled
    for (const QString &dm : {u"plasmalogin"_s, u"sddm"_s}) {
        QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.systemd1"_s, u"/org/freedesktop/systemd1"_s,
                                                          u"org.freedesktop.systemd1.Manager"_s, u"GetUnitFileState"_s);
        msg << dm + u".service"_s;
        const QDBusMessage reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 3000);
        if (reply.type() == QDBusMessage::ReplyMessage && reply.arguments().value(0).toString() == u"enabled"_s) return dm;
    }
    if (target.isEmpty() && installed(u"sddm"_s)) return u"sddm"_s;
    return {};
}

bool LookLogin::installed(const QString &manager) const
{
    if (manager == u"sddm"_s) return QFileInfo::exists(u"/usr/bin/sddm"_s);
    if (manager == u"plasmalogin"_s) return QFileInfo::exists(u"/usr/bin/plasmalogin"_s);
    return false;
}

// ---- SDDM ------------------------------------------------------------

QVariantMap LookLogin::sddmSettings() const
{
    QVariantMap out;
    for (const QString &f : confFiles(u"/usr/lib/sddm/sddm.conf.d"_s)) collectFile(f, out);
    for (const QString &f : confFiles(sddmConfDir)) collectFile(f, out);
    collectFile(sddmConf, out);
    return out;
}

QVariantList LookLogin::sddmThemes() const
{
    QVariantList out;
    const QString dir = sddmSettings().value(u"Theme/ThemeDir"_s, u"/usr/share/sddm/themes"_s).toString();
    for (const QFileInfo &fi : QDir(dir).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        const QString path = fi.absoluteFilePath();
        if (!QFileInfo::exists(path + u"/metadata.desktop"_s)) continue;
        KConfig meta(path + u"/metadata.desktop"_s, KConfig::SimpleConfig);
        const KConfigGroup g = meta.group(u"SddmGreeterTheme"_s);
        // themes for the Qt 5 greeter do not run with SDDM on Qt 6 any more
        const QString configFile = g.readEntry("ConfigFile", QString());
        QString background;
        bool showClock = true;
        if (!configFile.isEmpty()) {
            KConfig conf(path + u'/' + configFile, KConfig::SimpleConfig);
            background = conf.group(u"General"_s).readEntry("background", QString());
            KConfig user(path + u'/' + configFile + u".user"_s, KConfig::SimpleConfig);
            const KConfigGroup ug = user.group(u"General"_s);
            background = ug.readEntry("background", background);
            showClock = ug.readEntry("showClock", true);
            if (ug.readEntry("type", QString()) == u"color"_s) background.clear();
        }
        if (!background.isEmpty() && QFileInfo(background).isRelative()) background = path + u'/' + background;
        const QString shot = g.readEntry("Screenshot", QString());
        out << QVariantMap{{u"id"_s, fi.fileName()},
                           {u"name"_s, g.readEntry("Name", fi.fileName())},
                           {u"description"_s, g.readEntry("Description", QString())},
                           {u"author"_s, g.readEntry("Author", QString())},
                           {u"preview"_s, shot.isEmpty() || !QFileInfo::exists(path + u'/' + shot) ? QString() : path + u'/' + shot},
                           {u"path"_s, path},
                           {u"configFile"_s, configFile.isEmpty() ? QString() : path + u'/' + configFile},
                           {u"background"_s, QFileInfo::exists(background) ? background : QString()},
                           {u"showClock"_s, showClock},
                           {u"removable"_s, !packaged(path)}};
    }
    return out;
}

QVariantMap LookLogin::sddmSaveArgs(const QVariantMap &values, const QString &themeId, const QString &background, bool showClock) const
{
    // the same arguments KDE's module sends (sddm-kcm, save())
    QVariantMap args;
    args[u"kde_settings.conf"_s] = sddmConfDir + u"/kde_settings.conf"_s;
    args[u"sddm.conf"_s] = sddmConf;
    if (!themeId.isEmpty()) args[u"kde_settings.conf/Theme/Current"_s] = themeId;
    args[u"kde_settings.conf/Autologin/User"_s] = values.value(u"Autologin/User"_s).toString();
    args[u"kde_settings.conf/Autologin/Session"_s] = values.value(u"Autologin/Session"_s).toString();
    const QVariant relogin = values.value(u"Autologin/Relogin"_s);
    args[u"kde_settings.conf/Autologin/Relogin"_s] = relogin.toString() == u"true"_s || (relogin.typeId() == QMetaType::Bool && relogin.toBool());
    args[u"kde_settings.conf/Users/MinimumUid"_s] = values.value(u"Users/MinimumUid"_s, 1000).toInt();
    args[u"kde_settings.conf/Users/MaximumUid"_s] = values.value(u"Users/MaximumUid"_s, 60000).toInt();
    args[u"kde_settings.conf/General/HaltCommand"_s] = values.value(u"General/HaltCommand"_s).toString();
    args[u"kde_settings.conf/General/RebootCommand"_s] = values.value(u"General/RebootCommand"_s).toString();

    const QVariantList themes = sddmThemes();
    for (const QVariant &v : themes) {
        const QVariantMap t = v.toMap();
        if (t.value(u"id"_s).toString() != themeId || t.value(u"configFile"_s).toString().isEmpty()) continue;
        args[u"theme.conf.user"_s] = t.value(u"configFile"_s).toString() + u".user"_s;
        if (!background.isEmpty()) {
            // [path, changed]: the helper copies a changed picture into the theme
            const bool dirty = background != t.value(u"background"_s).toString();
            args[u"theme.conf.user/General/background"_s] = QStringList{background, dirty ? u"true"_s : u"false"_s};
            args[u"theme.conf.user/General/type"_s] = u"image"_s;
        } else {
            args[u"theme.conf.user/General/type"_s] = u"color"_s;
        }
        args[u"theme.conf.user/General/showClock"_s] = showClock;
    }
    return args;
}

QVariantMap LookLogin::sddmSyncArgs() const
{
    // like sddm-kcm's synchronizeSettings(): values and the files the
    // helper copies into SDDM's home
    QVariantMap args;
    args[u"kde_settings.conf"_s] = sddmConfDir + u"/kde_settings.conf"_s;
    args[u"sddm.conf"_s] = sddmConf;
    KConfig input(u"kcminputrc"_s);
    const KConfigGroup mouse = input.group(u"Mouse"_s);
    const QString cursor = mouse.readEntry("cursorTheme", QString());
    args[u"kde_settings.conf/Theme/CursorTheme"_s] = cursor.isEmpty() ? QVariant() : QVariant(cursor);
    const QString cursorSize = mouse.readEntry("cursorSize", QString());
    args[u"kde_settings.conf/Theme/CursorSize"_s] = cursorSize.isEmpty() ? QVariant() : QVariant(cursorSize);
    KConfig fonts(u"kcmfonts"_s);
    const QString dpi = fonts.group(u"General"_s).readEntry("forceFontDPI", QString());
    if (!dpi.isEmpty() && dpi != u"0"_s) args[u"kde_settings.conf/X11/ServerArguments"_s] = u"-dpi "_s + dpi;
    const QString numLock = input.group(u"Keyboard"_s).readEntry("NumLock", QString());
    if (numLock == u"0"_s) args[u"kde_settings.conf/General/Numlock"_s] = u"on"_s;
    else if (numLock == u"1"_s) args[u"kde_settings.conf/General/Numlock"_s] = u"off"_s;
    else if (numLock == u"2"_s) args[u"kde_settings.conf/General/Numlock"_s] = u"none"_s;
    KConfig globals(u"kdeglobals"_s);
    const QString font = globals.group(u"General"_s).readEntry("font", QString());
    if (!font.isEmpty()) args[u"kde_settings.conf/Theme/Font"_s] = font;

    const QString fontconfig = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, u"fontconfig"_s, QStandardPaths::LocateDirectory);
    if (!fontconfig.isEmpty()) args[u"fontconfig"_s] = fontconfig;
    for (const QString &name : {u"kdeglobals"_s, u"plasmarc"_s, u"kcminputrc"_s}) {
        const QString p = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, name);
        if (!p.isEmpty()) args[name] = p;
    }
    const QString outputs = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, u"kwinoutputconfig.json"_s);
    if (!outputs.isEmpty()) args[u"kwinoutputconfig"_s] = outputs;
    const QString kscreen = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"kscreen/"_s, QStandardPaths::LocateDirectory);
    if (!kscreen.isEmpty()) args[u"kscreen-config"_s] = kscreen;
    return args;
}

QVariantMap LookLogin::sddmResetArgs() const
{
    QVariantMap args;
    args[u"kde_settings.conf"_s] = sddmConfDir + u"/kde_settings.conf"_s;
    args[u"sddm.conf"_s] = sddmConf;
    for (const QString &key : {u"Theme/CursorTheme"_s, u"Theme/CursorSize"_s, u"X11/ServerArguments"_s, u"General/Numlock"_s, u"Theme/Font"_s}) {
        args[u"kde_settings.conf/"_s + key] = QVariant();
    }
    args[u"theme.conf.user/General/showClock"_s] = true;
    return args;
}

QVariantMap LookLogin::sddmInstallArgs(const QString &archive) const
{
    // the helper reads the archive through a file descriptor
    return {{u"_files"_s, QVariantMap{{u"filedescriptor"_s, archive}}}};
}

QVariantMap LookLogin::sddmRemoveArgs(const QString &themePath) const
{
    return {{u"filePath"_s, themePath}};
}

// ---- Plasma Login --------------------------------------------------

QVariantMap LookLogin::plasmaLoginSettings() const
{
    QVariantMap out;
    collectFile(u"/usr/lib/plasmalogin/defaults.conf"_s, out);
    for (const QString &f : confFiles(u"/usr/lib/plasmalogin/plasmalogin.conf.d"_s)) collectFile(f, out);
    for (const QString &f : confFiles(u"/etc/plasmalogin.conf.d"_s)) collectFile(f, out);
    collectFile(plasmaLoginConf, out);
    return out;
}

QVariantMap LookLogin::plasmaLoginSaveArgs(const QVariantMap &changes) const
{
    // the whole new /etc/plasmalogin.conf: the current one with the changes
    QTemporaryFile tmp;
    if (!tmp.open()) return {};
    tmp.write(readText(plasmaLoginConf).toUtf8());
    tmp.flush();
    KConfig cfg(tmp.fileName(), KConfig::SimpleConfig);
    for (auto it = changes.begin(); it != changes.end(); ++it) {
        QStringList path = it.key().split(u'/');
        if (path.size() < 2) continue;
        const QString key = path.takeLast();
        KConfigGroup g = groupOf(cfg, path);
        const QVariant v = it.value();
        if (!v.isValid() || v.isNull() || v.typeId() == QMetaType::Nullptr) g.deleteEntry(key);
        else if (v.typeId() == QMetaType::QVariantList || v.typeId() == QMetaType::QStringList) g.writeEntry(key, v.toStringList());
        else g.writeEntry(key, v.toString());
    }

    QVariantMap args;
    QStringList wallpapers;
    QVariantMap files;
    // a picture of the user's is copied to the greeter's home (it cannot
    // read the user's files); the config then points there
    const QVariantMap now = plasmaLoginSettings();
    const QString plugin = changes.value(u"Greeter/WallpaperPluginId"_s, now.value(u"Greeter/WallpaperPluginId"_s, u"org.kde.image"_s)).toString();
    KConfigGroup image = cfg.group(u"Greeter"_s).group(u"Wallpaper"_s).group(u"org.kde.image"_s).group(u"General"_s);
    const QString home = homeOf("plasmalogin");
    if (plugin == u"org.kde.image"_s && !home.isEmpty()) {
        const QString target = home + u"/wallpapers"_s;
        QString source = QUrl(image.readEntry("Image", QString())).toLocalFile();
        if (source.isEmpty()) source = image.readEntry("Image", QString());
        // the picture was copied before: send it again (the helper empties
        // its folder on every save)
        if (source.startsWith(target)) {
            KConfig own(u"rebreezesettingsrc"_s);
            source = own.group(u"LoginScreen"_s).readEntry("WallpaperSource", QString());
        }
        const QFileInfo fi(source);
        if (fi.isDir() && QFileInfo::exists(source + u"/contents/images"_s)) {
            // a wallpaper package: its pictures with their relative paths
            const QDir root(source);
            QStringList rel{u"metadata.json"_s};
            for (const QString &sub : {u"contents/images"_s, u"contents/images_dark"_s}) {
                for (const QFileInfo &img : QDir(source + u'/' + sub).entryInfoList(QDir::Files)) rel << root.relativeFilePath(img.absoluteFilePath());
            }
            for (const QString &r : rel) {
                if (!QFileInfo::exists(source + u'/' + r)) continue;
                wallpapers << r;
                files[u"_fd_"_s + r] = source + u'/' + r;
            }
            image.writeEntry("Image", QUrl::fromLocalFile(target + u'/').toString());
        } else if (fi.isFile()) {
            wallpapers << fi.fileName();
            files[u"_fd_"_s + fi.fileName()] = fi.absoluteFilePath();
            image.writeEntry("Image", QUrl::fromLocalFile(target + u'/' + fi.fileName()).toString());
        }
        image.deleteEntry("PreviewImage");
        if (!wallpapers.isEmpty()) args[u"source"_s] = source;
    }
    cfg.sync();
    args[u"config"_s] = readText(tmp.fileName());
    if (!wallpapers.isEmpty()) {
        args[u"wallpapers"_s] = wallpapers;
        args[u"_files"_s] = files;
    }
    return args;
}

QVariantMap LookLogin::plasmaLoginSyncArgs() const
{
    // like the module: the text of each file; missing ones are left out
    // (the helper then removes its copy)
    QVariantMap args;
    for (const QString &name : {u"kdeglobals"_s, u"plasmarc"_s, u"plasma-localerc"_s, u"kcminputrc"_s, u"kwinoutputconfig.json"_s,
                                u"kxkbrc"_s, u"fontconfig/fonts.conf"_s, u"knighttimerc"_s}) {
        const QString path = userConfig(name);
        if (QFileInfo::exists(path)) args[name] = readText(path);
    }
    KConfig kwin(u"kwinrc"_s);
    QVariantMap night;
    const QMap<QString, QString> entries = kwin.group(u"NightColor"_s).entryMap();
    for (auto it = entries.begin(); it != entries.end(); ++it) night.insert(it.key(), it.value());
    args[u"NightColor"_s] = night;
    return args;
}

// ---- common ----------------------------------------------------------

QVariantList LookLogin::sessions() const
{
    QVariantList out;
    QStringList seen;
    const QList<QPair<QString, bool>> dirs = {{u"/usr/local/share/wayland-sessions"_s, true}, {u"/usr/share/wayland-sessions"_s, true},
                                              {u"/usr/local/share/xsessions"_s, false}, {u"/usr/share/xsessions"_s, false}};
    QStringList waylandNames;
    for (const auto &[dir, wayland] : dirs) {
        for (const QFileInfo &fi : QDir(dir).entryInfoList({u"*.desktop"_s}, QDir::Files, QDir::Name)) {
            if (seen.contains(fi.fileName())) continue;
            KConfig desk(fi.absoluteFilePath(), KConfig::SimpleConfig);
            const KConfigGroup g = desk.group(u"Desktop Entry"_s);
            if (g.readEntry("Hidden", false) || g.readEntry("NoDisplay", false)) continue;
            seen << fi.fileName();
            QString name = g.readEntry("Name", fi.completeBaseName());
            if (wayland) waylandNames << name;
            else if (waylandNames.contains(name)) name += u" (X11)"_s;
            out << QVariantMap{{u"value"_s, fi.fileName()}, {u"text"_s, name}};
        }
    }
    return out;
}

QVariantList LookLogin::users(int minUid, int maxUid) const
{
    QVariantList out;
    setpwent();
    while (const passwd *pw = getpwent()) {
        if (int(pw->pw_uid) < minUid || int(pw->pw_uid) > maxUid) continue;
        const QString shell = QString::fromLocal8Bit(pw->pw_shell);
        if (shell.endsWith(u"nologin"_s) || shell.endsWith(u"/false"_s)) continue;
        const QString login = QString::fromLocal8Bit(pw->pw_name);
        const QString full = QString::fromLocal8Bit(pw->pw_gecos).section(u',', 0, 0);
        out << QVariantMap{{u"value"_s, login}, {u"text"_s, full.isEmpty() ? login : full + u" (" + login + u')'}};
    }
    endpwent();
    return out;
}

QVariantList LookLogin::wallpaperPlugins(bool systemOnly) const
{
    QVariantList out;
    QStringList seen;
    const QString lang = QLocale().name().section(u'_', 0, 0);
    QStringList bases = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"plasma/wallpapers"_s, QStandardPaths::LocateDirectory);
    const QString home = QDir::homePath();
    for (const QString &base : bases) {
        if (systemOnly && base.startsWith(home)) continue;
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            if (seen.contains(fi.fileName())) continue;
            QFile meta(fi.absoluteFilePath() + u"/metadata.json"_s);
            if (!meta.open(QIODevice::ReadOnly)) continue;
            const QJsonObject plugin = QJsonDocument::fromJson(meta.readAll()).object().value(u"KPlugin"_s).toObject();
            seen << fi.fileName();
            out << QVariantMap{{u"value"_s, fi.fileName()},
                               {u"text"_s, plugin.value(u"Name["_s + lang + u']').toString(plugin.value(u"Name"_s).toString(fi.fileName()))}};
        }
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"text"_s).toString().localeAwareCompare(b.toMap().value(u"text"_s).toString()) < 0;
    });
    return out;
}

QVariantList LookLogin::uidRange() const
{
    int lo = 1000, hi = 60000;
    for (const QString &line : readText(u"/etc/login.defs"_s).split(u'\n')) {
        const QStringList parts = line.simplified().split(u' ');
        if (parts.size() < 2) continue;
        if (parts[0] == u"UID_MIN"_s) lo = parts[1].toInt();
        if (parts[0] == u"UID_MAX"_s) hi = parts[1].toInt();
    }
    return {lo, hi};
}

void LookLogin::perform(const QString &action, const QVariantMap &input)
{
    // KAuth's wire format (KF6 DBusHelperProxy): performAction(action,
    // callerID, details, QDataStream of the arguments, file descriptors)
    const QString helper = action.section(u'.', 0, -2);
    QVariantMap args = input;
    QMap<QString, QDBusUnixFileDescriptor> fds;
    const QVariantMap files = args.take(u"_files"_s).toMap();
    for (auto it = files.begin(); it != files.end(); ++it) {
        QFile f(it.value().toString());
        if (!f.open(QIODevice::ReadOnly)) {
            Q_EMIT done(action, false, f.errorString());
            return;
        }
        fds.insert(it.key(), QDBusUnixFileDescriptor(f.handle()));   // duplicates the descriptor
    }
    const QString source = args.take(u"source"_s).toString();
    QByteArray blob;
    {
        QDataStream s(&blob, QIODevice::WriteOnly);
        s << args;
    }
    QDBusConnection bus = QDBusConnection::systemBus();
    QDBusMessage msg = QDBusMessage::createMethodCall(helper, u"/"_s, u"org.kde.kf6auth"_s, u"performAction"_s);
    msg << action << bus.baseService().toUtf8() << QVariantMap() << blob << QVariant::fromValue(fds);
    msg.setInteractiveAuthorizationAllowed(true);
    m_busy = true;
    Q_EMIT busyChanged();
    // long timeout: the password dialog waits for the user
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(msg, 10 * 60 * 1000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, action, source](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        m_busy = false;
        Q_EMIT busyChanged();
        const QDBusPendingReply<QByteArray> reply = *w;
        if (reply.isError()) {
            Q_EMIT done(action, false, reply.error().message());
            return;
        }
        // ActionReply::serialized(): data, error code, type, description
        QByteArray raw = reply.value();
        QDataStream s(&raw, QIODevice::ReadOnly);
        QVariantMap data;
        int code = 0;
        quint32 type = 0;
        QString description;
        s >> data >> code >> type >> description;
        const bool ok = s.status() == QDataStream::Ok && type == 2;   // SuccessType
        if (ok) {
            if (!source.isEmpty()) {
                KConfig own(u"rebreezesettingsrc"_s);
                own.group(u"LoginScreen"_s).writeEntry("WallpaperSource", source);
            }
            ++m_revision;
            Q_EMIT revisionChanged();
        }
        Q_EMIT done(action, ok, ok ? QString() : (description.isEmpty() ? QString::number(code) : description));
    });
}

QVariantList LookLogin::slides(const QStringList &paths, int limit) const
{
    QStringList roots;
    for (const QString &p : paths) {
        if (p.isEmpty() || p.startsWith(u"preferred://"_s)) {
            roots += QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"wallpapers"_s, QStandardPaths::LocateDirectory);
        } else {
            roots += QUrl::fromUserInput(p).toLocalFile().isEmpty() ? p : QUrl::fromUserInput(p).toLocalFile();
        }
    }
    if (paths.isEmpty()) {
        roots += QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"wallpapers"_s, QStandardPaths::LocateDirectory);
    }
    roots.removeDuplicates();

    static const QStringList pictures = {u"*.png"_s, u"*.jpg"_s, u"*.jpeg"_s, u"*.webp"_s, u"*.avif"_s, u"*.jxl"_s, u"*.svg"_s, u"*.svgz"_s, u"*.bmp"_s};
    QVariantList out;
    QSet<QString> seen;
    // a wallpaper package: a folder with metadata and contents/images
    auto package = [&](const QString &dir) {
        if (!QFile::exists(dir + u"/metadata.json"_s) && !QFile::exists(dir + u"/metadata.desktop"_s)) return false;
        const QDir images(dir + u"/contents/images"_s);
        if (!images.exists()) return false;
        const QString key = QDir::cleanPath(dir) + u"/"_s;
        if (seen.contains(key)) return true;
        seen.insert(key);
        // the biggest picture (by name: "3840x2160.png" …) as preview
        QStringList files = images.entryList(pictures, QDir::Files);
        std::sort(files.begin(), files.end(), [](const QString &a, const QString &b) {
            return a.section(u'x', 0, 0).toInt() < b.section(u'x', 0, 0).toInt();
        });
        QString name = QFileInfo(dir).fileName();
        QFile meta(dir + u"/metadata.json"_s);
        if (meta.open(QIODevice::ReadOnly)) {
            const QJsonObject kp = QJsonDocument::fromJson(meta.readAll()).object().value(u"KPlugin"_s).toObject();
            if (!kp.value(u"Name"_s).toString().isEmpty()) name = kp.value(u"Name"_s).toString();
        }
        // a small one is enough for a thumbnail
        QString preview;
        for (const QString &f : files) {
            if (f.section(u'x', 0, 0).toInt() >= 640 || preview.isEmpty()) {
                preview = images.filePath(f);
                if (f.section(u'x', 0, 0).toInt() >= 640) break;
            }
        }
        const QString screenshot = dir + u"/contents/screenshot.png"_s;
        if (QFile::exists(screenshot)) preview = screenshot;
        out.append(QVariantMap{{u"key"_s, key}, {u"preview"_s, QUrl::fromLocalFile(preview).toString()}, {u"name"_s, name}});
        return true;
    };
    for (const QString &root : std::as_const(roots)) {
        if (limit > 0 && out.size() >= limit) break;
        if (!QFileInfo(root).isDir()) continue;
        if (package(root)) continue;
        QDirIterator it(root, QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
        QStringList inPackages;
        while (it.hasNext() && (limit <= 0 || out.size() < limit)) {
            const QString path = it.next();
            const QFileInfo fi = it.fileInfo();
            if (std::any_of(inPackages.cbegin(), inPackages.cend(), [&](const QString &p) { return path.startsWith(p); })) continue;
            if (fi.isDir()) {
                if (package(path)) inPackages.append(path + u"/"_s);
                continue;
            }
            if (!QDir::match(pictures, fi.fileName())) continue;
            const QString key = fi.absoluteFilePath();
            if (seen.contains(key)) continue;
            seen.insert(key);
            out.append(QVariantMap{{u"key"_s, key}, {u"preview"_s, QUrl::fromLocalFile(key).toString()}, {u"name"_s, fi.completeBaseName()}});
        }
    }
    return out;
}
