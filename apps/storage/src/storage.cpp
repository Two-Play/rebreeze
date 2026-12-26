/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "storage.h"
#include "autoclean.h"
#include "sys.h"

#include <KFormat>
#include <KLocalizedString>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <QtConcurrent>

using namespace Qt::StringLiterals;

// ---- one category -----------------------------------------------------------------------

Category::Category(const QString &id, QObject *parent)
    : QObject(parent)
    , m_id(id)
    , m_desc(Cleaners::describe(id))
{
}

qint64 Category::size() const
{
    qint64 sum = 0;
    for (const QVariant &v : m_items) {
        const QVariantMap m = v.toMap();
        // what is only shown counts as well (Docker Desktop's disk)
        if (m.value(u"kept"_s).toBool() && action() != u"info"_s) continue;
        sum += qMax<qint64>(0, m.value(u"size"_s).toLongLong());
    }
    return sum;
}

qint64 Category::selectedSize() const
{
    qint64 sum = 0;
    for (const QVariant &v : selectedItems()) sum += qMax<qint64>(0, v.toMap().value(u"size"_s).toLongLong());
    return sum;
}

int Category::selectedCount() const
{
    return int(selectedItems().size());
}

bool Category::sizeKnown() const
{
    return std::none_of(m_items.cbegin(), m_items.cend(), [](const QVariant &v) {
        return !v.toMap().value(u"kept"_s).toBool() && v.toMap().value(u"size"_s).toLongLong() < 0;
    });
}

void Category::setChecked(const QString &key, bool on)
{
    for (QVariant &v : m_items) {
        QVariantMap m = v.toMap();
        if (m.value(u"key"_s).toString() != key) continue;
        if (m.value(u"kept"_s).toBool()) return;    // must stay
        m[u"checked"_s] = on;
        v = m;
        Q_EMIT changed();
        return;
    }
}

void Category::setAllChecked(bool on)
{
    for (QVariant &v : m_items) {
        QVariantMap m = v.toMap();
        if (m.value(u"kept"_s).toBool()) continue;
        m[u"checked"_s] = on;
        v = m;
    }
    Q_EMIT changed();
}

QVariantList Category::selectedItems() const
{
    QVariantList out;
    for (const QVariant &v : m_items) {
        const QVariantMap m = v.toMap();
        if (m.value(u"checked"_s).toBool() && !m.value(u"kept"_s).toBool()) out << v;
    }
    return out;
}

void Category::setState(const QString &state, const QString &message)
{
    m_state = state;
    m_message = message;
    Q_EMIT changed();
}

void Category::setResult(const Cleaners::ScanResult &r)
{
    m_items = r.items;
    m_info = r.info;
    m_message = r.message;
    m_state = r.unavailable ? u"unavailable"_s : r.needsAuth ? u"needsAuth"_s : r.info.value(u"notScanned"_s).toBool() ? u"notScanned"_s : u"ready"_s;
    Q_EMIT changed();
}

void Category::setCleaned(const Cleaners::CleanResult &r)
{
    // what went is taken off the list right away; a new scan follows
    QVariantList left;
    for (const QVariant &v : std::as_const(m_items))
        if (!r.removedKeys.contains(v.toMap().value(u"key"_s).toString())) left << v;
    m_items = left;
    m_lastResult = {{u"ok"_s, r.ok}, {u"freed"_s, r.freed}, {u"count"_s, r.count}, {u"message"_s, r.message}};
    m_state = u"ready"_s;
    Q_EMIT changed();
}

// ---- the whole -------------------------------------------------------------------------

Storage::Storage(Config *config, QObject *parent)
    : QObject(parent)
    , m_config(config)
    , m_cancel(std::make_shared<std::atomic<bool>>(false))
{
    for (const QString &id : Cleaners::ids()) m_categories << new Category(id, this);
    m_progressTimer = new QTimer(this);
    m_progressTimer->setInterval(250);
    connect(m_progressTimer, &QTimer::timeout, this, &Storage::progressChanged);
    connect(config, &Config::changed, this, [this] { updateVolumes(); });
}

Storage::~Storage()
{
    m_cancel->store(true);
    QThreadPool::globalInstance()->waitForDone();
}

bool Storage::testMode() const
{
    return Paths::testMode();
}

bool Storage::timerInstalled() const
{
    return QFileInfo::exists(Paths::config() + u"/systemd/user/rebreeze-storage.timer"_s);
}

QObject *Storage::category(const QString &id) const
{
    for (QObject *o : m_categories)
        if (static_cast<Category *>(o)->id() == id) return o;
    return nullptr;
}

QString Storage::formatSize(qint64 bytes) const
{
    if (bytes < 0) return i18nc("size not known", "unknown");
    return KFormat().formatByteSize(double(bytes), 1);
}

