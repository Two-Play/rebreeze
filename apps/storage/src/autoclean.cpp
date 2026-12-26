/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "autoclean.h"
#include "cleaners.h"
#include "sys.h"
#include "testhooks.h"

#include <KConfigGroup>
#include <KFormat>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDateTime>
#include <QEventLoop>
#include <QTimer>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>

using namespace Qt::StringLiterals;

// ---- settings ---------------------------------------------------------------------------

namespace
{
const QHash<QString, QVariant> &defaults()
{
    static const QHash<QString, QVariant> d = {
        {u"Auto/Enabled"_s, false},
        {u"Auto/Schedule"_s, u"weekly"_s},
        {u"Auto/TrashRule"_s, true},
        {u"Auto/TrashDays"_s, 30},
        {u"Auto/CacheRule"_s, true},
        {u"Auto/CacheDays"_s, 30},
        {u"Auto/ThumbnailRule"_s, true},
        {u"Auto/DownloadsRule"_s, false},
        {u"Auto/DownloadsDays"_s, 90},
        {u"Auto/LowSpaceClean"_s, true},
        {u"Warn/Enabled"_s, true},
        {u"Warn/Percent"_s, 10},
        {u"Warn/CriticalPercent"_s, 5},
        {u"State/LastRun"_s, qint64(0)},
        {u"State/LastFreed"_s, qint64(0)},
        {u"State/WarnLevel"_s, 0},
        {u"State/WarnTime"_s, qint64(0)},
    };
    return d;
}

KSharedConfig::Ptr file()
{
    KSharedConfig::Ptr c = KSharedConfig::openConfig(u"rebreeze-storagerc"_s, KConfig::SimpleConfig);
    // the timer's run writes to it as well
    c->reparseConfiguration();
    return c;
}
}

Config::Config(QObject *parent)
    : QObject(parent)
{
}

QVariant Config::defaultValue(const QString &key)
{
    return defaults().value(key);
}

QVariant Config::read(const QString &key)
{
    const QVariant def = defaultValue(key);
    KConfigGroup g = file()->group(key.section(u'/', 0, 0));
    const QString name = key.section(u'/', 1);
    if (!g.hasKey(name)) return def;
    if (!def.isValid()) return g.readEntry(name, QString());
    return g.readEntry(name.toUtf8().constData(), def);
}

void Config::write(const QString &key, const QVariant &value)
{
    KSharedConfig::Ptr c = file();
    KConfigGroup g = c->group(key.section(u'/', 0, 0));
    g.writeEntry(key.section(u'/', 1), value);
    c->sync();
}

QVariant Config::get(const QString &key) const
{
    return read(key);
}

void Config::set(const QString &key, const QVariant &value)
{
    write(key, value);
    ++m_revision;
    Q_EMIT changed();
}

QVariantMap Config::options(const QString &category) const
{
    QVariantMap out = Cleaners::defaultOptions(category);
    KConfigGroup g = file()->group(u"Category "_s + category);
    for (auto it = out.begin(); it != out.end(); ++it)
        if (g.hasKey(it.key())) it.value() = g.readEntry(it.key().toUtf8().constData(), it.value());
    if (category == u"duplicates"_s && g.hasKey(u"folders"_s)) out[u"folders"_s] = g.readEntry(u"folders"_s, QStringList());
    return out;
}

void Config::setOption(const QString &category, const QString &key, const QVariant &value)
{
    KSharedConfig::Ptr c = file();
    c->group(u"Category "_s + category).writeEntry(key, value);
    c->sync();
    ++m_revision;
    Q_EMIT changed();
}

// ---- the automatic part -----------------------------------------------------------------

bool AutoClean::due(const QString &schedule, qint64 lastRun, qint64 now)
{
    if (lastRun <= 0) return true;
    const QDateTime last = QDateTime::fromSecsSinceEpoch(lastRun);
    QDateTime next;
    if (schedule == u"daily"_s) next = last.addDays(1);
    else if (schedule == u"monthly"_s) next = last.addMonths(1);
    else next = last.addDays(7);
    // a little early is fine: the timer runs every hour
    return now >= next.toSecsSinceEpoch() - 3600;
}

