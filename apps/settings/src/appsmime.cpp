/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appsmime.h"
#include "registry.h"

#include <KApplicationTrader>
#include <KConfigGroup>
#include <KPluginMetaData>
#include <KService>
#include <KSharedConfig>

#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QMap>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsMime)

namespace
{
KSharedConfig::Ptr mimeApps()
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"mimeapps.list"_s, KConfig::NoGlobals, QStandardPaths::GenericConfigLocation);
    config->reparseConfiguration();
    return config;
}

KConfigGroup embedGroup()
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"filetypesrc"_s, KConfig::NoGlobals);
    config->reparseConfiguration();
    return config->group(u"EmbedSettings"_s);
}

// what the file manager does without a choice: pictures, folders and
// multipart files are shown inside, everything else opens its app (the
// same rule keditfiletype and KParts use)
bool defaultEmbed(const QString &group)
{
    return group == u"image" || group == u"inode" || group == u"multipart";
}

QString fileOf(const QString &name)
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/mime/packages/"_s + QString(name).replace(u'/', u'-') + u".xml"_s;
}

// whether the system (not the user) defines the type
bool systemDefines(const QString &name)
{
    const QString own = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation)) {
        if (dir == own) continue;
        if (QFile::exists(dir + u"/mime/"_s + name + u".xml"_s)) return true;
    }
    return false;
}

QVariantMap serviceInfo(const KService::Ptr &s)
{
    return {{u"id"_s, s->desktopEntryName()}, {u"name"_s, s->name()}, {u"icon"_s, s->icon()}, {u"comment"_s, s->comment()}};
}

QString entryOf(const QString &id)
{
    // ids come without ".desktop"; storage ids of apps in subfolders keep theirs
    const KService::Ptr s = KService::serviceByDesktopName(id);
    return s ? s->storageId() : id + u".desktop"_s;
}

QString xmlEscape(const QString &s)
{
    return s.toHtmlEscaped();
}
}

AppsMime::AppsMime(QObject *parent)
    : QObject(parent)
{
}

QString AppsMime::packagesDir() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/mime/packages"_s;
}

QVariantList AppsMime::groups() const
{
    QMap<QString, int> count;
    for (const QMimeType &m : QMimeDatabase().allMimeTypes()) {
        if (m.isDefault()) continue;
        ++count[m.name().section(u'/', 0, 0)];
    }
    QVariantList out;
    for (auto it = count.cbegin(); it != count.cend(); ++it) {
        out << QVariantMap{{u"name"_s, it.key()}, {u"count"_s, it.value()}};
    }
    return out;
}

QVariantList AppsMime::types(const QString &group, const QString &query) const
{
    const QString q = query.trimmed().toLower().remove(QRegularExpression(u"^\\*?\\."_s));
    QList<QMimeType> all = QMimeDatabase().allMimeTypes();
    std::sort(all.begin(), all.end(), [](const QMimeType &a, const QMimeType &b) { return a.name() < b.name(); });
    QVariantList out;
    for (const QMimeType &m : std::as_const(all)) {
        if (m.isDefault()) continue;
        if (!group.isEmpty() && m.name().section(u'/', 0, 0) != group) continue;
        if (!q.isEmpty()) {
            bool hit = m.name().contains(q) || m.comment().toLower().contains(q);
            for (const QString &p : m.globPatterns()) hit = hit || p.toLower().contains(q);
            if (!hit) continue;
        }
        out << QVariantMap{{u"name"_s, m.name()}, {u"comment"_s, m.comment()}, {u"icon"_s, m.iconName()},
                           {u"genericIcon"_s, m.genericIconName()}, {u"patterns"_s, m.globPatterns()},
                           {u"own"_s, QFile::exists(fileOf(m.name()))}};
        if (out.size() >= 400) break;
    }
    return out;
}

QVariantMap AppsMime::details(const QString &name) const
{
    const QMimeType m = QMimeDatabase().mimeTypeForName(name);
    const bool userFile = QFile::exists(fileOf(name));
    return {{u"name"_s, name},
            {u"valid"_s, m.isValid()},
            {u"comment"_s, m.comment()},
            {u"icon"_s, m.iconName()},
            {u"genericIcon"_s, m.genericIconName()},
            {u"patterns"_s, m.globPatterns()},
            {u"aliases"_s, m.aliases()},
            {u"parents"_s, m.parentMimeTypes()},
            {u"own"_s, userFile && !systemDefines(name)},
            {u"changed"_s, userFile && systemDefines(name)},
            {u"embed"_s, embedding(name)},
            {u"embedDefault"_s, embedding(name.section(u'/', 0, 0))}};
}

