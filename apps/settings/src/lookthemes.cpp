/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "lookthemes.h"
#include "registry.h"

#include <KConfig>
#include <KLocalizedString>
#include <KConfigGroup>
#include <KSharedConfig>
#include <KUser>
#include <QColor>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QThread>
#include <QTimer>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QRegularExpression>
#include <QScreen>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUrl>
#include <QXmlStreamReader>
#include <QtEndian>

using namespace Qt::Literals::StringLiterals;

REBREEZE_SINGLETON(LookThemes)

LookThemes::LookThemes(QObject *parent)
    : QObject(parent)
{
}

bool LookThemes::record(const QString &call)
{
    if (!m_dryRun) {
        return false;
    }
    m_lastCall = call;
    Q_EMIT changed();
    return true;
}

void LookThemes::bump()
{
    ++m_revision;
    Q_EMIT changed();
}

namespace
{
QString dataHome()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
}

QString localPath(const QString &url)
{
    const QUrl u(url);
    return u.isLocalFile() ? u.toLocalFile() : url;
}

// a folder of the user (not of the system): themes there can be removed
bool inHome(const QString &path)
{
    return path.startsWith(QDir::homePath() + u'/') || path.startsWith(dataHome());
}

// the name of a KPackage (metadata.json, or the older metadata.desktop)
QVariantMap packageInfo(const QString &dir)
{
    const QString lang = QLocale().name().section(u'_', 0, 0);
    QFile meta(dir + u"/metadata.json"_s);
    if (meta.open(QIODevice::ReadOnly)) {
        const QJsonObject plugin = QJsonDocument::fromJson(meta.readAll()).object().value(u"KPlugin"_s).toObject();
        const auto local = [&](const QString &key) {
            return plugin.value(key + u'[' + lang + u']').toString(plugin.value(key).toString());
        };
        return {{u"name"_s, local(u"Name"_s)}, {u"description"_s, local(u"Description"_s)}};
    }
    if (QFile::exists(dir + u"/metadata.desktop"_s)) {
        KConfig cfg(dir + u"/metadata.desktop"_s, KConfig::SimpleConfig);
        const KConfigGroup g(&cfg, u"Desktop Entry"_s);
        return {{u"name"_s, g.readEntry("Name")}, {u"description"_s, g.readEntry("Comment")}};
    }
    return {};
}

void sortByName(QVariantList &list)
{
    std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
}

QString colorText(const KConfigGroup &g, const char *key)
{
    const QList<int> c = g.readEntry(key, QList<int>());
    return c.size() >= 3 ? QColor(c[0], c[1], c[2]).name() : QString();
}

// a nested group "Colors:Header][Inactive" of a config
KConfigGroup nestedGroup(KConfig &cfg, const QString &path)
{
    const QStringList parts = path.split(u"]["_s);
    KConfigGroup g(&cfg, parts.first());
    for (int i = 1; i < parts.size(); ++i) {
        g = g.group(parts[i]);
    }
    return g;
}

const QStringList colorSets = {u"Colors:View"_s, u"Colors:Window"_s, u"Colors:Button"_s, u"Colors:Selection"_s, u"Colors:Tooltip"_s,
                               u"Colors:Complementary"_s, u"Colors:Header"_s, u"Colors:Header][Inactive"_s};
const QStringList colorKeys = {u"BackgroundNormal"_s, u"BackgroundAlternate"_s, u"ForegroundNormal"_s, u"ForegroundInactive"_s,
                               u"ForegroundActive"_s, u"ForegroundLink"_s, u"ForegroundVisited"_s, u"ForegroundNegative"_s,
                               u"ForegroundNeutral"_s, u"ForegroundPositive"_s, u"DecorationFocus"_s, u"DecorationHover"_s};
const QStringList wmKeys = {u"activeBackground"_s, u"activeForeground"_s, u"activeBlend"_s, u"inactiveBackground"_s, u"inactiveForeground"_s, u"inactiveBlend"_s};

QDBusMessage sessionCall(const QString &service, const QString &path, const QString &iface, const QString &method, const QVariantList &args = {},
                         int timeout = 5000)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, iface, method);
    msg.setArguments(args);
    return QDBusConnection::sessionBus().call(msg, QDBus::Block, timeout);
}

void startDetached(const QString &program, const QStringList &args)
{
    QProcess::startDetached(program, args);
}

void notifyChange(int type)
{
    QDBusMessage sig = QDBusMessage::createSignal(u"/KGlobalSettings"_s, u"org.kde.KGlobalSettings"_s, u"notifyChange"_s);
    sig << type << 0;
    QDBusConnection::sessionBus().send(sig);
}

void reloadKWin()
{
    QDBusConnection::sessionBus().send(QDBusMessage::createSignal(u"/KWin"_s, u"org.kde.KWin"_s, u"reloadConfig"_s));
}
} // namespace

// ---- Colour schemes ------------------------------------------------------

QVariantList LookThemes::schemes() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString user = dataHome() + u"/color-schemes"_s;
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"color-schemes"_s, QStandardPaths::LocateDirectory)) {
        for (const QString &file : QDir(dir).entryList({u"*.colors"_s}, QDir::Files)) {
            const QString id = file.chopped(7);
            if (seen.contains(id)) continue;
            seen.insert(id);
            const QString path = dir + u'/' + file;
            KConfig cfg(path, KConfig::SimpleConfig);
            const KConfigGroup window(&cfg, u"Colors:Window"_s), view(&cfg, u"Colors:View"_s), button(&cfg, u"Colors:Button"_s),
                header(&cfg, u"Colors:Header"_s), sel(&cfg, u"Colors:Selection"_s), wm(&cfg, u"WM"_s), general(&cfg, u"General"_s);
            const QString bg = colorText(window, "BackgroundNormal");
            const QString head = header.exists() ? colorText(header, "BackgroundNormal") : colorText(wm, "activeBackground");
            out << QVariantMap{{u"id"_s, id},
                               {u"name"_s, general.readEntry("Name", id)},
                               {u"path"_s, path},
                               {u"removable"_s, dir == user},
                               {u"dark"_s, QColor(bg).lightnessF() < 0.5},
                               {u"window"_s, bg},
                               {u"windowText"_s, colorText(window, "ForegroundNormal")},
                               {u"view"_s, colorText(view, "BackgroundNormal")},
                               {u"text"_s, colorText(view, "ForegroundNormal")},
                               {u"button"_s, colorText(button, "BackgroundNormal")},
                               {u"buttonText"_s, colorText(button, "ForegroundNormal")},
                               {u"header"_s, head.isEmpty() ? bg : head},
                               {u"highlight"_s, colorText(sel, "BackgroundNormal")},
                               {u"highlightText"_s, colorText(sel, "ForegroundNormal")},
                               {u"focus"_s, colorText(view, "DecorationFocus")},
                               {u"link"_s, colorText(view, "ForegroundLink")},
                               {u"titleActive"_s, colorText(wm, "activeBackground")},
                               {u"titleActiveText"_s, colorText(wm, "activeForeground")},
                               {u"accentTitle"_s, general.readEntry("accentActiveTitlebar", general.readEntry("TitlebarIsAccentColored", false))},
                               {u"tint"_s, general.readEntry("TintFactor", 0.0)}};
        }
    }
    sortByName(out);
    return out;
}

