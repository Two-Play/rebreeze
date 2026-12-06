/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"

#include <KConfigGroup>
#include <KWindowEffects>

#include <QCoreApplication>
#include <QPlatformSurfaceEvent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QTimer>

using namespace Qt::StringLiterals;

namespace
{
const char *kGroup = "Glass";

void registerTypes()
{
    // see-through windows need an alpha channel, also inside KWin's frame;
    // only possible before the first window
    QQuickWindow::setDefaultAlphaBuffer(true);
    qmlRegisterSingletonType<Glass>("ReBreeze.Ui.Native", 1, 0, "Glass", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(Glass::self(), QQmlEngine::CppOwnership);
        return Glass::self();
    });
    qmlRegisterType<WindowGlass>("ReBreeze.Ui.Native", 1, 0, "WindowGlass");
}
}
// every app that has ReBreeze.Ui gets the types, no call needed
Q_COREAPP_STARTUP_FUNCTION(registerTypes)

Glass *Glass::self()
{
    static Glass *glass = new Glass(QCoreApplication::instance());
    return glass;
}

Glass::Glass(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreezerc"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    // switched in another ReBreeze app: follow at once
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
        if (group.name() == QLatin1String(kGroup)) Q_EMIT changed();
    });
}

bool Glass::transparency() const
{
    return m_config->group(QLatin1String(kGroup)).readEntry("Transparency", true);
}

void Glass::setTransparency(bool on)
{
    if (on == transparency()) return;
    // Notify: the other ReBreeze apps hear it through their watcher
    m_config->group(QLatin1String(kGroup)).writeEntry("Transparency", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

bool Glass::blur() const
{
    return m_config->group(QLatin1String(kGroup)).readEntry("Blur", true);
}

void Glass::setBlur(bool on)
{
    if (on == blur()) return;
    m_config->group(QLatin1String(kGroup)).writeEntry("Blur", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

void Glass::setEnabled(bool on)
{
    if (on == enabled()) return;
    KConfigGroup group = m_config->group(QLatin1String(kGroup));
    group.writeEntry("Transparency", on, KConfig::Notify);
    group.writeEntry("Blur", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

bool Glass::available() const
{
    return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
}

void Glass::use()
{
    if (m_used) return;
    m_used = true;
    Q_EMIT changed();
}

// ---- one window ----------------------------------------------------------

WindowGlass::WindowGlass(QObject *parent)
    : QObject(parent)
{
    Glass::self()->use();
    connect(Glass::self(), &Glass::changed, this, &WindowGlass::apply);
}

WindowGlass::~WindowGlass()
{
    if (m_window) m_window->removeEventFilter(this);
}

void WindowGlass::setWindow(QWindow *window)
{
    if (window == m_window) return;
    if (m_window) m_window->removeEventFilter(this);
    m_window = window;
    // a new surface (shown again, another frame) has to ask KWin again
    if (m_window) m_window->installEventFilter(this);
    apply();
    Q_EMIT windowChanged();
}

void WindowGlass::setEnabled(bool on)
{
    if (on == m_enabled) return;
    m_enabled = on;
    apply();
    Q_EMIT enabledChanged();
}

void WindowGlass::apply()
{
    if (!m_window) return;
    KWindowEffects::enableBlurBehind(m_window, m_enabled && Glass::self()->blurActive());
}

bool WindowGlass::eventFilter(QObject *watched, QEvent *event)
{
    const bool surface = event->type() == QEvent::PlatformSurface
        && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() == QPlatformSurfaceEvent::SurfaceCreated;
    if (watched == m_window && (surface || event->type() == QEvent::Show)) {
        QTimer::singleShot(0, this, &WindowGlass::apply);
    }
    return QObject::eventFilter(watched, event);
}
