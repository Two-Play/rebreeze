/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "desktools.h"
#include "registry.h"

#include <KApplicationTrader>
#include <KConfig>
#include <KConfigGroup>
#include <KService>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QSet>
#include <QStandardPaths>

#include <algorithm>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DeskTools)

namespace
{
// notifyrc files of all installed apps and services: name → path
QHash<QString, QString> notifyRcFiles()
{
    QHash<QString, QString> out;
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"knotifications6"_s, QStandardPaths::LocateDirectory)) {
        for (const QString &f : QDir(dir).entryList({u"*.notifyrc"_s}, QDir::Files)) {
            const QString name = f.chopped(9);
            // the first folder wins (the user's own comes first)
            if (!out.contains(name)) out.insert(name, dir + u'/' + f);
        }
    }
    return out;
}

QStringList splitActions(const QString &value)
{
    QStringList out;
    for (const QString &a : value.split(u'|', Qt::SkipEmptyParts)) {
        if (a != u"None") out << a.trimmed();
    }
    std::sort(out.begin(), out.end());
    return out;
}

QString statePath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + u"/krunnerstaterc"_s;
}

const QString featureKey = u"org.kde.ActivityManager.Resources.Scoring/isOTR/"_s;
}

DeskTools::DeskTools(QObject *parent)
    : QObject(parent)
{
}

QVariantList DeskTools::notificationSources() const
{
    QVariantList apps, services;
    QSet<QString> seenApps;
    auto addApp = [&](const KService::Ptr &s, const QString &notifyRc) {
        const QString entry = s->desktopEntryName();
        if (seenApps.contains(entry)) {
            // an app found twice keeps its event file
            if (!notifyRc.isEmpty()) {
                for (QVariant &v : apps) {
                    QVariantMap m = v.toMap();
                    if (m.value(u"desktopEntry"_s) == entry) { m[u"notifyRc"_s] = notifyRc; v = m; }
                }
            }
            return;
        }
        seenApps.insert(entry);
        apps << QVariantMap{{u"id"_s, entry}, {u"type"_s, u"app"_s}, {u"desktopEntry"_s, entry}, {u"notifyRc"_s, notifyRc},
                            {u"name"_s, s->name()}, {u"icon"_s, s->icon()}};
    };

    // like KDE's module: event files that belong to an app are that app,
    // the others are system services
    const QHash<QString, QString> files = notifyRcFiles();
    for (auto it = files.cbegin(); it != files.cend(); ++it) {
        KConfig file(it.value(), KConfig::SimpleConfig);
        const KConfigGroup global = file.group(u"Global"_s);
        const QString entry = global.readEntry("DesktopEntry");
        if (!entry.isEmpty()) {
            if (const KService::Ptr s = KService::serviceByDesktopName(entry)) {
                addApp(s, it.key());
                continue;
            }
        }
        QString name = global.readEntry("Name");
        if (name.isEmpty()) name = global.readEntry("Comment");
        if (name.isEmpty()) name = it.key();
        services << QVariantMap{{u"id"_s, it.key()}, {u"type"_s, u"service"_s}, {u"desktopEntry"_s, QString()}, {u"notifyRc"_s, it.key()},
                                {u"name"_s, name}, {u"icon"_s, global.readEntry("IconName", u"preferences-desktop-notification"_s)}};
    }
    // apps that say they send notifications, and apps that sent some
    const KService::List flagged = KApplicationTrader::query([](const KService::Ptr &s) {
        return s->property<bool>(u"X-GNOME-UsesNotifications"_s);
    });
    for (const KService::Ptr &s : flagged) addApp(s, QString());
    KConfig plasma(u"plasmanotifyrc"_s, KConfig::NoGlobals);
    for (const QString &entry : plasma.group(u"Applications"_s).groupList()) {
        if (const KService::Ptr s = KService::serviceByDesktopName(entry)) addApp(s, QString());
    }

    auto byName = [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    };
    std::sort(apps.begin(), apps.end(), byName);
    std::sort(services.begin(), services.end(), byName);
    return apps + services;
}