QVariantList LookThemes::schemeRoles() const
{
    QVariantList out;
    for (const QString &set : colorSets) {
        for (const QString &key : colorKeys) {
            out << QVariantMap{{u"set"_s, set}, {u"key"_s, key}};
        }
    }
    for (const QString &key : wmKeys) {
        out << QVariantMap{{u"set"_s, u"WM"_s}, {u"key"_s, key}};
    }
    return out;
}

QVariantMap LookThemes::schemeValues(const QString &id) const
{
    QVariantMap out;
    const QString path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"color-schemes/"_s + id + u".colors"_s);
    if (path.isEmpty()) return out;
    KConfig cfg(path, KConfig::SimpleConfig);
    for (const QString &set : colorSets) {
        KConfigGroup g = nestedGroup(cfg, set);
        // a scheme without its own header colours takes the window's
        if (!g.exists() && set.startsWith(u"Colors:Header"_s)) g = KConfigGroup(&cfg, u"Colors:Window"_s);
        for (const QString &key : colorKeys) {
            out[set + u'/' + key] = colorText(g, key.toLatin1().constData());
        }
    }
    const KConfigGroup wm(&cfg, u"WM"_s);
    for (const QString &key : wmKeys) {
        out[u"WM/"_s + key] = colorText(wm, key.toLatin1().constData());
    }
    const KConfigGroup general(&cfg, u"General"_s), kde(&cfg, u"KDE"_s);
    out[u"General/Name"_s] = general.readEntry("Name", id);
    out[u"General/shadeSortColumn"_s] = general.readEntry("shadeSortColumn", true);
    out[u"General/TintFactor"_s] = general.readEntry("TintFactor", 0.0);
    out[u"General/accentActiveTitlebar"_s] = general.readEntry("accentActiveTitlebar", general.readEntry("TitlebarIsAccentColored", false));
    out[u"General/accentInactiveTitlebar"_s] = general.readEntry("accentInactiveTitlebar", false);
    out[u"KDE/contrast"_s] = kde.readEntry("contrast", 4);
    out[u"KDE/frameContrast"_s] = kde.readEntry("frameContrast", 0.2);
    for (const QString &state : {u"Inactive"_s, u"Disabled"_s}) {
        const KConfigGroup e(&cfg, u"ColorEffects:"_s + state);
        const QString p = u"ColorEffects:"_s + state + u'/';
        out[p + u"Enable"_s] = e.readEntry("Enable", state == u"Disabled");
        out[p + u"ChangeSelectionColor"_s] = e.readEntry("ChangeSelectionColor", false);
        out[p + u"IntensityEffect"_s] = e.readEntry("IntensityEffect", 0);
        out[p + u"IntensityAmount"_s] = e.readEntry("IntensityAmount", 0.0);
        out[p + u"ColorEffect"_s] = e.readEntry("ColorEffect", 0);
        out[p + u"ColorAmount"_s] = e.readEntry("ColorAmount", 0.0);
        out[p + u"Color"_s] = colorText(e, "Color");
        out[p + u"ContrastEffect"_s] = e.readEntry("ContrastEffect", 0);
        out[p + u"ContrastAmount"_s] = e.readEntry("ContrastAmount", 0.0);
    }
    return out;
}

QString LookThemes::saveScheme(const QString &name, const QString &baseId, const QVariantMap &values)
{
    QString id = name;
    id.remove(QRegularExpression(u"[^A-Za-z0-9_-]"_s));
    if (id.isEmpty()) id = u"Custom"_s;
    if (record(u"saveScheme "_s + id + u' ' + baseId + u' ' + QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(values)).toJson(QJsonDocument::Compact))))
        return id;
    const QString base = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"color-schemes/"_s + baseId + u".colors"_s);
    const QString dir = dataHome() + u"/color-schemes"_s;
    QDir().mkpath(dir);
    const QString target = dir + u'/' + id + u".colors"_s;
    if (base != target) {
        QFile::remove(target);
        if (!base.isEmpty() && !QFile::copy(base, target)) return {};
        QFile(target).setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
    }
    KConfig cfg(target, KConfig::SimpleConfig);
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        const int slash = it.key().lastIndexOf(u'/');
        if (slash < 0) continue;
        KConfigGroup g = nestedGroup(cfg, it.key().left(slash));
        const QByteArray key = it.key().mid(slash + 1).toUtf8();
        const QVariant v = it.value();
        if (v.typeId() == QMetaType::QString && v.toString().startsWith(u'#')) {
            const QColor c(v.toString());
            g.writeEntry(key.constData(), QStringLiteral("%1,%2,%3").arg(c.red()).arg(c.green()).arg(c.blue()));
        } else if (v.typeId() == QMetaType::Double && v.toDouble() == int(v.toDouble()) && !key.endsWith("Amount") && key != "TintFactor"
                   && key != "frameContrast") {
            g.writeEntry(key.constData(), int(v.toDouble()));
        } else {
            g.writeEntry(key.constData(), v);
        }
    }
    KConfigGroup general(&cfg, u"General"_s);
    general.writeEntry("Name", name);
    general.writeEntry("ColorScheme", id);
    // the old key the editor kept next to the new one
    general.deleteEntry("TitlebarIsAccentColored");
    // localised names of the base would hide the new name
    for (const QString &key : general.keyList()) {
        if (key.startsWith(u"Name["_s)) general.deleteEntry(key);
    }
    cfg.sync();
    bump();
    return id;
}

QString LookThemes::installScheme(const QString &url)
{
    const QString file = localPath(url);
    const QString id = QFileInfo(file).completeBaseName();
    if (record(u"installScheme "_s + file)) return id;
    KConfig check(file, KConfig::SimpleConfig);
    if (!KConfigGroup(&check, u"Colors:Window"_s).exists()) return {};
    const QString dir = dataHome() + u"/color-schemes"_s;
    QDir().mkpath(dir);
    const QString target = dir + u'/' + id + u".colors"_s;
    // the same file (a scheme picked from the own folder): nothing to copy
    if (QFileInfo(target).exists() && QFileInfo(target).canonicalFilePath() == QFileInfo(file).canonicalFilePath()) {
        bump();
        return id;
    }
    // copy under a temporary name first, so a failed copy keeps the old scheme
    const QString temp = target + u".new"_s;
    QFile::remove(temp);
    if (!QFile::copy(file, temp)) return {};
    QFile::remove(target);
    if (!QFile::rename(temp, target)) {
        QFile::remove(temp);
        return {};
    }
    bump();
    return id;
}

bool LookThemes::removeScheme(const QString &id)
{
    const QString path = dataHome() + u"/color-schemes/"_s + id + u".colors"_s;
    if (record(u"removeScheme "_s + path)) return true;
    const bool ok = QFile::exists(path) && QFile::moveToTrash(path);
    bump();
    return ok;
}

void LookThemes::applyScheme(const QString &id, const QString &accent)
{
    // "transparent" takes a custom accent back out (the key's default)
    const QStringList args = {id, u"--accent-color"_s, accent.isEmpty() ? u"transparent"_s : accent};
    if (record(u"plasma-apply-colorscheme "_s + args.join(u' '))) return;
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p]() {
        p->deleteLater();
        bump();
    });
    p->start(u"plasma-apply-colorscheme"_s, args);
}

