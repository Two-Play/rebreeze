/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "updates.h"
#include "registry.h"
#include "updatepolicy.h"
#include "testhooks.h"

#include <KConfig>
#include <KConfigGroup>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

#include <functional>
#include <memory>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(Updates)

namespace
{
const QString kPk = u"org.freedesktop.PackageKit"_s;
const QString kPkPath = u"/org/freedesktop/PackageKit"_s;
const QString kOffline = u"org.freedesktop.PackageKit.Offline"_s;

// "name-epoch:version-release.arch" → name, version
QVariantMap fromNevra(const QString &nevra, const QString &action)
{
    QString s = nevra;
    const int dot = s.lastIndexOf(u'.');
    if (dot > 0) s = s.left(dot); // the architecture
    // name-[epoch:]version-release: the last two dashes
    const int r = s.lastIndexOf(u'-'), v = r > 0 ? s.lastIndexOf(u'-', r - 1) : -1;
    QString name = v > 0 ? s.left(v) : s, version = v > 0 ? s.mid(v + 1) : QString();
    if (version.contains(u':')) version = version.section(u':', 1);
    return QVariantMap{{u"name"_s, name}, {u"version"_s, version}, {u"action"_s, action}};
}

// tests on the real system bus (not cut off) ask neither PackageKit nor
// NetworkManager: only a private test bus has stand-ins for them (test
// build only, testhooks.h)
bool systemBusAllowed()
{
    return TEST_ENV("REBREEZE_SETTINGS_TEST").isEmpty() || !qEnvironmentVariableIsEmpty("DBUS_SYSTEM_BUS_ADDRESS");
}

QString kindOf(const QStringList &actions)
{
    if (actions.contains(u"Upgrade"_s)) return u"update"_s;
    if (actions.contains(u"Downgrade"_s)) return u"downgrade"_s;
    if (actions.contains(u"Install"_s)) return u"install"_s;
    if (actions.contains(u"Remove"_s)) return u"remove"_s;
    return u"other"_s;
}
}

Updates::Updates(QObject *parent)
    : QObject(parent)
{
    refresh();
    refreshHistory();
}

bool Updates::atomic() const
{
    return UpdatePolicy::atomic();
}

QDateTime Updates::lastInstall() const
{
    QDateTime newest = m_lastInstalled;
    for (const QVariant &v : m_history) {
        const QVariantMap e = v.toMap();
        if (!e.value(u"ok"_s).toBool() || e.value(u"kind"_s) != "update"_L1) continue;
        const QDateTime when = e.value(u"when"_s).toDateTime();
        if (!newest.isValid() || when > newest) newest = when;
    }
    return newest;
}

QDateTime Updates::nextCheck() const
{
    const QDateTime next = UpdatePolicy::nextCheck(UpdatePolicy::read(), m_lastCheck);
    // a missed one is caught up within minutes
    return next.isValid() && next < QDateTime::currentDateTime() ? QDateTime::currentDateTime() : next;
}