QVariantList AppsMime::appsFor(const QString &name) const
{
    QVariantList out;
    QSet<QString> seen;
    for (const KService::Ptr &s : KApplicationTrader::queryByMimeType(name)) {
        if (seen.contains(s->desktopEntryName())) continue;
        seen.insert(s->desktopEntryName());
        out << serviceInfo(s);
    }
    return out;
}

QVariantList AppsMime::allParts() const
{
    QVariantList out;
    for (const KPluginMetaData &md : KPluginMetaData::findPlugins(u"kf6/parts"_s)) {
        out << QVariantMap{{u"id"_s, md.pluginId()}, {u"name"_s, md.name()}, {u"icon"_s, md.iconName()}, {u"mimeTypes"_s, md.mimeTypes()}};
    }
    return out;
}

QVariantList AppsMime::partsFor(const QString &name) const
{
    const KSharedConfig::Ptr config = mimeApps();
    const QStringList added = config->group(u"Added KDE Service Associations"_s).readXdgListEntry(name);
    const QStringList removed = config->group(u"Removed KDE Service Associations"_s).readXdgListEntry(name);
    QList<KPluginMetaData> parts;
    for (const KPluginMetaData &md : KPluginMetaData::findPlugins(u"kf6/parts"_s)) {
        if (md.supportsMimeType(name) || added.contains(md.pluginId())) parts << md;
    }
    // the user's order first, then the rest by their own preference
    auto rank = [&](const KPluginMetaData &md) {
        const int i = added.indexOf(md.pluginId());
        return i >= 0 ? i : 1000 - md.value(u"X-KDE-InitialPreference"_s, 0);
    };
    std::stable_sort(parts.begin(), parts.end(), [&](const KPluginMetaData &a, const KPluginMetaData &b) { return rank(a) < rank(b); });
    QVariantList out;
    for (const KPluginMetaData &md : std::as_const(parts)) {
        if (removed.contains(md.pluginId())) continue;
        out << QVariantMap{{u"id"_s, md.pluginId()}, {u"name"_s, md.name()}, {u"icon"_s, md.iconName()}};
    }
    return out;
}

void AppsMime::setApps(const QString &name, const QStringList &ids)
{
    // what the system would offer without the user's choice, to know what
    // the user removed
    QStringList before;
    for (const QVariant &v : appsFor(name)) before << v.toMap().value(u"id"_s).toString();
    KSharedConfig::Ptr config = mimeApps();
    KConfigGroup added(config, u"Added Associations"_s);
    KConfigGroup removed(config, u"Removed Associations"_s);
    KConfigGroup defaults(config, u"Default Applications"_s);
    QStringList addedList;
    for (const QString &id : ids) addedList << entryOf(id);
    QStringList removedList = removed.readXdgListEntry(name);
    for (const QString &id : std::as_const(before)) {
        const QString e = entryOf(id);
        if (!ids.contains(id) && !removedList.contains(e)) removedList << e;
    }
    for (const QString &e : std::as_const(addedList)) removedList.removeAll(e);
    if (addedList.isEmpty()) {
        added.deleteEntry(name);
        defaults.deleteEntry(name);
    } else {
        added.writeXdgListEntry(name, addedList);
        defaults.writeXdgListEntry(name, {addedList.first()});
    }
    if (removedList.isEmpty()) removed.deleteEntry(name);
    else removed.writeXdgListEntry(name, removedList);
    config->sync();
    rebuild(false);
}

void AppsMime::setParts(const QString &name, const QStringList &ids)
{
    QStringList before;
    for (const QVariant &v : partsFor(name)) before << v.toMap().value(u"id"_s).toString();
    KSharedConfig::Ptr config = mimeApps();
    KConfigGroup added(config, u"Added KDE Service Associations"_s);
    KConfigGroup removed(config, u"Removed KDE Service Associations"_s);
    QStringList removedList = removed.readXdgListEntry(name);
    for (const QString &id : std::as_const(before)) {
        if (!ids.contains(id) && !removedList.contains(id)) removedList << id;
    }
    for (const QString &id : ids) removedList.removeAll(id);
    if (ids.isEmpty()) added.deleteEntry(name);
    else added.writeXdgListEntry(name, ids);
    if (removedList.isEmpty()) removed.deleteEntry(name);
    else removed.writeXdgListEntry(name, removedList);
    config->sync();
    rebuild(false);
}

