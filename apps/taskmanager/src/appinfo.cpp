/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appinfo.h"

#include <KService>

#include <QGuiApplication>
#include <QIcon>

using namespace Qt::StringLiterals;

void AppInfo::buildIndex()
{
    m_indexed = true;
    const KService::List all = KService::allServices();
    for (const KService::Ptr &s : all) {
        if (!s->isApplication() || s->noDisplay()) continue;
        const Entry e{s->name(), s->icon(), true};
        auto add = [&](const QString &k) {
            const QString key = k.toLower();
            if (!key.isEmpty() && !m_index.contains(key)) m_index.insert(key, e);
        };
        add(s->desktopEntryName());
        add(s->desktopEntryName().section(u'.', -1));
        add(s->property<QString>(u"StartupWMClass"_s));
        // program of Exec= (without flatpak/env wrappers)
        const QStringList exec = s->exec().split(u' ', Qt::SkipEmptyParts);
        for (const QString &part : exec) {
            if (part.contains(u'=') || part == u"env"_s || part.startsWith(u'%')) continue;
            add(part.section(u'/', -1));
            break;
        }
    }
}

const AppInfo::Entry &AppInfo::lookup(const QString &desktopId, const QString &program)
{
    auto it = m_apps.constFind(desktopId);
    if (it != m_apps.cend()) return *it;

    Entry e;
    KService::Ptr service = KService::serviceByDesktopName(desktopId);
    if (!service) service = KService::serviceByDesktopName(desktopId.toLower());
    if (!service) service = KService::serviceByStorageId(desktopId + u".desktop"_s);
    if (service) {
        e.name = service->name();
        e.icon = service->icon();
        e.known = true;
    }
    if (!e.known) {
        // the unit was named differently from the .desktop file
        if (!m_indexed) buildIndex();
        for (const QString &k : {desktopId.toLower(), desktopId.section(u'.', -1).toLower(), program.toLower()}) {
            auto found = m_index.constFind(k);
            if (!k.isEmpty() && found != m_index.cend()) {
                e = *found;
                break;
            }
        }
    }
    if (!e.known) {
        // "org.example.Some-App" → "Some App"
        QString n = desktopId.section(u'.', -1);
        n.replace(u'-', u' ').replace(u'_', u' ');
        if (!n.isEmpty()) n[0] = n[0].toUpper();
        e.name = n.isEmpty() ? desktopId : n;
        e.icon = programIcon(desktopId.section(u'.', -1).toLower());
    }
    return *m_apps.insert(desktopId, e);
}

QString AppInfo::programIcon(const QString &program)
{
    auto it = m_icons.constFind(program);
    if (it != m_icons.cend()) return *it;
    // QIcon needs a GUI application (not there in the RAM watcher)
    const bool gui = qobject_cast<QGuiApplication *>(QCoreApplication::instance()) != nullptr;
    const QString icon = gui && !program.isEmpty() && QIcon::hasThemeIcon(program) ? program : QString();
    return *m_icons.insert(program, icon);
}
