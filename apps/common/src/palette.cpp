/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "palette.h"

#include <KConfigGroup>

#include <QCoreApplication>
#include <QGuiApplication>
#include <QQmlEngine>
#include <QStandardPaths>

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

// the scheme this application runs with (KColorSchemeManager keeps the name
// in the app's own config), else the system's: kdeglobals
static KSharedConfig::Ptr activeScheme(const KSharedConfig::Ptr &fallback)
{
    QString name = KSharedConfig::openConfig()->group(u"UiSettings"_s).readEntry("ColorScheme");
    name.remove(u' ');
    if (name.isEmpty() || name == u"Default"_s || name.contains(u'/')) return fallback;
    const QString file = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"color-schemes/"_s + name + u".colors"_s);
    return file.isEmpty() ? fallback : KSharedConfig::openConfig(file, KConfig::SimpleConfig);
}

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
    // an own scheme of this application (KColorSchemeManager)
    // (the signal is deprecated, but the only one that fires for a scheme set in this process)
    QT_IGNORE_DEPRECATIONS(connect(qGuiApp, &QGuiApplication::paletteChanged, this, [this] {
        const QColor before = m_accent;
        read();
        if (m_accent != before) Q_EMIT changed();
    });)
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
    const QList<int> rgb = activeScheme(m_config)->group(u"Colors:View"_s).readEntry("DecorationFocus", QList<int>{});
    m_accent = rgb.size() >= 3 ? QColor(rgb[0], rgb[1], rgb[2]) : QColor();
}