QString Storage::homePath() const
{
    return Paths::home();
}

QStringList Storage::defaultDuplicateFolders() const
{
    return {Paths::documents(), Paths::pictures(), Paths::downloads(), Paths::music(), Paths::videos()};
}

void Storage::updateVolumes()
{
    const QList<Volume> all = Volumes::list();
    m_volumes.clear();
    for (const Volume &v : all) m_volumes << v.toMap();
    const QList<Volume> sys = Volumes::systemVolumes(all);
    m_systemUsed = 0;
    m_systemTotal = 0;
    for (const Volume &v : sys) {
        m_systemUsed += v.used();
        m_systemTotal += v.total;
    }
    const int warnAt = m_config->get(u"Warn/Percent"_s).toInt();
    m_spaceLevel = AutoClean::level(sys, warnAt, qMin(warnAt, m_config->get(u"Warn/CriticalPercent"_s).toInt()));
    updateBreakdown();
}

void Storage::updateBreakdown()
{
    if (!m_homeReady) {
        Q_EMIT overviewChanged();
        return;
    }
    // the snapshots' size once snapper said it
    qint64 snapshots = -1;
    auto *snap = static_cast<Category *>(category(u"snapshots"_s));
    if (snap && snap->state() == u"ready"_s) {
        qint64 sum = 0;
        bool known = true;
        for (const QVariant &c : snap->info().value(u"configs"_s).toList()) {
            const qint64 s = c.toMap().value(u"size"_s).toLongLong();
            if (s < 0) known = false;
            else sum += s;
        }
        if (known) snapshots = sum;
    } else if (snap && snap->state() == u"unavailable"_s) {
        snapshots = 0;
    }
    QList<Volume> sys;
    for (const QVariant &v : std::as_const(m_volumes)) {
        const QVariantMap m = v.toMap();
        if (!m.value(u"system"_s).toBool() && !m.value(u"home"_s).toBool()) continue;
        Volume vol;
        vol.total = m.value(u"total"_s).toLongLong();
        vol.free = m.value(u"free"_s).toLongLong();
        sys << vol;
    }
    m_breakdown = Scanner::breakdown(sys, m_home, m_rpm, m_flatpakSystem, snapshots);
    Q_EMIT overviewChanged();
}

void Storage::refresh()
{
    if (m_scanning) return;
    m_scanning = true;
    m_cancel->store(false);
    m_progress = 0;
    Q_EMIT scanningChanged();
    m_progressTimer->start();
    updateVolumes();
    struct Result {
        HomeScan home;
        qint64 rpm;
        qint64 flatpak;
    };
    auto *watcher = new QFutureWatcher<Result>(this);
    connect(watcher, &QFutureWatcher<Result>::finished, this, [this, watcher] {
        const Result r = watcher->result();
        watcher->deleteLater();
        m_progressTimer->stop();
        if (!r.home.cancelled) {
            m_home = r.home;
            m_rpm = r.rpm;
            m_flatpakSystem = r.flatpak;
            m_homeReady = true;
            m_largeFiles = r.home.largeFiles;
            m_largeFolders = r.home.largeFolders;
        }
        m_scanning = false;
        updateVolumes();
        Q_EMIT scanningChanged();
        Q_EMIT progressChanged();
    });
    auto cancel = m_cancel;
    std::atomic<qint64> *progress = &m_progress;
    watcher->setFuture(QtConcurrent::run([cancel, progress] {
        Result r;
        r.home = Scanner::scanHome(15, progress, cancel.get());
        r.rpm = r.home.cancelled ? -1 : Scanner::rpmBytes();
        r.flatpak = r.home.cancelled ? 0 : Scanner::flatpakSystemBytes();
        return r;
    }));
}

void Storage::cancel()
{
    m_cancel->store(true);
}

void Storage::scanWith(const QString &id, const QVariantMap &extra)
{
    auto *cat = static_cast<Category *>(category(id));
    if (!cat || cat->state() == u"scanning"_s || cat->state() == u"cleaning"_s) return;
    m_extra[id] = extra;
    QVariantMap options = m_config->options(id);
    for (auto it = extra.cbegin(); it != extra.cend(); ++it) options.insert(it.key(), it.value());
    cat->setState(u"scanning"_s);
    auto *watcher = new QFutureWatcher<Cleaners::ScanResult>(this);
    connect(watcher, &QFutureWatcher<Cleaners::ScanResult>::finished, this, [this, watcher, cat, id] {
        cat->setResult(watcher->result());
        watcher->deleteLater();
        if (id == u"snapshots"_s) updateBreakdown();
    });
    watcher->setFuture(QtConcurrent::run([id, options] { return Cleaners::scan(id, options); }));
}