bool LookThemes::canGetNew() const
{
    return !QStandardPaths::findExecutable(u"knewstuff-dialog6"_s).isEmpty();
}

void LookThemes::getNew(const QString &knsrc)
{
    if (record(u"knewstuff-dialog6 "_s + knsrc)) {
        Q_EMIT getNewFinished(knsrc);
        return;
    }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, knsrc]() {
        p->deleteLater();
        bump();
        Q_EMIT getNewFinished(knsrc);
    });
    p->start(u"knewstuff-dialog6"_s, {knsrc});
}

void LookThemes::accentFromWallpaper()
{
    if (record(u"accentFromWallpaper"_s)) return;
    // the colour Plasma picked from the wallpaper, handed to the service
    // that applies it (what the KDE module does after saving)
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.plasmashell"_s, u"/PlasmaShell"_s, u"org.kde.PlasmaShell"_s, u"color"_s);
    auto watcher = QDBusConnection::sessionBus().asyncCall(msg);
    auto *w = new QDBusPendingCallWatcher(watcher, this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w]() {
        w->deleteLater();
        QDBusPendingReply<uint> reply = *w;
        if (reply.isError()) return;
        QDBusMessage set = QDBusMessage::createMethodCall(u"org.kde.kded6"_s, u"/modules/plasma_accentcolor_service"_s,
                                                          u"org.kde.plasmashell.accentColor"_s, u"setAccentColor"_s);
        set << reply.value();
        QDBusConnection::sessionBus().asyncCall(set);
        QTimer::singleShot(1500, this, &LookThemes::bump);
    });
}

// ---- Icons and pointers ----------------------------------------------------

namespace
{
QStringList iconBases()
{
    QStringList dirs = {QDir::homePath() + u"/.icons"_s};
    dirs << QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"icons"_s, QStandardPaths::LocateDirectory);
    dirs << u"/usr/share/pixmaps"_s;
    return dirs;
}

// the images of an Xcursor file: nominal size → image (the first frame)
QMap<int, QImage> readXcursor(const QString &path)
{
    QMap<int, QImage> out;
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() > 8 * 1024 * 1024) return out;
    const QByteArray d = f.readAll();
    const auto u32 = [&](qsizetype at) -> quint32 { return at + 4 <= d.size() ? qFromLittleEndian<quint32>(d.constData() + at) : 0; };
    if (!d.startsWith("Xcur")) return out;
    const quint32 headerSize = u32(4), count = u32(12);
    for (quint32 i = 0; i < count && i < 512; ++i) {
        const qsizetype toc = headerSize + i * 12;
        if (u32(toc) != 0xfffd0002) continue;   // image chunk
        const int size = int(u32(toc + 4));
        const quint32 pos = u32(toc + 8);
        if (out.contains(size)) continue;
        const quint32 w = u32(pos + 16), h = u32(pos + 20);
        const qsizetype pixels = pos + u32(pos);
        if (w == 0 || h == 0 || w > 1024 || h > 1024 || pixels + qsizetype(w * h * 4) > d.size()) continue;
        QImage img(reinterpret_cast<const uchar *>(d.constData() + pixels), int(w), int(h), QImage::Format_ARGB32_Premultiplied);
        out[size] = img.copy();
    }
    return out;
}
} // namespace

QVariantList LookThemes::iconThemes() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &dir : iconBases()) {
        for (const QString &theme : QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (seen.contains(theme) || theme == u"hicolor" || theme == u"default") continue;
            KConfig index(dir + u'/' + theme + u"/index.theme"_s, KConfig::SimpleConfig);
            const KConfigGroup g(&index, u"Icon Theme"_s);
            if (!g.exists() || g.readEntry("Directories").isEmpty() || g.readEntry("Hidden", false)) continue;
            seen.insert(theme);
            out << QVariantMap{{u"id"_s, theme},
                               {u"name"_s, g.readEntry("Name", theme)},
                               {u"comment"_s, g.readEntry("Comment")},
                               {u"removable"_s, inHome(dir)}};
        }
    }
    sortByName(out);
    return out;
}

QVariantList LookThemes::cursorThemes() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + u"/cursors"_s;
    QDir().mkpath(cache);
    for (const QString &dir : iconBases()) {
        for (const QString &theme : QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString base = dir + u'/' + theme;
            if (seen.contains(theme) || theme == u"default" || !QFileInfo(base + u"/cursors"_s).isDir()) continue;
            seen.insert(theme);
            KConfig index(base + u"/index.theme"_s, KConfig::SimpleConfig);
            const KConfigGroup g(&index, u"Icon Theme"_s);
            QList<int> sizes;
            QVariantList previews;
            for (const QString &name : {u"left_ptr"_s, u"pointer"_s, u"xterm"_s, u"watch"_s, u"fleur"_s}) {
                QString file = base + u"/cursors/"_s + name;
                if (!QFile::exists(file)) {
                    const QString alt = name == u"pointer" ? u"hand2"_s : name == u"xterm" ? u"text"_s : name == u"watch" ? u"wait"_s : u"size_all"_s;
                    file = base + u"/cursors/"_s + alt;
                    if (!QFile::exists(file)) continue;
                }
                const QFileInfo fi(file);
                const QString key = QString::fromLatin1(
                    QCryptographicHash::hash((fi.canonicalFilePath() + QString::number(fi.lastModified().toSecsSinceEpoch())).toUtf8(), QCryptographicHash::Md5).toHex());
                const QString png = cache + u'/' + key + u".png"_s;
                if (!QFile::exists(png) || sizes.isEmpty()) {
                    const QMap<int, QImage> images = readXcursor(fi.canonicalFilePath());
                    if (images.isEmpty()) continue;
                    if (sizes.isEmpty()) sizes = images.keys();
                    if (!QFile::exists(png)) {
                        // the image closest to 48 pixels, for sharp previews
                        int best = images.firstKey();
                        for (int s : images.keys()) {
                            if (qAbs(s - 48) < qAbs(best - 48)) best = s;
                        }
                        images.value(best).save(png);
                    }
                }
                previews << png;
            }
            if (previews.isEmpty()) continue;
            QVariantList sizeList;
            for (int s : sizes) sizeList << s;
            out << QVariantMap{{u"id"_s, theme},
                               {u"name"_s, g.readEntry("Name", theme)},
                               {u"removable"_s, inHome(dir)},
                               {u"sizes"_s, sizeList},
                               {u"previews"_s, previews}};
        }
    }
    sortByName(out);
    return out;
}

