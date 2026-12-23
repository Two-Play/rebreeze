/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "icons.h"

#include <QCoreApplication>
#include <QEvent>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QQmlEngine>

#include <cmath>

namespace
{
void registerTypes()
{
    qmlRegisterSingletonType<Icons>("ReBreeze.Ui.Native", 1, 0, "Icons", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(Icons::self(), QQmlEngine::CppOwnership);
        return Icons::self();
    });
}
}
Q_COREAPP_STARTUP_FUNCTION(registerTypes)

Icons *Icons::self()
{
    static Icons *icons = new Icons(QCoreApplication::instance());
    return icons;
}

Icons::Icons(QObject *parent)
    : QObject(parent)
    , m_theme(QIcon::themeName())
{
    // a new colour scheme often comes with another symbol theme
    // (the signal is deprecated, but the only one that fires for a scheme set in this process)
    QT_IGNORE_DEPRECATIONS(connect(qGuiApp, &QGuiApplication::paletteChanged, this, &Icons::themeMayHaveChanged);)
}

void Icons::themeMayHaveChanged()
{
    if (QIcon::themeName() == m_theme) return;
    m_theme = QIcon::themeName();
    m_monochrome.clear();
    Q_EMIT changed();
}

QString Icons::symbolic(const QString &name)
{
    if (name.isEmpty() || name.endsWith(QStringLiteral("-symbolic"))) return name;
    // the theme's own symbol first, so all icons of a list are of one kind
    const QString twin = name + QStringLiteral("-symbolic");
    if (QIcon::hasThemeIcon(twin) && monochrome(twin)) return twin;
    return name;
}

bool Icons::monochrome(const QString &name)
{
    if (name.isEmpty() || name.contains(u'/') || name.contains(u':')) return name.isEmpty();
    // the cache belongs to one theme
    themeMayHaveChanged();
    auto it = m_monochrome.constFind(name);
    if (it != m_monochrome.constEnd()) return *it;

    const QIcon icon = QIcon::fromTheme(name);
    bool mono = true;
    if (!icon.isNull()) {
        const QImage img = icon.pixmap(32, 32).toImage().convertToFormat(QImage::Format_ARGB32);
        // all clearly visible pixels have (nearly) the same colour
        double r = 0, g = 0, b = 0;
        int n = 0;
        for (int y = 0; y < img.height(); ++y) {
            for (int x = 0; x < img.width(); ++x) {
                const QRgb p = img.pixel(x, y);
                if (qAlpha(p) < 160) continue;
                r += qRed(p);
                g += qGreen(p);
                b += qBlue(p);
                ++n;
            }
        }
        if (n > 0) {
            r /= n; g /= n; b /= n;
            int off = 0;
            for (int y = 0; y < img.height(); ++y) {
                for (int x = 0; x < img.width(); ++x) {
                    const QRgb p = img.pixel(x, y);
                    if (qAlpha(p) < 160) continue;
                    if (std::abs(qRed(p) - r) + std::abs(qGreen(p) - g) + std::abs(qBlue(p) - b) > 60) ++off;
                }
            }
            // a few stray pixels (antialiasing, a tiny accent) are fine; but
            // not on a filled area: a coloured tile with a small white glyph
            // tinted as a symbol became a plain white square
            mono = off <= n / 12 && !(off > 0 && n > img.width() * img.height() / 2);
        }
    }
    m_monochrome.insert(name, mono);
    return mono;
}
