/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appsweb.h"
#include "registry.h"

#include <KConfigGroup>
#include <KDesktopFile>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMap>
#include <QSet>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStringConverter>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsWeb)

AppsWeb::AppsWeb(QObject *parent)
    : QObject(parent)
{
}

QString AppsWeb::userFolder() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/kf6/searchproviders"_s;
}

QVariantList AppsWeb::providers() const
{
    // the first folder that has a provider decides (the user's comes first)
    QMap<QString, QString> files;
    QSet<QString> system;
    const QString own = userFolder();
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"kf6/searchproviders"_s, QStandardPaths::LocateDirectory)) {
        const bool isOwn = QDir(base).absolutePath() == QDir(own).absolutePath();
        for (const QFileInfo &fi : QDir(base).entryInfoList({u"*.desktop"_s}, QDir::Files)) {
            const QString id = fi.completeBaseName();
            if (!isOwn) system.insert(id);
            if (!files.contains(id)) files.insert(id, fi.absoluteFilePath());
        }
    }
    QVariantList out;
    for (auto it = files.cbegin(); it != files.cend(); ++it) {
        KDesktopFile file(it.value());
        const KConfigGroup g = file.desktopGroup();
        if (g.readEntry("Hidden", false)) continue;
        out << QVariantMap{{u"id"_s, it.key()},
                           {u"name"_s, file.readName()},
                           {u"keys"_s, g.readEntry("Keys", QStringList())},
                           {u"query"_s, g.readEntry("Query")},
                           {u"charset"_s, g.readEntry("Charset")},
                           {u"system"_s, system.contains(it.key())},
                           {u"own"_s, it.value().startsWith(own + u'/')}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QString AppsWeb::save(const QString &id, const QString &name, const QStringList &keys, const QString &query, const QString &charset)
{
    // an id becomes a file name: never a path
    if (id.contains(u'/') || id.startsWith(u'.')) return {};
    QString newId = id;
    if (newId.isEmpty()) {
        // a file name from the first key, unique among the providers
        QString base = (keys.isEmpty() ? name : keys.first()).toLower();
        base.replace(QRegularExpression(u"[^a-z0-9_-]+"_s), u"_"_s);
        if (base.isEmpty()) base = u"search"_s;
        newId = base;
        for (int i = 2; !QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"kf6/searchproviders/"_s + newId + u".desktop"_s).isEmpty(); ++i) {
            newId = base + QString::number(i);
        }
    }
    QDir().mkpath(userFolder());
    const QString path = userFolder() + u'/' + newId + u".desktop"_s;
    KDesktopFile file(path);
    KConfigGroup g = file.desktopGroup();
    g.writeEntry("Type", u"Service"_s);
    g.writeEntry("Name", name);
    // a changed system provider: translated names of the system copy must
    // not cover the new one
    for (const QString &k : g.keyList()) {
        if (k.startsWith(u"Name["_s)) g.deleteEntry(k);
    }
    g.writeEntry("Keys", keys);
    g.writeEntry("Query", query);
    g.writeEntry("Charset", charset);
    g.writeEntry("Hidden", false);
    file.sync();
    notify();
    return newId;
}

void AppsWeb::remove(const QString &id)
{
    if (id.isEmpty() || id.contains(u'/') || id.startsWith(u'.')) return;
    const QString path = userFolder() + u'/' + id + u".desktop"_s;
    QFile::remove(path);
    // one of the system stays hidden by a small copy of the user
    if (!QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"kf6/searchproviders/"_s + id + u".desktop"_s).isEmpty()) {
        QDir().mkpath(userFolder());
        KDesktopFile file(path);
        KConfigGroup g = file.desktopGroup();
        g.writeEntry("Type", u"Service"_s);
        g.writeEntry("Hidden", true);
        file.sync();
    }
    notify();
}

QString AppsWeb::keyUsedBy(const QString &key, const QString &exceptId) const
{
    for (const QVariant &v : providers()) {
        const QVariantMap p = v.toMap();
        if (p.value(u"id"_s).toString() == exceptId) continue;
        if (p.value(u"keys"_s).toStringList().contains(key.trimmed())) return p.value(u"name"_s).toString();
    }
    return {};
}

QStringList AppsWeb::charsets() const
{
    QStringList out;
    for (const QString &c : QStringConverter::availableCodecs()) out << c;
    out.removeDuplicates();
    out.sort(Qt::CaseInsensitive);
    return out;
}

void AppsWeb::notify()
{
    QDBusConnection::sessionBus().send(QDBusMessage::createSignal(u"/"_s, u"org.kde.KUriFilterPlugin"_s, u"configure"_s));
    ++m_revision;
    Q_EMIT changed();
}
