/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "notifier.h"
#include "store.h"
#include "testhooks.h"

#include <KConfig>
#include <KConfigGroup>
#include <KIO/CommandLauncherJob>
#include <KLocalizedString>
#include <KStatusNotifierItem>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QMenu>

using namespace Qt::StringLiterals;
using namespace std::chrono_literals;

const QString Notifier::service = u"org.kde.rebreeze.store.notifier"_s;

namespace
{
// seconds from an environment variable (for trying it out; test build
// only, testhooks.h), or the default
std::chrono::milliseconds seconds(const QString &value, std::chrono::seconds fallback)
{
    bool ok = false;
    const int s = value.toInt(&ok);
    return ok && s >= 0 ? std::chrono::seconds(s) : fallback;
}
}

Notifier::Notifier(QObject *parent)
    : QObject(parent)
    , m_store(new Store(this, false))
    , m_item(new KStatusNotifierItem(u"org.kde.rebreeze.store.notifier"_s, this))
{
    m_item->setCategory(KStatusNotifierItem::SystemServices);
    m_item->setStatus(KStatusNotifierItem::Passive);
    m_item->setIconByName(u"update-low"_s);
    m_item->setTitle(i18n("Updates"));
    m_item->setStandardActionsEnabled(false);

    auto *menu = new QMenu;
    menu->addAction(QIcon::fromTheme(u"view-refresh"_s), i18n("Check now"), this, &Notifier::check);
    menu->addAction(QIcon::fromTheme(u"plasmadiscover"_s), i18n("Open Store"), this, &Notifier::openStore);
    m_reboot = menu->addAction(QIcon::fromTheme(u"system-reboot"_s), i18n("Restart now"), m_store, &Store::restart);
    m_reboot->setVisible(false);
    m_item->setContextMenu(menu);
    connect(m_item, &KStatusNotifierItem::activateRequested, this, &Notifier::openStore);

    connect(m_store, &Store::updatesChanged, this, &Notifier::show);
    // an automatic update ended, or a restart became due
    connect(m_store, &Store::updateResultsChanged, this, &Notifier::show);
    connect(m_store, &Store::restartPendingChanged, this, &Notifier::show);
    connect(m_store, &Store::restartChanged, this, &Notifier::show);
    connect(m_store, &Store::jobsChanged, this, [this] {
        if (m_automatic && m_store->jobs().isEmpty()) {
            m_automatic = false;
            show();
        }
    });

    // every few minutes: is the regular check due (the time of day and how
    // often come from the settings)? Not right at login, when everything
    // else starts too
    m_timer.setInterval(seconds(TEST_ENV("REBREEZE_STORE_NOTIFIER_INTERVAL"), 15min));
    connect(&m_timer, &QTimer::timeout, this, &Notifier::tick);
    m_timer.setSingleShot(true);
    m_timer.start(seconds(TEST_ENV("REBREEZE_STORE_NOTIFIER_DELAY"), 2min));

    // after the store was used (updated, installed) and when PackageKit
    // says the updates changed: again, a moment later
    m_soon.setSingleShot(true);
    m_soon.setInterval(5s);
    connect(&m_soon, &QTimer::timeout, this, &Notifier::check);
    // While the store is open it shows the updates itself and may be
    // installing them right now: no icon (it would pop up for a moment
    // during the update and vanish again), a fresh look once it is closed.
    auto *watcher = new QDBusServiceWatcher(u"org.kde.rebreeze.store"_s, QDBusConnection::sessionBus(),
                                            QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &Notifier::show);
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, &m_soon, qOverload<>(&QTimer::start));
    QDBusConnection::systemBus().connect(u"org.freedesktop.PackageKit"_s, u"/org/freedesktop/PackageKit"_s, u"org.freedesktop.PackageKit"_s,
                                         u"UpdatesChanged"_s, this, SLOT(onUpdatesChanged()));
    QDBusConnection::sessionBus().connect(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s, u"org.freedesktop.Notifications"_s,
                                          u"ActionInvoked"_s, this, SLOT(onNotificationAction(uint, QString)));
}

bool Notifier::storeOpen() const
{
    return QDBusConnection::sessionBus().interface()->isServiceRegistered(u"org.kde.rebreeze.store"_s);
}