namespace
{
QString targetDir(const QString &kind)
{
    if (kind == u"icons" || kind == u"cursors") return dataHome() + u"/icons"_s;
    if (kind == u"gtk") return dataHome() + u"/themes"_s;
    if (kind == u"aurorae") return dataHome() + u"/aurorae/themes"_s;
    if (kind == u"union") return dataHome() + u"/union/styles"_s;
    return {};
}

// whether an unpacked folder is a theme of that kind
bool looksLike(const QString &dir, const QString &kind)
{
    if (kind == u"icons") return QFile::exists(dir + u"/index.theme"_s) && !QFileInfo(dir + u"/cursors"_s).isDir();
    if (kind == u"cursors") return QFileInfo(dir + u"/cursors"_s).isDir();
    if (kind == u"gtk") return QFileInfo(dir + u"/gtk-3.0"_s).isDir() || QFileInfo(dir + u"/gtk-4.0"_s).isDir() || QFileInfo(dir + u"/gtk-2.0"_s).isDir();
    if (kind == u"aurorae") return QFile::exists(dir + u"/metadata.desktop"_s) || QFile::exists(dir + u"/metadata.json"_s) || !QDir(dir).entryList({u"*rc"_s}).isEmpty();
    if (kind == u"union") return QFile::exists(dir + u"/metadata.json"_s);
    return false;
}
} // namespace

namespace
{
// unpacks a theme archive and puts its themes into target; the error, or "" when it worked
// (only local work: it also runs in a thread)
QString unpackTheme(const QString &file, const QString &target, const QString &kind)
{
    QTemporaryDir tmp;
    if (!tmp.isValid()) return u"no temporary folder"_s;
    {
        // names that leave the folder are refused before anything is unpacked
        QProcess list;
        list.start(u"tar"_s, {u"-tf"_s, file});
        if (!list.waitForFinished(60000) || list.exitStatus() != QProcess::NormalExit || list.exitCode() != 0) {
            return QString::fromLocal8Bit(list.readAllStandardError()).trimmed().isEmpty() ? u"cannot read the archive"_s
                                                                                         : QString::fromLocal8Bit(list.readAllStandardError()).trimmed();
        }
        for (const QString &name : QString::fromUtf8(list.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts)) {
            if (name.startsWith(u'/') || name.split(u'/').contains(u".."_s)) return u"unsafe archive"_s;
        }
    }
    QProcess tar;
    tar.start(u"tar"_s, {u"-xf"_s, file, u"-C"_s, tmp.path()});
    if (!tar.waitForFinished(120000) || tar.exitStatus() != QProcess::NormalExit || tar.exitCode() != 0) {
        const QString err = QString::fromLocal8Bit(tar.readAllStandardError()).trimmed();
        return err.isEmpty() ? u"unpacking failed"_s : err;
    }
    // links that point out of the unpacked folder
    {
        QDirIterator links(tmp.path(), QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System | QDir::Hidden, QDirIterator::Subdirectories);
        while (links.hasNext()) {
            const QFileInfo fi(links.next());
            if (!fi.isSymLink()) continue;
            const QString to = QDir::cleanPath(fi.isAbsolute() && QDir::isAbsolutePath(fi.symLinkTarget()) ? fi.symLinkTarget() : fi.absolutePath() + u'/' + fi.symLinkTarget());
            if (!to.startsWith(tmp.path() + u'/')) return u"unsafe archive"_s;
        }
    }
    // themes are the folders at the top (or the archive is one theme)
    QStringList found;
    QDirIterator it(tmp.path(), QDir::Dirs | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString dir = it.next();
        if (dir.count(u'/') - tmp.path().count(u'/') > 3) continue;
        if (looksLike(dir, kind) && !std::any_of(found.cbegin(), found.cend(), [&](const QString &f) { return dir.startsWith(f + u'/'); })) {
            found << dir;
        }
    }
    if (found.isEmpty()) return u"no theme"_s;
    QDir().mkpath(target);
    for (const QString &dir : std::as_const(found)) {
        const QString dest = target + u'/' + QFileInfo(dir).fileName();
        // the old copy goes to the trash first; if that fails, nothing is replaced
        if (QFileInfo::exists(dest) && !QFile::moveToTrash(dest)) {
            return u"cannot replace "_s + QFileInfo(dir).fileName();
        }
        if (!QDir().rename(dir, dest)) {
            // another file system: copy with cp
            if (QProcess::execute(u"cp"_s, {u"-r"_s, u"--"_s, dir, dest}) != 0) {
                return u"copying failed: "_s + QFileInfo(dir).fileName();
            }
        }
    }
    return {};
}
} // namespace

QString LookThemes::installArchive(const QString &url, const QString &kind)
{
    const QString file = localPath(url);
    const QString target = targetDir(kind);
    if (target.isEmpty()) return u"unknown kind"_s;
    if (record(u"installArchive "_s + kind + u' ' + file)) return {};
    const QString error = unpackTheme(file, target, kind);
    bump();
    return error;
}

// the same in a thread of its own: unpacking a big archive takes long;
// archiveInstalled(kind, error) follows
void LookThemes::installArchiveAsync(const QString &url, const QString &kind)
{
    const QString file = localPath(url);
    const QString target = targetDir(kind);
    if (target.isEmpty() || record(u"installArchive "_s + kind + u' ' + file)) {
        const QString error = target.isEmpty() ? u"unknown kind"_s : QString();
        QTimer::singleShot(0, this, [this, kind, error] { Q_EMIT archiveInstalled(kind, error); });
        return;
    }
    auto *error = new QString;
    QThread *thread = QThread::create([file, target, kind, error] { *error = unpackTheme(file, target, kind); });
    connect(thread, &QThread::finished, this, [this, thread, kind, error] {
        const QString e = *error;
        delete error;
        thread->deleteLater();
        bump();
        Q_EMIT archiveInstalled(kind, e);
    });
    thread->start();
}

bool LookThemes::removeFolderTheme(const QString &kind, const QString &id)
{
    if (id.isEmpty() || id.contains(u'/')) return false;
    QStringList candidates = {targetDir(kind) + u'/' + id};
    if (kind == u"icons" || kind == u"cursors") candidates << QDir::homePath() + u"/.icons/"_s + id;
    if (kind == u"gtk") candidates << QDir::homePath() + u"/.themes/"_s + id;
    for (const QString &path : std::as_const(candidates)) {
        if (!QFileInfo(path).isDir()) continue;
        if (record(u"removeFolderTheme "_s + path)) return true;
        const bool ok = QFile::moveToTrash(path);
        bump();
        return ok;
    }
    return false;
}

// ---- Plasma styles, global themes, application styles --------------------

QVariantList LookThemes::plasmaStyles() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"plasma/desktoptheme"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString id = fi.fileName();
            if (seen.contains(id)) continue;
            QVariantMap info = packageInfo(fi.absoluteFilePath());
            if (info.isEmpty()) continue;
            seen.insert(id);
            const QString colors = fi.absoluteFilePath() + u"/colors"_s;
            bool dark = false;
            if (QFile::exists(colors)) {
                KConfig cfg(colors, KConfig::SimpleConfig);
                dark = QColor(colorText(KConfigGroup(&cfg, u"Colors:Window"_s), "BackgroundNormal")).lightnessF() < 0.5;
            }
            info[u"id"_s] = id;
            if (info.value(u"name"_s).toString().isEmpty()) info[u"name"_s] = id;
            info[u"path"_s] = fi.absoluteFilePath();
            info[u"removable"_s] = inHome(base);
            info[u"followsColors"_s] = !QFile::exists(colors);
            info[u"dark"_s] = dark;
            out << info;
        }
    }
    sortByName(out);
    return out;
}