void Storage::scanCategory(const QString &id)
{
    scanWith(id, m_extra.value(id));
}

void Storage::scanAll()
{
    for (const QString &id : Cleaners::ids()) scanCategory(id);
}

void Storage::readSnapshotsAsAdmin()
{
    scanWith(u"snapshots"_s, {{u"elevated"_s, true}});
}

void Storage::findDuplicates()
{
    scanWith(u"duplicates"_s, {{u"run"_s, true}});
}

void Storage::setDuplicateFolders(const QStringList &folders)
{
    m_config->setOption(u"duplicates"_s, u"folders"_s, folders);
    // the old results were for other folders
    auto *cat = static_cast<Category *>(category(u"duplicates"_s));
    if (cat && cat->state() != u"scanning"_s) {
        m_extra.remove(u"duplicates"_s);
        scanCategory(u"duplicates"_s);
    }
}

void Storage::clean(const QString &id)
{
    auto *cat = static_cast<Category *>(category(id));
    if (!cat || cat->selectedCount() == 0 || m_cleanQueue.contains(id) || m_cleaning == id) return;
    m_cleanQueue << id;
    startNextClean();
}

void Storage::startNextClean()
{
    if (!m_cleaning.isEmpty() || m_cleanQueue.isEmpty()) return;
    const QString id = m_cleanQueue.takeFirst();
    auto *cat = static_cast<Category *>(category(id));
    const QVariantList items = cat->selectedItems();
    QVariantMap options = m_config->options(id);
    m_cleaning = id;
    Q_EMIT cleaningChanged();
    cat->setState(u"cleaning"_s);
    auto *watcher = new QFutureWatcher<Cleaners::CleanResult>(this);
    connect(watcher, &QFutureWatcher<Cleaners::CleanResult>::finished, this, [this, watcher, cat, id] {
        const Cleaners::CleanResult r = watcher->result();
        watcher->deleteLater();
        cat->setCleaned(r);
        m_cleaning.clear();
        Q_EMIT cleaningChanged();
        Q_EMIT cleaned(id, r.ok, r.freed, r.count, r.message);
        updateVolumes();
        // measured again, except what needs the password: what went is
        // already off the list, and reading again could ask once more
        if (!cat->admin()) scanCategory(id);
        // a clean-up that moved things to the Trash filled it
        if (cat->action() == u"trash"_s) scanCategory(u"trash"_s);
        startNextClean();
    });
    watcher->setFuture(QtConcurrent::run([id, items, options] { return Cleaners::clean(id, items, options); }));
}

void Storage::setTimelineLimits(const QString &config, const QVariantMap &limits)
{
    auto *watcher = new QFutureWatcher<Cleaners::CleanResult>(this);
    connect(watcher, &QFutureWatcher<Cleaners::CleanResult>::finished, this, [this, watcher, config] {
        const Cleaners::CleanResult r = watcher->result();
        watcher->deleteLater();
        Q_EMIT limitsChanged(config, r.ok, r.message);
        if (r.ok && !m_extra.value(u"snapshots"_s).value(u"elevated"_s).toBool()) scanCategory(u"snapshots"_s);
    });
    watcher->setFuture(QtConcurrent::run([config, limits] { return Cleaners::setTimelineLimits(config, limits); }));
}

void Storage::runRulesNow()
{
    auto *watcher = new QFutureWatcher<AutoReport>(this);
    connect(watcher, &QFutureWatcher<AutoReport>::finished, this, [this, watcher] {
        const AutoReport r = watcher->result();
        watcher->deleteLater();
        m_config->set(u"State/LastRun"_s, QDateTime::currentSecsSinceEpoch());
        m_config->set(u"State/LastFreed"_s, r.freed);
        Q_EMIT rulesDone(r.freed, r.done, r.errors);
        updateVolumes();
        for (const QString &id : {u"trash"_s, u"caches"_s, u"thumbnails"_s, u"downloads"_s}) scanCategory(id);
    });
    watcher->setFuture(QtConcurrent::run([] { return AutoClean::applyRules(); }));
}

void Storage::showInFiles(const QString &path)
{
    m_lastShown = path;
    Q_EMIT lastShownChanged();
    // tests only write down what would be shown
    if (Paths::testMode()) return;
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.FileManager1"_s, u"/org/freedesktop/FileManager1"_s,
                                                      u"org.freedesktop.FileManager1"_s, u"ShowItems"_s);
    msg << QStringList{QUrl::fromLocalFile(path).toString()} << QString();
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    if (reply.type() == QDBusMessage::ErrorMessage) QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).absolutePath()));
}