int AppsMime::embedding(const QString &name) const
{
    const KConfigGroup g = embedGroup();
    const QString key = u"embed-"_s + name;
    if (!name.contains(u'/')) {
        return g.readEntry(key, defaultEmbed(name)) ? 1 : 2;
    }
    if (!g.hasKey(key)) return 0;
    return g.readEntry(key, false) ? 1 : 2;
}

void AppsMime::setEmbedding(const QString &name, int mode)
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"filetypesrc"_s, KConfig::NoGlobals);
    KConfigGroup g(config, u"EmbedSettings"_s);
    const QString key = u"embed-"_s + name;
    if (mode == 0) g.deleteEntry(key, KConfig::Notify);
    else g.writeEntry(key, mode == 1, KConfig::Notify);
    config->sync();
    ++m_revision;
    Q_EMIT changed();
}

void AppsMime::setDefinition(const QString &name, const QString &comment, const QString &icon, const QStringList &patterns)
{
    QDir().mkpath(packagesDir());
    QSaveFile f(fileOf(name));
    if (!f.open(QIODevice::WriteOnly)) return;
    // the same form keditfiletype writes: the own patterns replace the
    // system's (glob-deleteall)
    QString xml = u"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                  u"<mime-info xmlns=\"http://www.freedesktop.org/standards/shared-mime-info\">\n"
                  u"  <mime-type type=\""_s + xmlEscape(name) + u"\">\n"_s;
    if (!comment.isEmpty()) xml += u"    <comment>"_s + xmlEscape(comment) + u"</comment>\n"_s;
    if (!icon.isEmpty()) xml += u"    <icon name=\""_s + xmlEscape(icon) + u"\"/>\n"_s;
    xml += u"    <glob-deleteall/>\n"_s;
    for (const QString &p : patterns) {
        if (!p.trimmed().isEmpty()) xml += u"    <glob pattern=\""_s + xmlEscape(p.trimmed()) + u"\"/>\n"_s;
    }
    xml += u"  </mime-type>\n</mime-info>\n"_s;
    f.write(xml.toUtf8());
    if (!f.commit()) return;
    rebuild(true);
}

bool AppsMime::addType(const QString &group, const QString &sub)
{
    static const QRegularExpression valid(u"^[a-z0-9][a-z0-9!#$&.+^_-]*$"_s);
    const QString name = group + u'/' + sub.trimmed().toLower();
    if (!valid.match(group).hasMatch() || !valid.match(sub.trimmed().toLower()).hasMatch()) return false;
    if (QMimeDatabase().mimeTypeForName(name).isValid()) return false;
    setDefinition(name, {}, {}, {});
    return true;
}

void AppsMime::removeDefinition(const QString &name)
{
    QFile::remove(fileOf(name));
    rebuild(true);
}

