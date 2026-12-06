/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "palette.h"

#include <KConfigGroup>

#include <QCoreApplication>
#include <QQmlEngine>

using namespace Qt::StringLiterals;

namespace
{
void registerTypes()
{
    qmlRegisterSingletonType<Palette>("ReBreeze.Ui.Native", 1, 0, "Palette", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(Palette::self(), QQmlEngine::CppOwnership);
        return Palette::self();
    });
}
}
Q_COREAPP_STARTUP_FUNCTION(registerTypes)

Palette *Palette::self()
{
    static Palette *palette = new Palette(QCoreApplication::instance());
    return palette;
}

Palette::Palette(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"kdeglobals"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    read();
    // a new colour scheme or accent: plasma-apply-colorscheme notifies
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
        if (group.name().startsWith(u"Colors:"_s) || group.name() == u"General"_s) {
            const QColor before = m_accent;
            read();
            if (m_accent != before) {
                Q_EMIT changed();
            }
        }
    });
}

void Palette::read()
{
    const QList<int> rgb = m_config->group(u"Colors:View"_s).readEntry("DecorationFocus", QList<int>{});
    m_accent = rgb.size() >= 3 ? QColor(rgb[0], rgb[1], rgb[2]) : QColor();
}
