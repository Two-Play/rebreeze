/*
    Catalog of the KDE settings modules (KCMs) and their categories,
    the same source System Settings uses: category .desktop files in
    systemsettings/categories and the plugin metadata of the modules.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QObject>
#include <QVariantList>

class Catalog : public QObject
{
    Q_OBJECT
public:
    explicit Catalog(QObject *parent = nullptr);

    // Top-level categories, sorted: [{id, name, icon}]
    Q_INVOKABLE QVariantList categories() const;
    // Modules of a top-level category, grouped by subcategory:
    // [{id, name, modules: [{id, name, description, icon, qml}]}]
    Q_INVOKABLE QVariantList sections(const QString &category) const;
    // One module: {id, name, description, icon, qml, category}
    Q_INVOKABLE QVariantMap module(const QString &id) const;
    Q_INVOKABLE QVariantMap category(const QString &id) const;
    // Full-text search over name, description and keywords
    Q_INVOKABLE QVariantList search(const QString &text) const;
    // ids of all modules
    Q_INVOKABLE QStringList allModules() const;

private:
    struct Category {
        QString id, name, icon, parent;
        int weight = 0;
    };
    struct Module {
        QString id, name, description, icon, category, keywords;
        int weight = 0;
        bool qml = true;
    };
    QString topOf(const QString &category) const;
    static QVariantMap toMap(const Module &m);
    void readCategories();
    void readModules();

    QHash<QString, Category> m_categories;
    QList<Module> m_modules;
};
