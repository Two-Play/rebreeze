/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "lookfx.h"
#include "registry.h"

#include <KAboutData>
#include <KPluginMetaData>
#include <QCollator>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonObject>
#include <QStandardPaths>
#include <QXmlStreamReader>

using namespace Qt::Literals::StringLiterals;

REBREEZE_SINGLETON(LookFx)

LookFx::LookFx(QObject *parent)
    : QObject(parent)
{
}

namespace
{
// the folders of the script effects, the user's first (it wins)
QStringList scriptDirs()
{
    return QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"kwin/effects"_s, QStandardPaths::LocateDirectory);
}

QString scriptDir(const QString &id)
{
    for (const QString &dir : scriptDirs()) {
        if (QFile::exists(dir + u'/' + id + u"/metadata.json"_s)) {
            return dir + u'/' + id;
        }
    }
    return {};
}

QVariantMap describe(const KPluginMetaData &md, const QString &kind)
{
    const QJsonObject raw = md.rawData();
    // built-in effects and plugins keep their flags in "org.kde.kwin.effect",
    // script packages in X-KWin-* keys
    const QJsonObject kwin = raw.value(u"org.kde.kwin.effect"_s).toObject();
    QString exclusive = kwin.value(u"exclusiveGroup"_s).toString();
    if (exclusive.isEmpty()) {
        exclusive = raw.value(u"X-KWin-Exclusive-Category"_s).toString();
    }
    const bool internal = kwin.value(u"internal"_s).toBool() || raw.value(u"X-KWin-Internal"_s).toVariant().toBool();
    QStringList authors;
    for (const KAboutPerson &p : md.authors()) {
        authors << p.name();
    }
    return {
        {u"id"_s, md.pluginId()},
        {u"name"_s, md.name()},
        {u"description"_s, md.description()},
        {u"category"_s, md.category()},
        {u"exclusive"_s, exclusive},
        {u"enabledByDefault"_s, md.isEnabledByDefault()},
        {u"byMethod"_s, kwin.value(u"enabledByDefaultMethod"_s).toBool()},
        {u"internal"_s, internal},
        {u"configurable"_s, !raw.value(u"X-KDE-ConfigModule"_s).toString().isEmpty()},
        {u"icon"_s, md.iconName()},
        {u"kind"_s, kind},
        {u"authors"_s, authors.join(u", "_s)},
        {u"license"_s, md.license()},
        {u"website"_s, md.website()},
    };
}
}

QVariantList LookFx::effects() const
{
    QVariantList out;
    QSet<QString> seen;
    auto add = [&](const KPluginMetaData &md, const QString &kind, bool user) {
        if (!md.isValid() || md.pluginId().isEmpty() || seen.contains(md.pluginId())) {
            return;
        }
        seen.insert(md.pluginId());
        QVariantMap m = describe(md, kind);
        m[u"userInstalled"_s] = user;
        out << m;
    };
    // built-in effects: their metadata lies next to KWin's data
    const QString builtin = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"kwin/builtin-effects"_s, QStandardPaths::LocateDirectory);
    for (const QFileInfo &fi : QDir(builtin).entryInfoList({u"*.json"_s}, QDir::Files)) {
        KPluginMetaData md = KPluginMetaData::fromJsonFile(fi.absoluteFilePath());
        // these files carry no id: it is the file name
        QJsonObject raw = md.rawData();
        QJsonObject kp = raw.value(u"KPlugin"_s).toObject();
        if (kp.value(u"Id"_s).toString().isEmpty()) {
            kp[u"Id"_s] = fi.completeBaseName();
            raw[u"KPlugin"_s] = kp;
            md = KPluginMetaData(raw, fi.absoluteFilePath());
        }
        add(md, u"builtin"_s, false);
    }
    // script effects (packages), the user's own first
    const QString userDir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/kwin/effects"_s;
    for (const QString &dir : scriptDirs()) {
        for (const QString &sub : QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            add(KPluginMetaData::fromJsonFile(dir + u'/' + sub + u"/metadata.json"_s), u"script"_s, dir == userDir);
        }
    }
    // binary plugins (third-party effects)
    for (const KPluginMetaData &md : KPluginMetaData::findPlugins(u"kwin/effects/plugins"_s)) {
        add(md, u"plugin"_s, false);
    }
    QCollator collator;
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(out.begin(), out.end(), [&](const QVariant &a, const QVariant &b) {
        return collator.compare(a.toMap().value(u"name"_s).toString(), b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

QVariantList LookFx::scriptOptions(const QString &id) const
{
    const QString dir = scriptDir(id);
    QFile file(dir + u"/contents/config/main.xml"_s);
    if (dir.isEmpty() || !file.open(QIODevice::ReadOnly)) {
        return {};
    }
    // a small KConfigXT reader (QtXml is not linked): entries with their
    // type, default, limits, label and choices
    QVariantList out;
    QXmlStreamReader xml(&file);
    QVariantMap entry;
    QVariantList choices;
    QString choiceName;
    bool inChoice = false;
    while (!xml.atEnd()) {
        xml.readNext();
        const QString tag = xml.name().toString();
        if (xml.isStartElement()) {
            if (tag == u"entry"_s) {
                const QString key = xml.attributes().value(u"key"_s).toString();
                entry = {{u"key"_s, key.isEmpty() ? xml.attributes().value(u"name"_s).toString() : key},
                         {u"type"_s, xml.attributes().value(u"type"_s).toString()}};
                choices.clear();
            } else if (tag == u"choice"_s) {
                inChoice = true;
                choiceName = xml.attributes().value(u"name"_s).toString();
                // KConfigXT writes an enum as the name of the choice
                choices << QVariantMap{{u"value"_s, choiceName}, {u"text"_s, choiceName}};
            } else if (tag == u"label"_s && inChoice && !choices.isEmpty()) {
                QVariantMap c = choices.last().toMap();
                c[u"text"_s] = xml.readElementText();
                choices.last() = c;
            } else if (!entry.isEmpty() && (tag == u"default"_s || tag == u"min"_s || tag == u"max"_s || tag == u"label"_s)) {
                entry[tag == u"default"_s ? u"def"_s : tag] = xml.readElementText();
            }
        } else if (xml.isEndElement()) {
            if (tag == u"choice"_s) {
                inChoice = false;
            } else if (tag == u"entry"_s && !entry.isEmpty()) {
                entry[u"choices"_s] = choices;
                for (const char *k : {"def", "min", "max", "label"}) {
                    if (!entry.contains(QString::fromLatin1(k))) {
                        entry[QString::fromLatin1(k)] = QString();
                    }
                }
                out << entry;
                entry.clear();
            }
        }
    }
    return out;
}

bool LookFx::removeUserEffect(const QString &id)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/kwin/effects/"_s + id;
    if (id.isEmpty() || id.contains(u'/') || !QFile::exists(dir + u"/metadata.json"_s)) {
        return false;
    }
    return QFile::moveToTrash(dir);
}
