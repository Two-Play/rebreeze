/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "placement.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QFile>
#include <QGuiApplication>
#include <QScreen>
#include <QStandardPaths>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
// centres the windows of this process when their size changes
const char16_t *kScript = uR"((function () {
const pid = %1;
function centre(w) {
    if (w.fullScreen || w.move || w.resize || w.deleted) return;
    const a = workspace.clientArea(KWin.PlacementArea, w), g = w.frameGeometry;
    const x = Math.round(a.x + (a.width - g.width) / 2), y = Math.round(a.y + (a.height - g.height) / 2);
    if (Math.abs(g.x - x) > 1 || Math.abs(g.y - y) > 1)
        w.frameGeometry = { x: x, y: y, width: g.width, height: g.height };
}
function watch(w) {
    if (w.pid !== pid || !w.normalWindow) return;
    centre(w);
    w.frameGeometryChanged.connect(function (old) {
        const g = w.frameGeometry;
        if (!old || Math.abs(old.width - g.width) > 1 || Math.abs(old.height - g.height) > 1) centre(w);
    });
    w.fullScreenChanged.connect(function () { if (!w.fullScreen) centre(w); });
}
workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
})();
)";
}

Placement::Placement(QObject *parent)
    : QObject(parent)
{
    connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, &Placement::stopScript);
}

Placement::~Placement()
{
    stopScript();
}

QSize Placement::fit(QWindow *window, int width, int height, qreal part) const
{
    QScreen *screen = window && window->screen() ? window->screen() : QGuiApplication::primaryScreen();
    if (!screen) return {width, height};
    const QSize room = screen->availableGeometry().size() * part;
    return {qMin(width, room.width()), qMin(height, room.height())};
}

void Placement::centre(QWindow *window)
{
    if (!window) return;
    if (QGuiApplication::platformName() == u"wayland"_s) {
        startScript();
        return;
    }
    if (QScreen *screen = window->screen()) {
        const QRect a = screen->availableGeometry();
        window->setPosition(a.x() + (a.width() - window->width()) / 2, a.y() + (a.height() - window->height()) / 2);
    }
}

void Placement::startScript()
{
    if (!m_scriptName.isEmpty()) return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;
    m_scriptName = u"rebreeze-quicklook-%1"_s.arg(QCoreApplication::applicationPid());
    const QString path = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u'/' + m_scriptName + u".js"_s;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(QString::fromUtf16(kScript).arg(QCoreApplication::applicationPid()).toUtf8());
    f.close();
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s, bus);
    scripting.call(u"unloadScript"_s, m_scriptName);
    const QDBusReply<int> id = scripting.call(u"loadScript"_s, path, m_scriptName);
    if (id.isValid() && id.value() >= 0) {
        QDBusInterface script(u"org.kde.KWin"_s, u"/Scripting/Script%1"_s.arg(id.value()), u"org.kde.kwin.Script"_s, bus);
        script.call(u"run"_s);
    }
    QFile::remove(path);
}

void Placement::stopScript()
{
    if (m_scriptName.isEmpty()) return;
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
    scripting.call(u"unloadScript"_s, m_scriptName);
    m_scriptName.clear();
}