void Updates::refresh()
{
    if (!systemBusAllowed()) {
        m_restartNeeded = UpdatePolicy::restartNeeded();
        m_lastCheck = UpdatePolicy::lastCheck();
        m_lastInstalled = UpdatePolicy::lastInstall();
        Q_EMIT changed();
        return;
    }
    auto system = QDBusConnection::systemBus();
    // the connection (NetworkManager): 1 metered, 3 guessed metered
    auto nm = QDBusMessage::createMethodCall(u"org.freedesktop.NetworkManager"_s, u"/org/freedesktop/NetworkManager"_s,
                                             u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    nm << u"org.freedesktop.NetworkManager"_s << u"Metered"_s;
    const QDBusReply<QVariant> metered = system.call(nm, QDBus::Block, 2000);
    const uint m = metered.isValid() ? metered.value().toUInt() : 0;
    m_metered = m == 1 || m == 3;

    // an update waiting for the restart (PackageKit, or the file it leaves)
    auto offline = QDBusMessage::createMethodCall(kPk, kPkPath, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    offline << kOffline << u"UpdateTriggered"_s;
    const QDBusReply<QVariant> triggered = system.call(offline, QDBus::Block, 3000);
    m_offline = triggered.isValid() ? triggered.value().toBool() : QFile::exists(u"/system-update"_s);
    m_restartNeeded = UpdatePolicy::restartNeeded();

    // the last check: the store's, Discover's, or PackageKit's last refresh
    m_lastCheck = UpdatePolicy::lastCheck();
    KConfig discover(u"PlasmaDiscoverUpdates"_s);
    const QDateTime unattended = discover.group(u"Global"_s).readEntry("LastUnattendedTrigger", QDateTime());
    if (unattended.isValid() && (!m_lastCheck.isValid() || unattended > m_lastCheck)) m_lastCheck = unattended;
    auto since = QDBusMessage::createMethodCall(kPk, kPkPath, kPk, u"GetTimeSinceAction"_s);
    since << uint(13); // refresh-cache
    const QDBusReply<uint> seconds = system.call(since, QDBus::Block, 3000);
    if (seconds.isValid() && seconds.value() < 10u * 365 * 86400) {
        const QDateTime refreshed = QDateTime::currentDateTime().addSecs(-qint64(seconds.value()));
        if (!m_lastCheck.isValid() || refreshed > m_lastCheck) m_lastCheck = refreshed;
    }
    m_lastInstalled = UpdatePolicy::lastInstall();

    // rpm-ostree: its own setting (root's /etc/rpm-ostreed.conf)
    m_ostreePolicy.clear();
    if (atomic()) {
        QFile f(u"/etc/rpm-ostreed.conf"_s);
        m_ostreePolicy = u"none"_s;
        if (f.open(QIODevice::ReadOnly)) {
            for (const QByteArray &line : f.readAll().split('\n')) {
                const QByteArray l = line.trimmed();
                if (l.startsWith("AutomaticUpdatePolicy")) m_ostreePolicy = QString::fromUtf8(l.mid(l.indexOf('=') + 1).trimmed()).toLower();
            }
        }
    }
    Q_EMIT changed();
}

void Updates::refreshHistory(const QString &source)
{
    const bool dnf = source == "dnf"_L1 || (source.isEmpty() && !QStandardPaths::findExecutable(u"dnf"_s).isEmpty());
    if (dnf) dnfHistory();
    else packageKitHistory();
}

void Updates::dnfHistory()
{
    ++m_loading;
    Q_EMIT historyChanged();
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int code) {
        p->deleteLater();
        --m_loading;
        const QJsonArray list = QJsonDocument::fromJson(p->readAllStandardOutput()).array();
        if (code != 0 || list.isEmpty()) {
            // no dnf history to read: PackageKit's list instead
            Q_EMIT historyChanged();
            packageKitHistory();
            return;
        }
        QVariantList out;
        for (const QJsonValue &v : list) {
            const QJsonObject t = v.toObject();
            QStringList actions;
            for (const QJsonValue &a : t.value("actions"_L1).toArray()) actions.append(a.toString());
            out.append(QVariantMap{
                {u"id"_s, t.value("id"_L1).toInt()},
                {u"when"_s, QDateTime::fromSecsSinceEpoch(qint64(t.value("start_time"_L1).toDouble()))},
                {u"kind"_s, kindOf(actions)},
                {u"ok"_s, t.value("status"_L1).toString() == "Ok"_L1},
                // an update counts the new and the replaced old version
                {u"count"_s, actions.contains(u"Replaced"_s) ? (t.value("altered_count"_L1).toInt() + 1) / 2 : t.value("altered_count"_L1).toInt()},
                {u"title"_s, t.value("command_line"_L1).toString()},
                {u"source"_s, u"dnf"_s},
            });
        }
        std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value(u"when"_s).toDateTime() > b.toMap().value(u"when"_s).toDateTime();
        });
        m_history = out.mid(0, 50);
        m_source = u"dnf"_s;
        Q_EMIT historyChanged();
        Q_EMIT changed();
    });
    connect(p, &QProcess::errorOccurred, this, [p](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) Q_EMIT p->finished(1, QProcess::CrashExit);
    });
    p->start(u"dnf"_s, {u"-q"_s, u"history"_s, u"list"_s, u"--json"_s});
}

void Updates::packagesOf(int id)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, id] {
        p->deleteLater();
        QVariantList packages;
        const QJsonArray info = QJsonDocument::fromJson(p->readAllStandardOutput()).array();
        for (const QJsonValue &t : info) {
            for (const QJsonValue &pkg : t.toObject().value("packages"_L1).toArray()) {
                const QJsonObject o = pkg.toObject();
                const QString action = o.value("action"_L1).toString();
                // the old version of an update says nothing new
                if (action == "Replaced"_L1 || action == "Reason Change"_L1) continue;
                packages.append(fromNevra(o.value("nevra"_L1).toString(), action));
            }
        }
        for (QVariant &v : m_history) {
            QVariantMap e = v.toMap();
            if (e.value(u"id"_s).toInt() == id && e.value(u"source"_s) == "dnf"_L1) {
                e.insert(u"packages"_s, packages);
                v = e;
            }
        }
        Q_EMIT packagesReady(id, packages);
    });
    connect(p, &QProcess::errorOccurred, this, [p](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) Q_EMIT p->finished(1, QProcess::CrashExit);
    });
    p->start(u"dnf"_s, {u"-q"_s, u"history"_s, u"info"_s, QString::number(id), u"--json"_s});
}