namespace
{
QString lookAndFeelDir(const QString &id)
{
    return QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"plasma/look-and-feel/"_s + id, QStandardPaths::LocateDirectory);
}

// [file][group] key of a global theme's defaults
QString lnfValue(KConfig &defaults, const QString &file, const QString &group, const char *key)
{
    return KConfigGroup(&defaults, file).group(group).readEntry(key, QString());
}
} // namespace

QVariantList LookThemes::globalThemes() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"plasma/look-and-feel"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString id = fi.fileName();
            if (seen.contains(id)) continue;
            QVariantMap info = packageInfo(fi.absoluteFilePath());
            if (info.isEmpty()) continue;
            seen.insert(id);
            const QString dir = fi.absoluteFilePath();
            KConfig d(dir + u"/contents/defaults"_s, KConfig::SimpleConfig);
            QStringList parts;
            if (!lnfValue(d, u"kdeglobals"_s, u"General"_s, "ColorScheme").isEmpty()) parts << u"colors"_s;
            if (!lnfValue(d, u"kdeglobals"_s, u"KDE"_s, "widgetStyle").isEmpty()) parts << u"widgetStyle"_s;
            if (!lnfValue(d, u"kwinrc"_s, u"org.kde.kdecoration2"_s, "library").isEmpty()) parts << u"decoration"_s;
            if (!lnfValue(d, u"kwinrc"_s, u"org.kde.kdecoration2"_s, "BorderSize").isEmpty()) parts << u"borderSize"_s;
            if (!lnfValue(d, u"kwinrc"_s, u"org.kde.kdecoration2"_s, "ButtonsOnLeft").isEmpty()
                || !lnfValue(d, u"kwinrc"_s, u"org.kde.kdecoration2"_s, "ButtonsOnRight").isEmpty())
                parts << u"titlebarLayout"_s;
            if (!lnfValue(d, u"kdeglobals"_s, u"Icons"_s, "Theme").isEmpty()) parts << u"icons"_s;
            if (!lnfValue(d, u"plasmarc"_s, u"Theme"_s, "name").isEmpty()) parts << u"plasmaTheme"_s;
            if (!lnfValue(d, u"kcminputrc"_s, u"Mouse"_s, "cursorTheme").isEmpty()) parts << u"cursors"_s;
            if (!lnfValue(d, u"kdeglobals"_s, u"General"_s, "font").isEmpty() || !lnfValue(d, u"kdeglobals"_s, u"WM"_s, "activeFont").isEmpty())
                parts << u"fonts"_s;
            if (!lnfValue(d, u"kwinrc"_s, u"WindowSwitcher"_s, "LayoutName").isEmpty()) parts << u"windowSwitcher"_s;
            if (!lnfValue(d, u"ksplashrc"_s, u"KSplash"_s, "Theme").isEmpty() || QFileInfo(dir + u"/contents/splash"_s).isDir())
                parts << u"splash"_s;
            const bool layout = QFileInfo(dir + u"/contents/layouts"_s).isDir();
            if (layout) parts << u"layout"_s;
            const QString preview = dir + u"/contents/previews/preview.png"_s;
            info[u"id"_s] = id;
            if (info.value(u"name"_s).toString().isEmpty()) info[u"name"_s] = id;
            info[u"preview"_s] = QFile::exists(preview) ? preview : QString();
            info[u"removable"_s] = inHome(base);
            info[u"parts"_s] = parts;
            info[u"hasLayout"_s] = layout;
            out << info;
        }
    }
    sortByName(out);
    return out;
}

QString LookThemes::installPackage(const QString &url, const QString &type)
{
    const QString file = localPath(url);
    if (record(u"kpackagetool6 -t "_s + type + u" -i "_s + file)) return {};
    // "success" is a program that started, ended normally and answered 0
    const auto ok = [](QProcess &proc, int ms) {
        return proc.waitForFinished(ms) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
    };
    QProcess p;
    p.start(u"kpackagetool6"_s, {u"-t"_s, type, u"-i"_s, file});
    if (!ok(p, 120000)) {
        // already installed: update it instead
        QProcess u;
        u.start(u"kpackagetool6"_s, {u"-t"_s, type, u"-u"_s, file});
        if (!ok(u, 120000)) {
            const QString msg = QString::fromLocal8Bit(p.readAllStandardError() + p.readAllStandardOutput()).trimmed();
            return msg.isEmpty() ? u"kpackagetool6 failed"_s : msg;
        }
    }
    bump();
    return {};
}

QString LookThemes::removePackage(const QString &id, const QString &type)
{
    if (record(u"kpackagetool6 -t "_s + type + u" -r "_s + id)) return {};
    QProcess p;
    p.start(u"kpackagetool6"_s, {u"-t"_s, type, u"-r"_s, id});
    const bool ok = p.waitForFinished(60000) && p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0;
    bump();
    if (ok) return {};
    const QString msg = QString::fromLocal8Bit(p.readAllStandardError() + p.readAllStandardOutput()).trimmed();
    return msg.isEmpty() ? u"kpackagetool6 failed"_s : msg;
}

