/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "notifier.h"
#include "store.h"

#include <KIO/CommandLauncherJob>
#include <KLocalizedString>
#include <KStatusNotifierItem>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusServiceWatcher>
#include <QMenu>

using namespace Qt::StringLiterals;
using namespace std::chrono_literals;

const QString Notifier::service = u"org.kde.rebreeze.store.notifier"_s;

namespace
{
// seconds from an environment variable (for trying it out), or the default
std::chrono::milliseconds seconds(const char *name, std::chrono::seconds fallback)
{
    bool ok = false;
    const int s = qEnvironmentVariableIntValue(name, &ok);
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
    m_item->setContextMenu(menu);
    connect(m_item, &KStatusNotifierItem::activateRequested, this, &Notifier::openStore);

    connect(m_store, &Store::updatesChanged, this, &Notifier::show);

    // regularly, and not right at login when everything else starts too
    m_timer.setInterval(seconds("REBREEZE_STORE_NOTIFIER_INTERVAL", 6h));
    connect(&m_timer, &QTimer::timeout, this, &Notifier::check);
    m_timer.setSingleShot(true);
    m_timer.start(seconds("REBREEZE_STORE_NOTIFIER_DELAY", 2min));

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
}

bool Notifier::storeOpen() const
{
    return QDBusConnection::sessionBus().interface()->isServiceRegistered(u"org.kde.rebreeze.store"_s);
}

void Notifier::onUpdatesChanged()
{
    // PackageKit says so after every refresh, our own included: that one
    // (during the check or just after it) must not start the next check
    if (m_store->checkingUpdates() || (m_since.isValid() && m_since.elapsed() < 30'000)) return;
    // the store is open (updating, perhaps): when it is closed
    if (storeOpen()) return;
    m_soon.start();
}

void Notifier::check()
{
    m_soon.stop();
    m_timer.start(seconds("REBREEZE_STORE_NOTIFIER_INTERVAL", 6h));
    m_store->refreshAndCheckUpdates();
}

void Notifier::show()
{
    if (m_store->checkingUpdates()) return;
    m_since.start();
    if (storeOpen()) {
        m_item->setStatus(KStatusNotifierItem::Passive);
        return;
    }
    // PackageKit gave no answer (busy with an update, not reachable): an
    // empty list then does not mean "up to date", keep what is shown
    if (m_store->updatesFailed()) return;
    const QVariantList updates = m_store->updates();
    if (updates.isEmpty()) {
        m_item->setStatus(KStatusNotifierItem::Passive);
        m_item->setToolTip(u"update-none"_s, i18n("Everything is up to date"), QString());
        return;
    }
    bool packages = false;
    int apps = 0;
    QStringList names;
    for (const QVariant &v : updates) {
        const QVariantMap u = v.toMap();
        if (u.value(u"kind"_s) == "package"_L1) {
            packages = true;
        } else if (++apps <= 4) {
            names.append(u.value(u"name"_s).toString());
        }
    }
    if (packages) names.prepend(i18n("System updates"));
    QString detail = names.join(u", "_s);
    if (apps > 4) detail += u", …"_s;
    // system packages are the more important ones: the fuller icon
    const QString icon = packages ? u"update-high"_s : u"update-low"_s;
    m_item->setIconByName(icon);
    m_item->setToolTip(icon, i18np("%1 update available", "%1 updates available", updates.size()), detail);
    m_item->setStatus(KStatusNotifierItem::Active);
}

void Notifier::openStore()
{
    auto *job = new KIO::CommandLauncherJob(QCoreApplication::applicationFilePath(), {u"--updates"_s}, this);
    job->setDesktopName(u"org.kde.rebreeze.store"_s);
    job->setStartupId(m_item->providedToken().toUtf8());
    job->start();
}
