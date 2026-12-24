/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "watcher.h"

#include "async.h"

#include <KConfigGroup>
#include <KFormat>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QProcess>
#include <QProcessEnvironment>

#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.freedesktop.Notifications"_s;
const QString kPath = u"/org/freedesktop/Notifications"_s;
// below the limit by this much before it warns again (no back and forth)
constexpr double kHysteresis = 5.0;
}

Watcher::Watcher(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kService, u"ActionInvoked"_s, this, SLOT(actionInvoked(uint, QString)));
    bus.connect(kService, kPath, kService, u"ActivationToken"_s, this, SLOT(activationToken(uint, QString)));
    bus.connect(kService, kPath, kService, u"NotificationClosed"_s, this, SLOT(notificationClosed(uint, uint)));
    connect(&m_timer, &QTimer::timeout, this, &Watcher::check);
    m_timer.start(3000);
    check();
}

void Watcher::check()
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(u"rebreeze-taskmanagerrc"_s);
    config->reparseConfiguration();
    const KConfigGroup g = config->group(u"General"_s);
    if (!g.readEntry("WarnEnabled", true)) {
        closeNotification();
        m_warned = false;
        // both warnings switched off in the task manager: nothing to watch
        if (!g.readEntry("LaunchWatchEnabled", true)) QCoreApplication::quit();
        return;
    }
    const double limit = std::clamp(g.readEntry("WarnThreshold", 90), 50, 99);
    const MemInfo mem = readMemInfo();
    const double percent = mem.percent();
    if (percent >= limit && !m_warned) {
        m_warned = true;
        notify(percent, mem);
    } else if (m_warned && percent < limit - kHysteresis) {
        m_warned = false;
        closeNotification();
    }
}

QString Watcher::biggestApps()
{
    // own processes, grouped by app (or by program)
    QHash<QString, qint64> sizes;
    const uint uid = getuid();
    for (const Proc &p : m_scanner.scan()) {
        if (p.uid != uid) continue;
        sizes[p.appId.isEmpty() ? p.name : m_apps.lookup(p.appId, p.name).name] += p.memory;
    }
    QList<QPair<qint64, QString>> list;
    for (auto it = sizes.cbegin(); it != sizes.cend(); ++it) list << qMakePair(it.value(), it.key());
    std::sort(list.begin(), list.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QStringList out;
    const KFormat format;
    for (int i = 0; i < std::min<int>(3, list.size()); ++i) {
        out << i18nc("app name and its memory", "%1 (%2)", list.at(i).second.toHtmlEscaped(),
                     format.formatByteSize(double(list.at(i).first), 1, KFormat::JEDECBinaryDialect));
    }
    return out.join(u", "_s);
}

void Watcher::notify(double percent, const MemInfo &mem)
{
    const KFormat format;
    QString body = i18n("%1 of %2 in use. Close apps you do not need, or the computer may become slow.",
                        format.formatByteSize(double(mem.used()), 1, KFormat::JEDECBinaryDialect),
                        format.formatByteSize(double(mem.total), 1, KFormat::JEDECBinaryDialect));
    const QString apps = biggestApps();
    if (!apps.isEmpty()) body += u"\n"_s + i18n("Biggest: %1", apps);

    QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, kService, u"Notify"_s);
    const QVariantMap hints = {
        {u"urgency"_s, QVariant::fromValue<uchar>(2)}, // critical: stays until closed
        {u"desktop-entry"_s, u"org.kde.rebreeze.taskmanager"_s},
        {u"category"_s, u"device"_s},
    };
    msg << i18n("Task Manager") << m_notification << u"dialog-warning"_s
        << i18n("Memory almost full (%1 %)", qRound(percent)) << body
        << QStringList{u"default"_s, i18n("Open Task Manager"), u"open"_s, i18n("Open Task Manager")} << hints << -1;
    // the id arrives later; one call at a time, so a second warning cannot
    // leave the first notification behind
    if (m_notifyPending) return;
    m_notifyPending = true;
    Async::call(
        this, QDBusConnection::sessionBus(), msg,
        [this](const Async::Reply &reply) {
            m_notifyPending = false;
            if (reply.ok && !reply.arguments.isEmpty()) m_notification = reply.arguments.first().toUInt();
            // the memory went down again while the call was on its way
            if (!m_warned) closeNotification();
        },
        5000);
}

void Watcher::closeNotification()
{
    if (m_notification == 0) return;
    QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, kService, u"CloseNotification"_s);
    msg << m_notification;
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
    m_notification = 0;
}

void Watcher::activationToken(uint id, const QString &token)
{
    if (id == m_notification) m_token = token;
}

void Watcher::actionInvoked(uint id, const QString &action)
{
    if (id != m_notification || (action != u"open"_s && action != u"default"_s)) return;
    QProcess p;
    p.setProgram(QCoreApplication::applicationFilePath());
    if (!m_token.isEmpty()) {
        // lets the task manager window take the focus
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        env.insert(u"XDG_ACTIVATION_TOKEN"_s, m_token);
        p.setProcessEnvironment(env);
    }
    p.startDetached();
    m_token.clear();
}

void Watcher::notificationClosed(uint id, uint)
{
    // closed by the user: no new warning until the memory was free again
    if (id == m_notification) m_notification = 0;
}