void LookThemes::applyGlobalTheme(const QString &id, const QStringList &parts)
{
    if (record(u"applyGlobalTheme "_s + id + u' ' + parts.join(u','))) return;
    const QString dir = lookAndFeelDir(id);
    if (dir.isEmpty()) return;
    KConfig d(dir + u"/contents/defaults"_s, KConfig::SimpleConfig);
    const auto value = [&](const QString &file, const QString &group, const char *key) {
        return lnfValue(d, file, group, key);
    };
    KSharedConfig::Ptr globals = KSharedConfig::openConfig(u"kdeglobals"_s, KConfig::NoGlobals);
    KSharedConfig::Ptr kwin = KSharedConfig::openConfig(u"kwinrc"_s, KConfig::NoGlobals);
    bool kwinChanged = false;

    if (parts.contains(u"colors"_s)) {
        const QString scheme = value(u"kdeglobals"_s, u"General"_s, "ColorScheme");
        if (!scheme.isEmpty()) startDetached(u"plasma-apply-colorscheme"_s, {scheme});
    }
    if (parts.contains(u"widgetStyle"_s)) {
        const QString style = value(u"kdeglobals"_s, u"KDE"_s, "widgetStyle");
        if (!style.isEmpty()) {
            globals->group(u"KDE"_s).writeEntry("widgetStyle", style, KConfig::Notify);
            globals->sync();
            notifyChange(2);
        }
    }
    if (parts.contains(u"icons"_s)) {
        const QString icons = value(u"kdeglobals"_s, u"Icons"_s, "Theme");
        if (!icons.isEmpty()) {
            // the libexec folders of the usual distributions
            const auto libexec = [](const QString &name) {
                const QStringList dirs{u"/usr/libexec"_s, u"/usr/lib/libexec"_s, u"/usr/lib64/libexec"_s, u"/usr/lib/x86_64-linux-gnu/libexec"_s,
                                       u"/usr/lib/aarch64-linux-gnu/libexec"_s, u"/usr/local/libexec"_s};
                return QStandardPaths::findExecutable(name, dirs);
            };
            const QString changeIcons = libexec(u"plasma-changeicons"_s);
            if (changeIcons.isEmpty()) qWarning("plasma-changeicons not found: the icon theme is set, but running programs are not told");
            else startDetached(changeIcons, {icons});
        }
    }
    if (parts.contains(u"plasmaTheme"_s)) {
        const QString theme = value(u"plasmarc"_s, u"Theme"_s, "name");
        if (!theme.isEmpty()) startDetached(u"plasma-apply-desktoptheme"_s, {theme});
    }
    if (parts.contains(u"cursors"_s)) {
        const QString cursor = value(u"kcminputrc"_s, u"Mouse"_s, "cursorTheme");
        if (!cursor.isEmpty()) startDetached(u"plasma-apply-cursortheme"_s, {cursor});
    }
    KConfigGroup deco = kwin->group(u"org.kde.kdecoration2"_s);
    if (parts.contains(u"decoration"_s)) {
        const QString library = value(u"kwinrc"_s, u"org.kde.kdecoration2"_s, "library");
        if (!library.isEmpty()) {
            deco.writeEntry("library", library, KConfig::Notify);
            const QString theme = value(u"kwinrc"_s, u"org.kde.kdecoration2"_s, "theme");
            if (theme.isEmpty()) deco.deleteEntry("theme", KConfig::Notify);
            else deco.writeEntry("theme", theme, KConfig::Notify);
            kwinChanged = true;
        }
    }
    if (parts.contains(u"borderSize"_s)) {
        const QString size = value(u"kwinrc"_s, u"org.kde.kdecoration2"_s, "BorderSize");
        if (!size.isEmpty()) {
            deco.writeEntry("BorderSize", size, KConfig::Notify);
            deco.writeEntry("BorderSizeAuto", false, KConfig::Notify);
            kwinChanged = true;
        }
    }
    if (parts.contains(u"titlebarLayout"_s)) {
        deco.writeEntry("ButtonsOnLeft", value(u"kwinrc"_s, u"org.kde.kdecoration2"_s, "ButtonsOnLeft"), KConfig::Notify);
        deco.writeEntry("ButtonsOnRight", value(u"kwinrc"_s, u"org.kde.kdecoration2"_s, "ButtonsOnRight"), KConfig::Notify);
        kwinChanged = true;
    }
    if (parts.contains(u"windowSwitcher"_s)) {
        const QString layout = value(u"kwinrc"_s, u"WindowSwitcher"_s, "LayoutName");
        if (!layout.isEmpty()) {
            kwin->group(u"TabBox"_s).writeEntry("LayoutName", layout, KConfig::Notify);
            kwinChanged = true;
        }
    }
    if (parts.contains(u"fonts"_s)) {
        const KConfigGroup g = KConfigGroup(&d, u"kdeglobals"_s).group(u"General"_s);
        for (const char *key : {"font", "fixed", "smallestReadableFont", "toolBarFont", "menuFont"}) {
            const QString f = g.readEntry(key, QString());
            if (!f.isEmpty()) globals->group(u"General"_s).writeEntry(key, f, KConfig::Notify);
        }
        const QString title = value(u"kdeglobals"_s, u"WM"_s, "activeFont");
        if (!title.isEmpty()) globals->group(u"WM"_s).writeEntry("activeFont", title, KConfig::Notify);
        globals->sync();
        notifyChange(1);
        kwinChanged = true;
    }
    if (parts.contains(u"splash"_s)) {
        KSharedConfig::Ptr splash = KSharedConfig::openConfig(u"ksplashrc"_s, KConfig::NoGlobals);
        QString theme = value(u"ksplashrc"_s, u"KSplash"_s, "Theme");
        if (theme.isEmpty()) theme = id;
        splash->group(u"KSplash"_s).writeEntry("Theme", theme, KConfig::Notify);
        splash->group(u"KSplash"_s).writeEntry("Engine", u"KSplashQML"_s, KConfig::Notify);
        splash->sync();
    }
    if (parts.contains(u"layout"_s)) {
        // panels and widgets of the theme, then where windows open
        QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.plasmashell"_s, u"/PlasmaShell"_s, u"org.kde.PlasmaShell"_s,
                                                          u"loadLookAndFeelDefaultLayout"_s);
        msg << id;
        QDBusConnection::sessionBus().asyncCall(msg);
        const KConfigGroup windows = KConfigGroup(&d, u"kwinrc"_s).group(u"Windows"_s);
        for (const QString &key : windows.keyList()) {
            kwin->group(u"Windows"_s).writeEntry(key, windows.readEntry(key), KConfig::Notify);
            kwinChanged = true;
        }
    }
    globals->group(u"KDE"_s).writeEntry("LookAndFeelPackage", id, KConfig::Notify);
    globals->sync();
    kwin->sync();
    if (kwinChanged) reloadKWin();
    QTimer::singleShot(2000, this, &LookThemes::bump);
}

QString LookThemes::saveCurrentTheme(const QString &name, const QString &previewUrl)
{
    QString slug = name.toLower();
    slug.replace(QRegularExpression(u"[^a-z0-9]+"_s), u"-"_s);
    slug.remove(QRegularExpression(u"^-+|-+$"_s));
    if (slug.isEmpty()) return u"name"_s;
    const QString id = u"org.kde.custom."_s + slug + u".desktop"_s;
    if (record(u"saveCurrentTheme "_s + id + u' ' + localPath(previewUrl))) return {};
    const QString dir = dataHome() + u"/plasma/look-and-feel/"_s + id;
    if (QFileInfo::exists(dir)) return u"exists"_s;
    QDir().mkpath(dir + u"/contents/previews"_s);
    QDir().mkpath(dir + u"/contents/layouts"_s);

    QJsonObject plugin{{u"Id"_s, id},
                       {u"Name"_s, name},
                       {u"Description"_s, name},
                       {u"License"_s, u"GPL-2.0+"_s},
                       {u"Version"_s, u"1.0"_s},
                       {u"Authors"_s, QJsonArray{QJsonObject{{u"Name"_s, KUser().property(KUser::FullName).toString()}}}}};
    QJsonObject meta{{u"KPackageStructure"_s, u"Plasma/LookAndFeel"_s}, {u"KPlugin"_s, plugin}, {u"X-Plasma-APIVersion"_s, u"2"_s}};
    QFile metaFile(dir + u"/metadata.json"_s);
    if (!metaFile.open(QIODevice::WriteOnly)) return u"write"_s;
    metaFile.write(QJsonDocument(meta).toJson());
    metaFile.close();

    // the current values of everything a global theme carries
    KConfig d(dir + u"/contents/defaults"_s, KConfig::SimpleConfig);
    const auto copy = [&](const QString &file, const QString &group, const QStringList &keys) {
        KSharedConfig::Ptr src = KSharedConfig::openConfig(file, KConfig::NoGlobals);
        const KConfigGroup from = src->group(group);
        KConfigGroup to = KConfigGroup(&d, file).group(group);
        for (const QString &key : keys) {
            if (from.hasKey(key)) to.writeEntry(key, from.readEntry(key));
        }
    };
    copy(u"kdeglobals"_s, u"General"_s, {u"ColorScheme"_s, u"font"_s, u"fixed"_s, u"smallestReadableFont"_s, u"toolBarFont"_s, u"menuFont"_s});
    copy(u"kdeglobals"_s, u"KDE"_s, {u"widgetStyle"_s});
    copy(u"kdeglobals"_s, u"Icons"_s, {u"Theme"_s});
    copy(u"kdeglobals"_s, u"WM"_s, {u"activeFont"_s});
    copy(u"plasmarc"_s, u"Theme"_s, {u"name"_s});
    copy(u"kcminputrc"_s, u"Mouse"_s, {u"cursorTheme"_s});
    copy(u"kwinrc"_s, u"org.kde.kdecoration2"_s, {u"library"_s, u"theme"_s, u"BorderSize"_s, u"ButtonsOnLeft"_s, u"ButtonsOnRight"_s});
    copy(u"ksplashrc"_s, u"KSplash"_s, {u"Theme"_s});
    {
        KSharedConfig::Ptr kwin = KSharedConfig::openConfig(u"kwinrc"_s, KConfig::NoGlobals);
        const QString switcher = kwin->group(u"TabBox"_s).readEntry("LayoutName", QString());
        if (!switcher.isEmpty()) KConfigGroup(&d, u"kwinrc"_s).group(u"WindowSwitcher"_s).writeEntry("LayoutName", switcher);
    }
    d.sync();

    const QString preview = localPath(previewUrl);
    if (!preview.isEmpty() && QFile::exists(preview)) {
        QImage(preview).scaled(1280, 800, Qt::KeepAspectRatio, Qt::SmoothTransformation).save(dir + u"/contents/previews/preview.png"_s);
    }
    // the panels and widgets as a layout script
    const QDBusMessage reply = sessionCall(u"org.kde.plasmashell"_s, u"/PlasmaShell"_s, u"org.kde.PlasmaShell"_s, u"dumpCurrentLayoutJS"_s);
    if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
        QFile js(dir + u"/contents/layouts/org.kde.plasma.desktop-layout.js"_s);
        if (js.open(QIODevice::WriteOnly)) js.write(reply.arguments().first().toByteArray());
    } else {
        QDir(dir + u"/contents/layouts"_s).removeRecursively();
    }
    bump();
    return {};
}

