/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "catalog.h"

#include <KConfigGroup>
#include <KDesktopFile>
#include <KPluginMetaData>

#include <QDir>
#include <QJsonArray>
#include <QJsonObject>
#include <QLocale>
#include <QStandardPaths>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
// Modules that this app replaces or that make no sense on a desktop
const QStringList hiddenModules = {u"kcm_landingpage"_s};

QString jsonText(const QJsonObject &obj, const QString &key)
{
    // localized variant first (key[de_DE], key[de]), then the plain key
    const QString lang = QLocale().name();
    for (const QString &k : {key + u'[' + lang + u']', key + u'[' + lang.section(u'_', 0, 0) + u']', key}) {
        const QJsonValue v = obj.value(k);
        if (v.isString()) {
            return v.toString();
        }
        if (v.isArray()) {
            QStringList parts;
            for (const QJsonValue &p : v.toArray()) {
                parts << p.toString();
            }
            return parts.join(u' ');
        }
    }
    return {};
}
}

Catalog::Catalog(QObject *parent)
    : QObject(parent)
{
    readCategories();
    readModules();
}

void Catalog::readCategories()
{
    // user files (~/.local/share) come first and win
    const QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"systemsettings/categories"_s, QStandardPaths::LocateDirectory);
    for (const QString &dir : dirs) {
        const QStringList files = QDir(dir).entryList({u"*.desktop"_s}, QDir::Files);
        for (const QString &file : files) {
            KDesktopFile desktop(dir + u'/' + file);
            const KConfigGroup g = desktop.desktopGroup();
            Category c;
            c.id = g.readEntry("X-KDE-System-Settings-Category");
            if (c.id.isEmpty() || m_categories.contains(c.id)) {
                continue;
            }
            c.name = desktop.readName();
            c.icon = desktop.readIcon();
            c.parent = g.readEntry("X-KDE-System-Settings-Parent-Category");
            c.weight = g.readEntry("X-KDE-Weight", 100);
            m_categories.insert(c.id, c);
        }
    }
}

void Catalog::readModules()
{
    const struct {
        QString dir;
        bool qml;
    } sources[] = {{u"plasma/kcms/systemsettings"_s, true}, {u"plasma/kcms/systemsettings_qwidgets"_s, false}};

    for (const auto &src : sources) {
        const QList<KPluginMetaData> plugins = KPluginMetaData::findPlugins(src.dir);
        for (const KPluginMetaData &md : plugins) {
            if (hiddenModules.contains(md.pluginId())) {
                continue;
            }
            const QStringList formFactors = md.formFactors();
            if (!formFactors.isEmpty() && !formFactors.contains(u"desktop"_s)) {
                continue;
            }
            const QJsonObject raw = md.rawData();
            Module m;
            m.id = md.pluginId();
            m.name = md.name();
            m.description = md.description();
            m.icon = md.iconName();
            m.qml = src.qml;
            m.category = raw.value(u"X-KDE-System-Settings-Parent-Category"_s).toString();
            m.weight = raw.value(u"X-KDE-Weight"_s).toVariant().toInt();
            m.keywords = jsonText(raw, u"X-KDE-Keywords"_s) + u' ' + jsonText(raw.value(u"KPlugin"_s).toObject(), u"X-KDE-Keywords"_s);
            if (m.category.isEmpty() || !m_categories.contains(m.category)) {
                continue;
            }
            m_modules << m;
        }
    }
    std::sort(m_modules.begin(), m_modules.end(), [](const Module &a, const Module &b) {
        return a.weight != b.weight ? a.weight < b.weight : a.name.localeAwareCompare(b.name) < 0;
    });
}

QString Catalog::topOf(const QString &category) const
{
    QString id = category;
    for (int i = 0; i < 8; ++i) {
        const auto it = m_categories.constFind(id);
        if (it == m_categories.cend() || it->parent.isEmpty()) {
            return id;
        }
        id = it->parent;
    }
    return id;
}

QVariantMap Catalog::toMap(const Module &m)
{
    return {{u"id"_s, m.id}, {u"name"_s, m.name}, {u"description"_s, m.description}, {u"icon"_s, m.icon}, {u"qml"_s, m.qml}};
}

QVariantList Catalog::categories() const
{
    QList<Category> tops;
    for (const Category &c : m_categories) {
        if (!c.parent.isEmpty() || c.id == u"rootcategory") {
            continue;
        }
        // only categories that actually contain modules
        const bool used = std::any_of(m_modules.cbegin(), m_modules.cend(), [&](const Module &m) {
            return topOf(m.category) == c.id;
        });
        if (used) {
            tops << c;
        }
    }
    std::sort(tops.begin(), tops.end(), [](const Category &a, const Category &b) {
        return a.weight < b.weight;
    });
    QVariantList out;
    for (const Category &c : tops) {
        out << QVariantMap{{u"id"_s, c.id}, {u"name"_s, c.name}, {u"icon"_s, c.icon}};
    }
    return out;
}

QVariantList Catalog::sections(const QString &category) const
{
    // section "" = modules directly in the top-level category
    QList<Category> subs;
    subs << Category{category, QString(), QString(), QString(), -1};
    for (const Category &c : m_categories) {
        if (c.id != category && topOf(c.id) == category) {
            subs << c;
        }
    }
    std::sort(subs.begin(), subs.end(), [](const Category &a, const Category &b) {
        return a.weight < b.weight;
    });

    QVariantList out;
    for (const Category &sub : subs) {
        QVariantList modules;
        for (const Module &m : m_modules) {
            if (m.category == sub.id) {
                modules << toMap(m);
            }
        }
        if (!modules.isEmpty()) {
            out << QVariantMap{{u"id"_s, sub.id}, {u"name"_s, sub.name}, {u"modules"_s, modules}};
        }
    }
    return out;
}

QVariantMap Catalog::module(const QString &id) const
{
    for (const Module &m : m_modules) {
        if (m.id == id) {
            QVariantMap map = toMap(m);
            map.insert(u"category"_s, topOf(m.category));
            return map;
        }
    }
    return {};
}

QVariantMap Catalog::category(const QString &id) const
{
    const auto it = m_categories.constFind(id);
    if (it == m_categories.cend()) {
        return {};
    }
    return {{u"id"_s, it->id}, {u"name"_s, it->name}, {u"icon"_s, it->icon}};
}

QVariantList Catalog::search(const QString &text) const
{
    const QStringList words = text.simplified().split(u' ', Qt::SkipEmptyParts);
    if (words.isEmpty()) {
        return {};
    }
    // name matches first, then description/keyword matches
    QVariantList byName, byOther;
    for (const Module &m : m_modules) {
        const QString all = m.name + u' ' + m.description + u' ' + m.keywords;
        const bool hit = std::all_of(words.cbegin(), words.cend(), [&](const QString &w) {
            return all.contains(w, Qt::CaseInsensitive);
        });
        if (!hit) {
            continue;
        }
        QVariantMap map = toMap(m);
        map.insert(u"category"_s, topOf(m.category));
        (m.name.contains(words.first(), Qt::CaseInsensitive) ? byName : byOther) << map;
    }
    return byName + byOther;
}

QStringList Catalog::allModules() const
{
    QStringList out;
    for (const Module &m : m_modules) {
        out << m.id;
    }
    return out;
}