int AutoClean::level(const QList<Volume> &volumes, int warnPercent, int criticalPercent, Volume *worst)
{
    int lvl = 0;
    double least = 2.0;
    for (const Volume &v : volumes) {
        if (v.total <= 0) continue;
        const double ratio = v.freeRatio();
        if (ratio < least) {
            least = ratio;
            if (worst) *worst = v;
        }
        const double percent = ratio * 100.0;
        if (percent < criticalPercent) lvl = qMax(lvl, 2);
        else if (percent < warnPercent) lvl = qMax(lvl, 1);
    }
    return lvl;
}

bool AutoClean::shouldWarn(int level, int lastLevel, qint64 lastWarn, qint64 now)
{
    if (level <= 0) return false;
    if (level > lastLevel) return true;
    return now - lastWarn >= 86400;
}

AutoReport AutoClean::applyRules()
{
    AutoReport rep;
    KFormat format;
    auto record = [&](const QString &what, const Cleaners::CleanResult &r) {
        rep.freed += r.freed;
        if (r.count > 0 || r.freed > 0) rep.done << i18n("%1: %2 freed", what, format.formatByteSize(double(r.freed)));
        if (!r.ok && !r.message.isEmpty()) rep.errors << r.message;
    };
    auto chosen = [](const Cleaners::ScanResult &s) {
        QVariantList out;
        for (const QVariant &v : s.items)
            if (v.toMap().value(u"checked"_s).toBool() && !v.toMap().value(u"kept"_s).toBool()) out << v;
        return out;
    };
    if (Config::read(u"Auto/TrashRule"_s).toBool()) {
        // only what lies in the Trash for longer than the days set
        const QVariantMap o{{u"olderThanDays"_s, qMax(1, Config::read(u"Auto/TrashDays"_s).toInt())}};
        record(i18n("Trash"), Cleaners::clean(u"trash"_s, chosen(Cleaners::scan(u"trash"_s, o)), o));
    }
    const int cacheDays = qMax(1, Config::read(u"Auto/CacheDays"_s).toInt());
    if (Config::read(u"Auto/CacheRule"_s).toBool()) {
        // caches not used for the days set, never those of running apps
        const QVariantMap o{{u"olderThanDays"_s, cacheDays}};
        record(i18n("App caches"), Cleaners::clean(u"caches"_s, chosen(Cleaners::scan(u"caches"_s, o)), o));
    }
    if (Config::read(u"Auto/ThumbnailRule"_s).toBool()) {
        const QString dir = Paths::cache() + u"/thumbnails"_s;
        if (QFile::exists(dir)) record(i18n("Thumbnails"), Cleaners::removeOlderFiles(dir, cacheDays, dir));
    }
    if (Config::read(u"Auto/DownloadsRule"_s).toBool()) {
        // to the Trash, so it can be restored
        const QVariantMap o{{u"olderThanDays"_s, qMax(1, Config::read(u"Auto/DownloadsDays"_s).toInt())}};
        const Cleaners::ScanResult s = Cleaners::scan(u"downloads"_s, o);
        record(i18n("Old downloads"), Cleaners::clean(u"downloads"_s, s.items, o));
    }
    rep.ran = true;
    return rep;
}