QVariantList LookThemes::unionStyles() const
{
    QVariantList out;
    QSet<QString> seen;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"union/styles"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (seen.contains(fi.fileName())) continue;
            QVariantMap info = packageInfo(fi.absoluteFilePath());
            if (info.isEmpty()) continue;
            seen.insert(fi.fileName());
            info[u"id"_s] = fi.fileName();
            if (info.value(u"name"_s).toString().isEmpty()) info[u"name"_s] = fi.fileName();
            info[u"removable"_s] = inHome(base);
            out << info;
        }
    }
    sortByName(out);
    return out;
}

QStringList LookThemes::userGtkThemes() const
{
    QStringList out;
    for (const QString &base : {dataHome() + u"/themes"_s, QDir::homePath() + u"/.themes"_s}) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            if (looksLike(fi.absoluteFilePath(), u"gtk"_s) && !out.contains(fi.fileName())) out << fi.fileName();
        }
    }
    return out;
}

// ---- kcfg ------------------------------------------------------------------

namespace
{
// the names a theme's own dialog (contents/ui/config.ui next to
// contents/config/main.xml) gives its options, as KDE's module shows
// them: kcfg key → text, translated in the theme's domain
// (X-KWin-Config-TranslationDomain in metadata.json)
QHash<QString, QString> uiLabels(const QString &mainXml)
{
    QHash<QString, QString> out;
    const QDir contents = QFileInfo(mainXml).dir().filePath(u".."_s);
    QFile f(contents.filePath(u"ui/config.ui"_s));
    if (!f.open(QIODevice::ReadOnly)) return out;
    QByteArray domain;
    QFile meta(contents.filePath(u"../metadata.json"_s));
    if (meta.open(QIODevice::ReadOnly))
        domain = QJsonDocument::fromJson(meta.readAll()).object().value(u"X-KWin-Config-TranslationDomain"_s).toString().toUtf8();
    auto tr = [&domain](const QString &t) {
        QString s = domain.isEmpty() ? t : i18nd(domain.constData(), t.toUtf8().constData());
        return s.remove(QRegularExpression(u"&(?!&)"_s)).trimmed();
    };
    QXmlStreamReader xml(&f);
    // the open widgets: [name, class, title/text]
    struct W { QString name, cls, text, buddy; };
    QList<W> stack;
    QString prop, text;
    QStringList groupTitles;   // titles of the open group boxes
    QHash<QString, QString> buddies;   // key → label text pointing to it
    while (!xml.atEnd()) {
        xml.readNext();
        const auto tag = xml.name();
        if (xml.isStartElement()) {
            text.clear();
            if (tag == u"widget") stack << W{xml.attributes().value(u"name"_s).toString(), xml.attributes().value(u"class"_s).toString(), {}, {}};
            else if (tag == u"property") prop = xml.attributes().value(u"name"_s).toString();
        } else if (xml.isCharacters()) {
            text += xml.text().toString();
        } else if (xml.isEndElement()) {
            if ((tag == u"string" || tag == u"cstring") && !stack.isEmpty()) {
                if (prop == u"text" || prop == u"title") {
                    stack.last().text = text;
                    if (prop == u"title") groupTitles << tr(text);
                } else if (prop == u"buddy") {
                    stack.last().buddy = text;
                }
            } else if (tag == u"property") {
                prop.clear();
            } else if (tag == u"widget" && !stack.isEmpty()) {
                const W w = stack.takeLast();
                if (w.cls == u"QLabel" && w.buddy.startsWith(u"kcfg_"_s)) {
                    buddies[w.buddy.mid(5)] = tr(w.text);
                } else if (w.name.startsWith(u"kcfg_"_s)) {
                    QString label = w.text.isEmpty() ? QString() : tr(w.text);
                    // a radio button names one choice: "Title alignment: Left"
                    if (w.cls == u"QRadioButton" && !groupTitles.isEmpty() && !label.isEmpty())
                        label = groupTitles.last() + u": "_s + label;
                    if (!label.isEmpty()) out[w.name.mid(5)] = label;
                }
                // a group box ends: its title no longer applies
                if (!w.text.isEmpty() && (w.cls.contains(u"GroupBox"_s) || w.cls.contains(u"ButtonGroup"_s)) && !groupTitles.isEmpty())
                    groupTitles.removeLast();
            }
        }
    }
    for (auto it = buddies.cbegin(); it != buddies.cend(); ++it)
        if (!out.contains(it.key())) out[it.key()] = it.value();
    return out;
}
}

