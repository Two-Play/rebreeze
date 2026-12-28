/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "system.h"

#ifdef HAVE_COLORSCHEME
#include <KColorSchemeManager>
#include <KColorSchemeModel>
#endif
#include <KLocalizedString>

#include <QAbstractItemModel>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDesktopServices>
#include <QFile>
#include <QGuiApplication>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
const QString kNotifications = u"org.freedesktop.Notifications"_s;
const QString kNotificationsPath = u"/org/freedesktop/Notifications"_s;
}

System::System(bool background, QObject *parent)
    : QObject(parent)
    , m_background(background)
    , m_startsHidden(background)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"ActionInvoked"_s, this, SLOT(onActionInvoked(uint, QString)));
    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"NotificationClosed"_s, this, SLOT(onClosed(uint, uint)));
}

void System::setBackground(bool on)
{
    if (on == m_background) return;
    m_background = on;
    Q_EMIT backgroundChanged();
}

bool System::backgroundInstalled() const
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return QFile::exists(config + u"/systemd/user/rebreeze-calendar.service"_s);
}

// ---- reminders ----------------------------------------------------------------------

void System::remind(const QVariantMap &o)
{
    // the body may be read as markup by the server: titles and places come from files
    const QString summary = o.value(u"title"_s).toString();
    const QString body = o.value(u"text"_s).toString().toHtmlEscaped();
    const QVariantMap hints{{u"urgency"_s, QVariant::fromValue(uchar(1))}, {u"desktop-entry"_s, u"org.kde.rebreeze.calendar"_s}, {u"category"_s, u"x-kde.calendar.reminder"_s}};
    QDBusMessage msg = QDBusMessage::createMethodCall(kNotifications, kNotificationsPath, kNotifications, u"Notify"_s);
    msg << i18n("Calendar") << uint(0) << u"view-calendar"_s << summary << body << QStringList{u"default"_s, i18n("Open")} << hints << 0;
    // a running server or none: never start one (a bus without one, as in
    // the tests, would wait for Plasma to come up)
    msg.setAutoStartService(false);
    const QDBusReply<uint> reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 2000);
    const uint id = reply.isValid() ? reply.value() : 1000000 + ++m_fakeId;
    m_shown.insert(id, o.value(u"startDay"_s).toString());
}

void System::onActionInvoked(uint id, const QString &action)
{
    Q_UNUSED(action)
    const auto it = m_shown.constFind(id);
    if (it == m_shown.constEnd()) return;
    Q_EMIT openRequested(*it);
}

void System::onClosed(uint id, uint reason)
{
    Q_UNUSED(reason)
    // after the action, which comes first
    QTimer::singleShot(0, this, [this, id] { m_shown.remove(id); });
}

bool System::openLink(const QString &url)
{
    const QUrl u(url, QUrl::StrictMode);
    const QString scheme = u.scheme().toLower();
    if (!u.isValid() || (scheme != u"http" && scheme != u"https" && scheme != u"mailto")) return false;
    return QDesktopServices::openUrl(u);
}

// ---- theme ------------------------------------------------------------------------

bool System::canTheme() const
{
#ifdef HAVE_COLORSCHEME
    return true;
#else
    return false;
#endif
}

void System::applyTheme(const QString &theme)
{
#ifndef HAVE_COLORSCHEME
    Q_UNUSED(theme)
#else
    KColorSchemeManager *manager = KColorSchemeManager::instance();
    // ours only, never written to the system's settings
    manager->setAutosaveChanges(false);
    if (theme != u"light" && theme != u"dark") {
        manager->activateSchemeId(QString());
        return;
    }
    const QStringList wanted = theme == u"light" ? QStringList{u"ReBreezeEisblauLight"_s, u"BreezeLight"_s, u"BreezeClassic"_s}
                                                 : QStringList{u"ReBreezeEisblau"_s, u"BreezeDark"_s};
    const QAbstractItemModel *model = manager->model();
    QStringList ids;
    for (int i = 0; i < model->rowCount(); ++i) ids << model->index(i, 0).data(KColorSchemeModel::IdRole).toString();
    for (const QString &w : wanted) {
        if (ids.contains(w)) {
            manager->activateSchemeId(w);
            return;
        }
    }
#endif
}

// ---- windows ----------------------------------------------------------------------

void System::runKWinScript(const QString &code)
{
    // a short script for KWin: load, run, unload again
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QString name = u"rebreeze-calendar-%1-%2"_s.arg(QCoreApplication::applicationPid()).arg(++m_scriptCount);
    const QString path = dir + u'/' + name + u".js"_s;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(code.toUtf8());
    f.close();
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
    const QDBusReply<int> id = scripting.call(u"loadScript"_s, path, name);
    if (id.isValid() && id.value() >= 0) {
        QDBusInterface script(u"org.kde.KWin"_s, u"/Scripting/Script%1"_s.arg(id.value()), u"org.kde.kwin.Script"_s);
        script.call(u"run"_s);
    }
    QTimer::singleShot(1500, this, [name, path] {
        QDBusInterface s(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
        s.call(u"unloadScript"_s, name);
        QFile::remove(path);
    });
}

void System::activate(QWindow *window)
{
    if (!window) return;
    window->show();
    window->raise();
    window->requestActivate();
    if (QGuiApplication::platformName() == u"xcb"_s) return;
    // Wayland: KWin may refuse focus to an app that was not clicked
    QString title = window->title();
    title.replace(u'\\', u"\\\\"_s).replace(u'"', u"\\\""_s);
    runKWinScript(uR"((function () {
    for (const w of workspace.windowList()) {
        if (w.pid === %1 && w.caption === "%2") {
            w.minimized = false;
            workspace.activeWindow = w;
        }
    }
})();)"_s.arg(QCoreApplication::applicationPid())
                      .arg(title));
}

// ---- one instance -----------------------------------------------------------------

void Instance::activate(const QString &token, const QString &day, const QStringList &files)
{
    if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
    Q_EMIT activateRequested(day, files);
}

void Instance::background()
{
    Q_EMIT backgroundRequested();
}