// PackageKit's transactions: GetOldTransactions answers with one
// Transaction signal each, then Finished
class PkHistory : public QObject
{
    Q_OBJECT
public:
    QVariantList entries;
    std::function<void(const QVariantList &)> then;
public Q_SLOTS:
    void onTransaction(const QDBusMessage &msg)
    {
        const QVariantList a = msg.arguments();
        if (a.size() < 6) return;
        const uint role = a.at(3).toUInt();
        // 11 install, 14 remove, 22 update, 33 upgrade the system
        const QString kind = role == 22 || role == 33 ? u"update"_s : role == 11 ? u"install"_s : role == 14 ? u"remove"_s : QString();
        if (kind.isEmpty()) return;
        QVariantList packages;
        for (const QString &line : a.at(5).toString().split(u'\n', Qt::SkipEmptyParts)) {
            const QStringList f = line.split(u'\t');
            const QString pid = f.value(1);
            if (pid.isEmpty()) continue;
            const QString info = f.value(0);
            const QString action = info == "updating"_L1 ? u"Upgrade"_s : info == "installing"_L1 ? u"Install"_s
                : info == "removing"_L1                 ? u"Remove"_s
                : info == "downgrading"_L1              ? u"Downgrade"_s
                                                        : info;
            packages.append(QVariantMap{{u"name"_s, pid.section(u';', 0, 0)}, {u"version"_s, pid.section(u';', 1, 1)}, {u"action"_s, action}});
        }
        entries.append(QVariantMap{
            {u"id"_s, entries.size() + 1},
            {u"when"_s, QDateTime::fromString(a.at(1).toString(), Qt::ISODate).toLocalTime()},
            {u"kind"_s, kind},
            {u"ok"_s, a.at(2).toBool()},
            {u"count"_s, packages.size()},
            {u"title"_s, QString()},
            {u"source"_s, u"PackageKit"_s},
            {u"packages"_s, packages},
        });
    }
    void onFinished(uint, uint)
    {
        if (then) then(entries);
        then = nullptr;
        deleteLater();
    }
};

void Updates::packageKitHistory()
{
    if (!systemBusAllowed()) return;
    auto bus = QDBusConnection::systemBus();
    const QDBusReply<QDBusObjectPath> reply = bus.call(QDBusMessage::createMethodCall(kPk, kPkPath, kPk, u"CreateTransaction"_s), QDBus::Block, 5000);
    if (!reply.isValid()) {
        m_history.clear();
        m_source.clear();
        Q_EMIT historyChanged();
        return;
    }
    ++m_loading;
    Q_EMIT historyChanged();
    const QString path = reply.value().path();
    auto *h = new PkHistory;
    h->setParent(this);
    h->then = [this](const QVariantList &entries) {
        --m_loading;
        QVariantList out = entries;
        std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value(u"when"_s).toDateTime() > b.toMap().value(u"when"_s).toDateTime();
        });
        m_history = out;
        m_source = u"PackageKit"_s;
        Q_EMIT historyChanged();
        Q_EMIT changed();
    };
    bus.connect(kPk, path, u"org.freedesktop.PackageKit.Transaction"_s, u"Transaction"_s, h, SLOT(onTransaction(QDBusMessage)));
    bus.connect(kPk, path, u"org.freedesktop.PackageKit.Transaction"_s, u"Finished"_s, h, SLOT(onFinished(uint, uint)));
    auto msg = QDBusMessage::createMethodCall(kPk, path, u"org.freedesktop.PackageKit.Transaction"_s, u"GetOldTransactions"_s);
    msg << uint(50);
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(msg), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [h, w] {
        // no Finished will come after an error
        if (w->isError()) h->onFinished(2, 0);
        w->deleteLater();
    });
    // never wait for ever
    QTimer::singleShot(15000, h, [h] { h->onFinished(2, 0); });
}

void Updates::cancelOffline()
{
    if (!systemBusAllowed()) return;
    auto msg = QDBusMessage::createMethodCall(kPk, kPkPath, kOffline, u"Cancel"_s);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 60000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        const QString error = w->isError() ? w->error().message() : QString();
        w->deleteLater();
        refresh();
        Q_EMIT done(u"cancelOffline"_s, error);
    });
}

void Updates::restart()
{
    auto msg = QDBusMessage::createMethodCall(u"org.kde.LogoutPrompt"_s, u"/LogoutPrompt"_s, u"org.kde.LogoutPrompt"_s, u"promptReboot"_s);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void Updates::logout()
{
    auto msg = QDBusMessage::createMethodCall(u"org.kde.LogoutPrompt"_s, u"/LogoutPrompt"_s, u"org.kde.LogoutPrompt"_s, u"promptLogout"_s);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void Updates::checkNow()
{
    auto msg = QDBusMessage::createMethodCall(u"org.kde.rebreeze.store.notifier"_s, u"/Notifier"_s, u"org.kde.rebreeze.StoreNotifier"_s, u"check"_s);
    // the watcher answers at once (it checks on its own); an error here means
    // it is not running or not reachable: the page says so
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 5000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        const QString error = w->isError() ? (w->error().message().isEmpty() ? w->error().name() : w->error().message()) : QString();
        w->deleteLater();
        Q_EMIT done(u"checkNow"_s, error);
    });
}

#include "updates.moc"