void Notifier::onUpdatesChanged()
{
    // PackageKit says so after every refresh, our own included: that one
    // (during the check or just after it) must not start the next check
    if (m_store->checkingUpdates() || m_automatic || (m_since.isValid() && m_since.elapsed() < 30'000)) return;
    // the store is open (updating, perhaps): when it is closed
    if (storeOpen()) return;
    m_soon.start();
}

void Notifier::tick()
{
    m_timer.start(seconds(TEST_ENV("REBREEZE_STORE_NOTIFIER_INTERVAL"), 15min));
    // the settings page may have changed them meanwhile
    m_store->reloadPolicy();
    const UpdatePolicy::Settings &policy = m_store->policy();
    const QDateTime due = UpdatePolicy::nextCheck(policy, UpdatePolicy::lastCheck());
    if (!due.isValid() || QDateTime::currentDateTime() < due || m_store->checkingUpdates() || m_automatic) {
        // "never": no checks, but a restart that became due is still shown
        show();
        return;
    }
    m_scheduled = true;
    m_soon.stop();
    m_store->refreshAndCheckUpdates();
}

void Notifier::check()
{
    m_soon.stop();
    if (m_automatic) return;
    m_store->reloadPolicy();
    m_store->refreshAndCheckUpdates();
}

void Notifier::show()
{
    if (m_store->checkingUpdates()) return;
    m_since.start();
    // PackageKit gave no answer (busy with an update, not reachable): an
    // empty list then does not mean "up to date", keep what is shown
    if (m_store->updatesFailed()) {
        m_scheduled = false;
        return;
    }
    // the regular check found updates: with automatic updates on, they are
    // done now (not while the store is open: it may be updating itself);
    // NetworkManager is asked without waiting, the icon follows then
    if (m_scheduled) {
        m_scheduled = false;
        m_store->askMetered(this, [this](bool metered) {
            runAutomatic(metered);
            showState();
        });
        return;
    }
    showState();
}

void Notifier::runAutomatic(bool metered)
{
    const QVariantMap plan = m_store->automaticPlan(metered);
    if (!plan.value(u"run"_s).toBool() || storeOpen() || m_store->updates().isEmpty()) return;
    m_automatic = true;
    m_store->autoUpdate(plan.value(u"packages"_s).toBool(), plan.value(u"flatpaks"_s).toBool(), plan.value(u"install"_s).toBool(),
                        plan.value(u"offline"_s).toBool());
    // like Discover's unattended updates, for the settings page
    KConfig config(u"PlasmaDiscoverUpdates"_s);
    config.group(u"Global"_s).writeEntry("LastUnattendedTrigger", QDateTime::currentDateTime());
    if (m_store->jobs().isEmpty()) m_automatic = false;
}

void Notifier::showState()
{
    if (m_store->checkingUpdates()) return;
    const bool open = storeOpen();
    const QVariantMap state = m_store->trayState(open);
    m_reboot->setVisible(state.value(u"reboot"_s).toBool());
    const QString icon = state.value(u"icon"_s).toString();
    m_item->setIconByName(icon);
    m_item->setToolTip(icon, state.value(u"title"_s).toString(), state.value(u"detail"_s).toString());
    m_item->setStatus(state.value(u"active"_s).toBool() ? KStatusNotifierItem::Active : KStatusNotifierItem::Passive);
    if (!open && !m_automatic) notify(state);
}

void Notifier::notify(const QVariantMap &state)
{
    // a restart: told once; new updates: once each (and as the settings say)
    QStringList fresh;
    if (state.value(u"reboot"_s).toBool() || state.value(u"icon"_s) == "system-log-out"_L1) {
        const QString key = u"restart|"_s + state.value(u"icon"_s).toString();
        if (!m_notified.contains(key)) fresh.append(key);
    } else if (state.value(u"notify"_s).toBool()) {
        for (const QVariant &v : m_store->updates()) {
            const QVariantMap u = v.toMap();
            const QString key = u.value(u"key"_s).toString();
            if (m_store->updateResults().value(key).toMap().value(u"ok"_s).toBool() || m_notified.contains(key)) continue;
            if (m_store->policy().securityOnly && !u.value(u"security"_s).toBool()) continue;
            fresh.append(key);
        }
    }
    if (fresh.isEmpty()) return;
    m_notified += fresh;
    auto msg = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s, u"org.freedesktop.Notifications"_s,
                                              u"Notify"_s);
    msg << i18n("Updates") << m_popup << state.value(u"icon"_s).toString() << state.value(u"title"_s).toString() << state.value(u"detail"_s).toString()
        << QStringList{u"default"_s, i18n("Open Store")}
        << QVariantMap{{u"desktop-entry"_s, u"org.kde.rebreeze.store"_s}, {u"urgency"_s, QVariant::fromValue(uchar(state.value(u"security"_s).toBool() ? 2 : 1))}}
        << -1;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        const QDBusReply<uint> r = *w;
        if (r.isValid()) m_popup = r.value();
        w->deleteLater();
    });
}

void Notifier::onNotificationAction(uint id, const QString &)
{
    if (id == m_popup && m_popup != 0) openStore();
}

void Notifier::openStore()
{
    auto *job = new KIO::CommandLauncherJob(QCoreApplication::applicationFilePath(), {u"--updates"_s}, this);
    job->setDesktopName(u"org.kde.rebreeze.store"_s);
    job->setStartupId(m_item->providedToken().toUtf8());
    job->start();
}