QVariantList LookThemes::kcfgEntries(const QString &kcfgName) const
{
    QVariantList out;
    const QHash<QString, QString> fromUi = kcfgName.startsWith(u'/') ? uiLabels(kcfgName) : QHash<QString, QString>();
    // a name in config.kcfg/ or the path of a theme's own file (main.xml)
    QFile f(kcfgName.startsWith(u'/') ? kcfgName
                                      : QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"config.kcfg/"_s + kcfgName + u".kcfg"_s));
    if (!f.open(QIODevice::ReadOnly)) return out;
    QXmlStreamReader xml(&f);
    QString group;
    QVariantMap entry;
    QStringList choices, paramValues;
    QString paramName, text;
    QVariantMap defaults;   // param value ("" for none) → default
    QString defaultParam;
    while (!xml.atEnd()) {
        xml.readNext();
        const QString tag = xml.name().toString();
        if (xml.isStartElement()) {
            text.clear();
            if (tag == u"group") {
                group = xml.attributes().value(u"name"_s).toString();
            } else if (tag == u"entry") {
                entry = {{u"name"_s, xml.attributes().value(u"key"_s).isEmpty() ? xml.attributes().value(u"name"_s).toString()
                                                                                  : xml.attributes().value(u"key"_s).toString()},
                         {u"type"_s, xml.attributes().value(u"type"_s).toString().trimmed()}};
                choices.clear();
                paramValues.clear();
                paramName.clear();
                defaults.clear();
            } else if (tag == u"choice") {
                choices << xml.attributes().value(u"name"_s).toString();
            } else if (tag == u"parameter") {
                paramName = xml.attributes().value(u"name"_s).toString();
            } else if (tag == u"default") {
                defaultParam = xml.attributes().value(u"param"_s).toString();
            }
        } else if (xml.isCharacters()) {
            text += xml.text().toString();
        } else if (xml.isEndElement()) {
            if (tag == u"default") {
                defaults[defaultParam] = text.trimmed();
            } else if (tag == u"value" && !paramName.isEmpty()) {
                paramValues << text.trimmed();
            } else if (tag == u"min" || tag == u"max" || tag == u"label") {
                entry[tag] = text.trimmed();
            } else if (tag == u"entry") {
                if (group.contains(u"$("_s) || entry.value(u"name"_s).toString().isEmpty()) continue;
                entry[u"group"_s] = group;
                entry[u"choices"_s] = choices;
                const QString name = entry.value(u"name"_s).toString();
                if (fromUi.contains(name)) entry[u"label"_s] = fromUi.value(name);
                if (paramValues.isEmpty()) {
                    entry[u"key"_s] = name;
                    entry[u"default"_s] = defaults.value(QString());
                    out << entry;
                } else {
                    const QString stem = name.left(name.indexOf(u"$("_s));
                    for (const QString &v : std::as_const(paramValues)) {
                        QVariantMap e = entry;
                        e[u"key"_s] = stem + v;
                        e[u"param"_s] = v;
                        e[u"default"_s] = defaults.value(v, defaults.value(QString()));
                        out << e;
                    }
                }
            }
        }
    }
    return out;
}

// ---- Wallpaper -------------------------------------------------------------

namespace
{
// the desktops (one per screen) of the current activity in Plasma's config:
// screen → containment group
QMap<int, QString> desktopContainments()
{
    QMap<int, QString> out;
    KSharedConfig::Ptr cfg = KSharedConfig::openConfig(u"plasma-org.kde.plasma.desktop-appletsrc"_s, KConfig::NoGlobals);
    cfg->reparseConfiguration();
    KSharedConfig::Ptr act = KSharedConfig::openConfig(u"kactivitymanagerdrc"_s, KConfig::NoGlobals);
    const QString current = act->group(u"main"_s).readEntry("currentActivity", QString());
    const KConfigGroup all = cfg->group(u"Containments"_s);
    for (const QString &id : all.groupList()) {
        const KConfigGroup c = all.group(id);
        if (c.readEntry("formfactor", 0) != 0 || !c.hasKey("wallpaperplugin") || c.readEntry("plugin", QString()) == u"org.kde.panel") continue;
        const int screen = c.readEntry("lastScreen", -1);
        if (screen < 0) continue;
        const QString activity = c.readEntry("activityId", QString());
        if (!out.contains(screen) || (!current.isEmpty() && activity == current)) out[screen] = id;
    }
    return out;
}
} // namespace

QVariantList LookThemes::wallpaperScreens() const
{
    QVariantList out;
    const QMap<int, QString> desks = desktopContainments();
    // Plasma counts the primary screen first, the others in their order
    QList<QScreen *> screens = QGuiApplication::screens();
    if (QScreen *primary = QGuiApplication::primaryScreen()) {
        screens.removeAll(primary);
        screens.prepend(primary);
    }
    const QList<int> ids = desks.isEmpty() ? QList<int>{0} : desks.keys();
    for (int id : ids) {
        out << QVariantMap{{u"id"_s, id}, {u"name"_s, id < screens.size() ? screens[id]->name() : QString()}};
    }
    return out;
}

QVariantMap LookThemes::wallpaperOf(int screen) const
{
    const QMap<int, QString> desks = desktopContainments();
    QVariantMap general;
    QString plugin = u"org.kde.image"_s;
    if (desks.contains(screen)) {
        KSharedConfig::Ptr cfg = KSharedConfig::openConfig(u"plasma-org.kde.plasma.desktop-appletsrc"_s, KConfig::NoGlobals);
        const KConfigGroup c = cfg->group(u"Containments"_s).group(desks[screen]);
        plugin = c.readEntry("wallpaperplugin", plugin);
        const KConfigGroup g = c.group(u"Wallpaper"_s).group(plugin).group(u"General"_s);
        for (const QString &key : g.keyList()) {
            general[key] = g.readEntry(key);
        }
    }
    return {{u"plugin"_s, plugin}, {u"General"_s, general}};
}

void LookThemes::setWallpaper(const QString &plugin, const QVariantMap &values, int screen)
{
    // numbers from QML arrive as double, lists as variant lists: give
    // Plasma the types its config expects
    QVariantMap clean;
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        QVariant v = it.value();
        if (v.typeId() == QMetaType::Double && v.toDouble() == qint64(v.toDouble())) v = int(v.toDouble());
        else if (v.typeId() == QMetaType::QVariantList) v = v.toStringList();
        clean[it.key()] = v;
    }
    if (record(u"setWallpaper "_s + plugin + u' ' + QString::number(screen) + u' '
               + QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(clean)).toJson(QJsonDocument::Compact))))
        return;
    if (QDBusConnection::sessionBus().interface()->isServiceRegistered(u"org.kde.plasmashell"_s)) {
        QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.plasmashell"_s, u"/PlasmaShell"_s, u"org.kde.PlasmaShell"_s, u"setWallpaper"_s);
        msg << plugin << clean << uint(screen);
        QDBusConnection::sessionBus().asyncCall(msg);
    } else {
        // Plasma is not running: write its config, read at the next start
        const QMap<int, QString> desks = desktopContainments();
        if (!desks.contains(screen)) return;
        KSharedConfig::Ptr cfg = KSharedConfig::openConfig(u"plasma-org.kde.plasma.desktop-appletsrc"_s, KConfig::NoGlobals);
        KConfigGroup c = cfg->group(u"Containments"_s).group(desks[screen]);
        c.writeEntry("wallpaperplugin", plugin);
        KConfigGroup g = c.group(u"Wallpaper"_s).group(plugin).group(u"General"_s);
        for (auto it = clean.cbegin(); it != clean.cend(); ++it) g.writeEntry(it.key().toUtf8().constData(), it.value());
        cfg->sync();
    }
    QTimer::singleShot(1200, this, &LookThemes::bump);
}