QVariantList DeskTools::notificationEvents(const QString &notifyRc) const
{
    QVariantList out;
    const QString path = notifyRcFiles().value(notifyRc);
    if (path.isEmpty()) return out;
    KConfig defaults(path, KConfig::SimpleConfig);
    KConfig user(notifyRc + u".notifyrc"_s, KConfig::NoGlobals);
    QStringList groups = defaults.groupList();
    std::sort(groups.begin(), groups.end());
    for (const QString &g : groups) {
        if (!g.startsWith(u"Event/")) continue;
        const KConfigGroup d = defaults.group(g);
        const KConfigGroup u = user.group(g);
        const QStringList defaultActions = splitActions(d.readEntry("Action"));
        const QString defaultSound = d.readEntry("Sound");
        out << QVariantMap{{u"id"_s, g.mid(6)}, {u"name"_s, d.readEntry("Name", g.mid(6))}, {u"comment"_s, d.readEntry("Comment")},
                           {u"actions"_s, u.hasKey("Action") ? splitActions(u.readEntry("Action")) : defaultActions},
                           {u"defaultActions"_s, defaultActions},
                           {u"sound"_s, u.readEntry("Sound", defaultSound)}, {u"defaultSound"_s, defaultSound}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

void DeskTools::setNotificationEvent(const QString &notifyRc, const QString &eventId, const QStringList &actions, const QString &sound)
{
    for (const QVariant &v : notificationEvents(notifyRc)) {
        const QVariantMap e = v.toMap();
        if (e.value(u"id"_s).toString() != eventId) continue;
        KConfig user(notifyRc + u".notifyrc"_s, KConfig::NoGlobals);
        KConfigGroup g = user.group(u"Event/"_s + eventId);
        QStringList sorted = actions;
        std::sort(sorted.begin(), sorted.end());
        // only what differs from the app's defaults is kept
        if (sorted == e.value(u"defaultActions"_s).toStringList()) g.deleteEntry("Action", KConfig::Notify);
        else g.writeEntry("Action", sorted.isEmpty() ? u"None"_s : sorted.join(u'|'), KConfig::Notify);
        if (sound == e.value(u"defaultSound"_s).toString()) g.deleteEntry("Sound", KConfig::Notify);
        else g.writeEntry("Sound", sound, KConfig::Notify);
        user.sync();
        break;
    }
    // running apps re-read their notification settings on this signal
    QDBusMessage msg = QDBusMessage::createSignal(u"/Config"_s, u"org.kde.knotification"_s, u"reparseConfiguration"_s);
    msg.setArguments({notifyRc});
    QDBusConnection::sessionBus().send(msg);
    Q_EMIT changed();
}

void DeskTools::resetNotificationEvents(const QString &notifyRc)
{
    KConfig user(notifyRc + u".notifyrc"_s, KConfig::NoGlobals);
    for (const QString &g : user.groupList()) {
        if (g.startsWith(u"Event/")) user.deleteGroup(g, KConfig::Notify);
    }
    user.sync();
    QDBusMessage msg = QDBusMessage::createSignal(u"/Config"_s, u"org.kde.knotification"_s, u"reparseConfiguration"_s);
    msg.setArguments({notifyRc});
    QDBusConnection::sessionBus().send(msg);
    Q_EMIT changed();
}

QString DeskTools::soundFile(const QString &sound) const
{
    if (sound.isEmpty()) return {};
    QString s = sound;
    if (s.startsWith(u"file:")) s = QUrl(s).toLocalFile();
    if (QFileInfo(s).isAbsolute()) return QFile::exists(s) ? s : QString();
    // a name from the sound theme ("message-new-instant") or a file in
    // the shared sound folder ("Oxygen-Im-Message-In.ogg")
    KConfig globals(u"kdeglobals"_s);
    const QString theme = globals.group(u"Sounds"_s).readEntry("Theme", u"ocean"_s);
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"sounds"_s, QStandardPaths::LocateDirectory)) {
        if (QFile::exists(dir + u'/' + s)) return dir + u'/' + s;
        for (const QString &t : {theme, u"ocean"_s, u"freedesktop"_s}) {
            for (const QString &ext : {u".oga"_s, u".ogg"_s, u".wav"_s}) {
                const QString f = dir + u'/' + t + u"/stereo/"_s + s + ext;
                if (QFile::exists(f)) return f;
            }
        }
    }
    return {};
}

QString DeskTools::localFile(const QUrl &url) const
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString();
}

QStringList DeskTools::searchHistoryKeys() const
{
    KConfig state(statePath(), KConfig::SimpleConfig);
    const KConfigGroup history = state.group(u"PlasmaRunnerManager"_s).group(u"History"_s);
    QStringList out;
    for (const QString &k : history.keyList()) {
        if (!history.readEntry(k, QStringList()).isEmpty()) out << k;
    }
    return out;
}

void DeskTools::clearSearchHistory(const QString &activity)
{
    KConfig state(statePath(), KConfig::SimpleConfig);
    KConfigGroup history = state.group(u"PlasmaRunnerManager"_s).group(u"History"_s);
    if (activity.isEmpty()) history.deleteGroup(KConfig::Notify);
    else history.deleteEntry(activity, KConfig::Notify);
    state.sync();
    Q_EMIT changed();
}

bool DeskTools::activityPrivate(const QString &activity) const
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.ActivityManager"_s, u"/ActivityManager/Features"_s,
                                                      u"org.kde.ActivityManager.Features"_s, u"GetValue"_s);
    msg.setArguments({featureKey + activity});
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return false;
    return reply.arguments().first().value<QDBusVariant>().variant().toBool();
}

void DeskTools::setActivityPrivate(const QString &activity, bool on)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.ActivityManager"_s, u"/ActivityManager/Features"_s,
                                                      u"org.kde.ActivityManager.Features"_s, u"SetValue"_s);
    msg.setArguments({featureKey + activity, QVariant::fromValue(QDBusVariant(on))});
    QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    Q_EMIT changed();
}