QVariantList AppsMime::allApps() const
{
    const KService::List all = KApplicationTrader::query([](const KService::Ptr &s) { return !s->noDisplay(); });
    QVariantList out;
    QSet<QString> seen;
    for (const KService::Ptr &s : all) {
        if (seen.contains(s->desktopEntryName())) continue;
        seen.insert(s->desktopEntryName());
        out << serviceInfo(s);
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QVariantList AppsMime::appsSupporting(const QString &mime, bool terminal) const
{
    const KService::List services = terminal ? KApplicationTrader::query([](const KService::Ptr &s) {
        return s->categories().contains(u"TerminalEmulator"_s) && !s->noDisplay();
    })
                                             : KApplicationTrader::queryByMimeType(mime);
    QVariantList out;
    QSet<QString> seen;
    for (const KService::Ptr &s : services) {
        if (s->noDisplay() || seen.contains(s->desktopEntryName())) continue;
        seen.insert(s->desktopEntryName());
        out << serviceInfo(s);
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QStringList AppsMime::unsupported(const QString &appId, const QStringList &mimes) const
{
    const KService::Ptr s = KService::serviceByDesktopName(appId);
    if (!s) return mimes;
    QStringList out;
    for (const QString &m : mimes) {
        if (!s->hasMimeType(m) && !s->schemeHandlers().contains(m.section(u'/', 1))) out << m;
    }
    return out;
}

QStringList AppsMime::supportedOf(const QString &appId, const QString &prefix) const
{
    const KService::Ptr s = KService::serviceByDesktopName(appId);
    QStringList out;
    if (!s) return out;
    for (const QString &m : s->mimeTypes()) {
        if (m.startsWith(prefix)) out << m;
    }
    return out;
}

void AppsMime::setDefault(const QStringList &mimes, const QString &appId)
{
    const KService::Ptr s = KService::serviceByDesktopName(appId);
    const QString entry = s ? s->storageId() : appId + u".desktop"_s;
    KSharedConfig::Ptr config = mimeApps();
    KConfigGroup defaults(config, u"Default Applications"_s);
    KConfigGroup added(config, u"Added Associations"_s);
    KConfigGroup removed(config, u"Removed Associations"_s);
    for (const QString &mime : mimes) {
        defaults.writeXdgListEntry(mime, {entry});
        QStringList list = added.readXdgListEntry(mime);
        list.removeAll(entry);
        list.prepend(entry);
        added.writeXdgListEntry(mime, list);
        QStringList gone = removed.readXdgListEntry(mime);
        if (gone.removeAll(entry) > 0) {
            if (gone.isEmpty()) removed.deleteEntry(mime);
            else removed.writeXdgListEntry(mime, gone);
        }
    }
    config->sync();
    if (mimes.contains(u"x-scheme-handler/http"_s)) {
        // KIO and Plasma ask kdeglobals for the browser
        KSharedConfig::Ptr globals = KSharedConfig::openConfig(u"kdeglobals"_s);
        KConfigGroup general(globals, u"General"_s);
        general.writeEntry("BrowserApplication", entry, KConfig::Notify);
        globals->sync();
    }
    rebuild(false);
}

QString AppsMime::defaultFor(const QString &mime) const
{
    const KService::Ptr s = KApplicationTrader::preferredService(mime);
    return s ? s->desktopEntryName() : QString();
}

QString AppsMime::defaultTerminal() const
{
    KSharedConfig::Ptr globals = KSharedConfig::openConfig(u"kdeglobals"_s);
    globals->reparseConfiguration();
    QString id = globals->group(u"General"_s).readEntry("TerminalService");
    if (id.endsWith(u".desktop"_s)) id.chop(8);
    return id.isEmpty() ? u"org.kde.konsole"_s : id;
}

void AppsMime::setDefaultTerminal(const QString &appId)
{
    const KService::Ptr s = KService::serviceByDesktopName(appId);
    if (!s) return;
    KSharedConfig::Ptr globals = KSharedConfig::openConfig(u"kdeglobals"_s);
    KConfigGroup general(globals, u"General"_s);
    general.writeEntry("TerminalApplication", s->exec(), KConfig::Notify);
    general.writeEntry("TerminalService", s->storageId(), KConfig::Notify);
    globals->sync();
    ++m_revision;
    Q_EMIT changed();
}

QVariantMap AppsMime::app(const QString &appId) const
{
    const KService::Ptr s = KService::serviceByDesktopName(appId);
    if (!s) return {{u"id"_s, appId}, {u"name"_s, appId}, {u"icon"_s, u"application-x-executable"_s}};
    return serviceInfo(s);
}

void AppsMime::rebuild(bool mimeDatabase)
{
    // QML sees the written files at once; the lists of apps follow when
    // ksycoca is rebuilt
    ++m_revision;
    Q_EMIT changed();
    if (!m_busy) {
        m_busy = true;
        Q_EMIT busyChanged();
    }
    ++m_pending;
    auto *sycoca = new QProcess(this);
    const auto over = [this, sycoca]() {
        sycoca->deleteLater();
        if (--m_pending == 0) {
            m_busy = false;
            Q_EMIT busyChanged();
        }
        ++m_revision;
        Q_EMIT changed();
    };
    connect(sycoca, &QProcess::finished, this, over);
    // a missing program ends no "finished": count down here too
    connect(sycoca, &QProcess::errorOccurred, this, [over](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) over();
    });
    if (mimeDatabase) {
        auto *update = new QProcess(this);
        connect(update, &QProcess::finished, this, [update, sycoca]() {
            update->deleteLater();
            sycoca->start(u"kbuildsycoca6"_s, {u"--noincremental"_s});
        });
        connect(update, &QProcess::errorOccurred, this, [update, sycoca](QProcess::ProcessError e) {
            if (e != QProcess::FailedToStart) return;
            update->deleteLater();
            sycoca->start(u"kbuildsycoca6"_s, {u"--noincremental"_s});
        });
        update->start(u"update-mime-database"_s, {QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/mime"_s});
    } else {
        sycoca->start(u"kbuildsycoca6"_s, {});
    }
}