AutoReport AutoClean::run(qint64 now)
{
    AutoReport rep;
    const int warnAt = qBound(1, Config::read(u"Warn/Percent"_s).toInt(), 50);
    const int criticalAt = qBound(1, Config::read(u"Warn/CriticalPercent"_s).toInt(), warnAt);
    int lvl = level(Volumes::systemVolumes(Volumes::list()), warnAt, criticalAt);
    const bool enabled = Config::read(u"Auto/Enabled"_s).toBool();
    const bool isDue = enabled && due(Config::read(u"Auto/Schedule"_s).toString(), Config::read(u"State/LastRun"_s).toLongLong(), now);
    const bool low = enabled && Config::read(u"Auto/LowSpaceClean"_s).toBool() && lvl > 0;
    if (isDue || low) {
        const AutoReport rules = applyRules();
        rep.ran = true;
        rep.lowSpace = low && !isDue;
        rep.freed = rules.freed;
        rep.done = rules.done;
        rep.errors = rules.errors;
        Config::write(u"State/LastRun"_s, now);
        Config::write(u"State/LastFreed"_s, rep.freed);
    }
    Volume worst;
    lvl = level(Volumes::systemVolumes(Volumes::list()), warnAt, criticalAt, &worst);
    rep.level = lvl;
    if (lvl == 0) {
        Config::write(u"State/WarnLevel"_s, 0);
        return rep;
    }
    if (!Config::read(u"Warn/Enabled"_s).toBool()) return rep;
    if (!shouldWarn(lvl, Config::read(u"State/WarnLevel"_s).toInt(), Config::read(u"State/WarnTime"_s).toLongLong(), now)) return rep;
    KFormat format;
    const QString where = worst.system ? i18n("the system disk") : worst.label.isEmpty() ? worst.mountPoints.value(0) : worst.label;
    const int percent = int(worst.freeRatio() * 100.0);
    rep.warning = i18n("Only %1 (%2 %) free on %3.", format.formatByteSize(double(worst.free)), percent, where);
    if (rep.ran && rep.freed > 0) rep.warning += u' ' + i18n("The automatic clean-up freed %1.", format.formatByteSize(double(rep.freed)));
    notify(lvl >= 2 ? i18n("Almost no space left") : i18n("Little space left"), rep.warning, lvl >= 2 ? 2 : 1, true);
    rep.warned = true;
    Config::write(u"State/WarnLevel"_s, lvl);
    Config::write(u"State/WarnTime"_s, now);
    return rep;
}

uint AutoClean::notify(const QString &summary, const QString &body, int urgency, bool openAction)
{
    const QString log = TEST_ENV("REBREEZE_STORAGE_NOTIFYLOG");
    if (Paths::testMode()) {
        if (!log.isEmpty()) {
            QFile f(log);
            if (f.open(QIODevice::Append)) {
                const QJsonObject o{{u"summary"_s, summary}, {u"body"_s, body}, {u"urgency"_s, urgency}, {u"action"_s, openAction}};
                f.write(QJsonDocument(o).toJson(QJsonDocument::Compact) + '\n');
            }
        }
        return 1;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s,
                                                      u"org.freedesktop.Notifications"_s, u"Notify"_s);
    const QStringList actions = openAction ? QStringList{u"default"_s, i18n("Open Storage")} : QStringList{};
    const QVariantMap hints{{u"urgency"_s, QVariant::fromValue(uchar(urgency))}, {u"desktop-entry"_s, u"org.kde.rebreeze.storage"_s}};
    msg << i18n("Storage") << uint(0) << u"drive-harddisk"_s << summary << body << actions << hints << int(-1);
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 5000);
    return reply.arguments().isEmpty() ? 0 : reply.arguments().first().toUInt();
}

bool WarningWaiter::wait(int ms)
{
    QEventLoop loop;
    m_loop = &loop;
    auto bus = QDBusConnection::sessionBus();
    const QString path = u"/org/freedesktop/Notifications"_s, iface = u"org.freedesktop.Notifications"_s;
    bus.connect(QString(), path, iface, u"ActionInvoked"_s, this, SLOT(invoked(uint, QString)));
    bus.connect(QString(), path, iface, u"NotificationClosed"_s, this, SLOT(closed(uint, uint)));
    QTimer::singleShot(ms, &loop, &QEventLoop::quit);
    loop.exec();
    m_loop = nullptr;
    return m_clicked;
}

void WarningWaiter::invoked(uint, const QString &)
{
    m_clicked = true;
    if (m_loop) m_loop->quit();
}

void WarningWaiter::closed(uint, uint)
{
    if (m_loop) m_loop->quit();
}
