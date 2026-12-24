/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "system.h"
#include "clocksource.h"
#include "config.h"
#include "testhooks.h"

#include <KColorSchemeManager>
#include <KColorSchemeModel>
#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QAbstractItemModel>
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QWindow>

#include <sys/timerfd.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>

using namespace Qt::StringLiterals;

namespace
{
const QString kNotifications = u"org.freedesktop.Notifications"_s;
const QString kNotificationsPath = u"/org/freedesktop/Notifications"_s;

KSharedConfigPtr notifyConfig()
{
    return KSharedConfig::openConfig(u"plasmanotifyrc"_s, KConfig::SimpleConfig);
}
}

System::System(bool background, QObject *parent)
    : QObject(parent)
    , m_background(background)
    , m_startsHidden(background)
    , m_muted(!TEST_ENV("REBREEZE_CLOCK_MUTE").isEmpty() || ClockSource::instance()->fake())
{
    // waking the computer needs the capability; try it once
    int fd = timerfd_create(CLOCK_REALTIME_ALARM, TFD_CLOEXEC | TFD_NONBLOCK);
    m_canWake = fd >= 0;
    // the test clock is not the real one: no timer on it
    if (!ClockSource::instance()->fake()) {
        if (fd < 0) fd = timerfd_create(CLOCK_REALTIME, TFD_CLOEXEC | TFD_NONBLOCK);
        m_timerFd = fd;
        if (m_timerFd >= 0) {
            m_notifier = new QSocketNotifier(m_timerFd, QSocketNotifier::Read, this);
            connect(m_notifier, &QSocketNotifier::activated, this, &System::wakeFired);
        }
    } else if (fd >= 0) {
        ::close(fd);
    }

    auto bus = QDBusConnection::sessionBus();
    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"ActionInvoked"_s, this, SLOT(onActionInvoked(uint, QString)));
    bus.connect(kNotifications, kNotificationsPath, kNotifications, u"NotificationClosed"_s, this, SLOT(onClosed(uint, uint)));

    m_watcher = KConfigWatcher::create(notifyConfig());
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, &System::readDoNotDisturb);
    // its end passes without a change of the file
    connect(ClockSource::instance(), &ClockSource::tick, this, [this] {
        static int n = 0;
        if (++n % 30 == 0 || ClockSource::instance()->fake()) readDoNotDisturb();
    });
    readDoNotDisturb();
}

System::~System()
{
    if (m_timerFd >= 0) ::close(m_timerFd);
}

bool System::backgroundInstalled() const
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return QFile::exists(config + u"/systemd/user/rebreeze-clock.service"_s) || QFile::exists(config + u"/autostart/org.kde.rebreeze.clock.desktop"_s);
}

void System::setPlaying(const QString &v)
{
    if (v == m_playing) return;
    m_playing = v;
    Q_EMIT playingChanged();
}

// ---- do not disturb ---------------------------------------------------------------

void System::readDoNotDisturb()
{
    notifyConfig()->reparseConfiguration();
    const QDateTime until = notifyConfig()->group(u"DoNotDisturb"_s).readEntry("Until", QDateTime());
    const bool on = until.isValid() && until.toMSecsSinceEpoch() > ClockSource::instance()->nowMs();
    if (on == m_dnd) return;
    m_dnd = on;
    Q_EMIT doNotDisturbChanged();
}

// ---- sounds -----------------------------------------------------------------------

QVariantList System::sounds() const
{
    QVariantList out;
    QStringList seen;
    const QStringList roots = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"sounds"_s, QStandardPaths::LocateDirectory);
    for (const QString &root : roots) {
        const QDir themes(root);
        for (const QString &theme : themes.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            const QDir dir(root + u'/' + theme + u"/stereo"_s);
            for (const QFileInfo &f : dir.entryInfoList({u"*.oga"_s, u"*.ogg"_s, u"*.wav"_s, u"*.flac"_s}, QDir::Files, QDir::Name)) {
                const QString key = theme + u'/' + f.completeBaseName();
                if (seen.contains(key)) continue;
                seen << key;
                out << QVariantMap{{u"name"_s, soundName(f.absoluteFilePath())}, {u"path"_s, f.absoluteFilePath()}};
            }
        }
    }
    return out;
}

QString System::soundName(const QString &path) const
{
    if (path.isEmpty()) return i18n("Default alarm sound");
    const QFileInfo f(path);
    QString name = f.completeBaseName();
    name.replace(u'-', u' ').replace(u'_', u' ');
    if (!name.isEmpty()) name[0] = name.at(0).toUpper();
    // sounds/<theme>/stereo/<name>.oga: the theme in brackets
    const QString theme = f.dir().dirName() == u"stereo" ? QFileInfo(f.dir().absolutePath()).dir().dirName() : QString();
    if (!theme.isEmpty() && theme != u"freedesktop") {
        QString t = theme;
        t[0] = t.at(0).toUpper();
        return i18nc("a sound and its sound theme", "%1 (%2)", name, t);
    }
    return name;
}

QString System::resolveSound(const QString &path) const
{
    if (!path.isEmpty() && QFile::exists(path)) return path;
    const QString def = Config::instance()->defaultSound();
    if (!def.isEmpty() && QFile::exists(def)) return def;
    for (const QString theme : {u"ocean"_s, u"freedesktop"_s}) {
        const QString f = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"sounds/%1/stereo/alarm-clock-elapsed.oga"_s.arg(theme));
        if (!f.isEmpty()) return f;
    }
    return {};
}

QString System::themeSound(const QString &name) const
{
    for (const QString theme : {u"ocean"_s, u"freedesktop"_s}) {
        for (const QString ext : {u"oga"_s, u"ogg"_s, u"wav"_s}) {
            const QString f = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"sounds/%1/stereo/%2.%3"_s.arg(theme, name, ext));
            if (!f.isEmpty()) return f;
        }
    }
    return {};
}

QString System::soundUrl(const QString &path) const
{
    const QString f = resolveSound(path);
    return f.isEmpty() ? QString() : QUrl::fromLocalFile(f).toString();
}

// ---- notifications ----------------------------------------------------------------

uint System::notify(const QString &summary, const QString &body, const QString &icon, const QStringList &actions, int urgency, bool resident,
                    uint replaces)
{
    QVariantMap hints{{u"urgency"_s, QVariant::fromValue(uchar(std::clamp(urgency, 0, 2)))},
                      {u"desktop-entry"_s, u"org.kde.rebreeze.clock"_s},
                      // the clock plays its own sound
                      {u"suppress-sound"_s, true}};
    if (resident) hints.insert(u"resident"_s, true);
    QDBusMessage msg = QDBusMessage::createMethodCall(kNotifications, kNotificationsPath, kNotifications, u"Notify"_s);
    msg << i18n("Clock") << replaces << icon << summary << body << actions << hints << (resident ? 0 : -1);
    // a running server or none: never start one (a bus without one, as in
    // the tests, would wait for Plasma to come up)
    msg.setAutoStartService(false);
    const QDBusReply<uint> reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 2000);
    if (reply.isValid()) return reply.value();
    // no notification server (tests without one): an id all the same
    return 1000000 + ++m_fakeId;
}

void System::closeNotification(uint id)
{
    if (id == 0) return;
    QDBusMessage msg = QDBusMessage::createMethodCall(kNotifications, kNotificationsPath, kNotifications, u"CloseNotification"_s);
    msg << id;
    msg.setAutoStartService(false);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void System::onActionInvoked(uint id, const QString &action)
{
    Q_EMIT notificationAction(id, action);
}

void System::onClosed(uint id, uint reason)
{
    Q_UNUSED(reason)
    Q_EMIT notificationClosed(id);
}

void System::copy(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

QString System::clipboard() const
{
    return QGuiApplication::clipboard()->text();
}

// ---- theme ------------------------------------------------------------------------

void System::applyTheme(const QString &theme)
{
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
}

// ---- windows ----------------------------------------------------------------------

void System::runKWinScript(const QString &code)
{
    // a short script for KWin: load, run, unload again
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QString name = u"rebreeze-clock-%1-%2"_s.arg(QCoreApplication::applicationPid()).arg(++m_scriptCount);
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

void System::keepAbove(QWindow *window, bool above)
{
    if (!window) return;
    if (QGuiApplication::platformName() == u"xcb"_s) {
        window->setFlag(Qt::WindowStaysOnTopHint, above);
        return;
    }
    // Wayland: the window by its title, in this process
    QString title = window->title();
    title.replace(u'\\', u"\\\\"_s).replace(u'"', u"\\\""_s);
    runKWinScript(uR"((function () {
    for (const w of workspace.windowList()) {
        if (w.pid === %1 && w.caption === "%2") { w.keepAbove = %3; w.onAllDesktops = %3; }
    }
})();)"_s.arg(QCoreApplication::applicationPid())
                      .arg(title, above ? u"true"_s : u"false"_s));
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

// ---- wake-up timer ----------------------------------------------------------------

void System::arm(const QList<qint64> &dues)
{
    qint64 next = 0;
    for (qint64 d : dues)
        if (d > 0 && (next == 0 || d < next)) next = d;
    m_wakeAt = next;
    if (m_timerFd < 0) return;
    itimerspec spec{};
    // absolute on the wall clock: right also after sleep; 0 disarms
    if (next > 0) {
        spec.it_value.tv_sec = next / 1000;
        spec.it_value.tv_nsec = (next % 1000) * 1000000;
    }
    timerfd_settime(m_timerFd, next > 0 ? TFD_TIMER_ABSTIME | TFD_TIMER_CANCEL_ON_SET : 0, &spec, nullptr);
}

void System::wakeFired()
{
    uint64_t n = 0;
    // ECANCELED: the clock was set; either way, check everything
    if (::read(m_timerFd, &n, sizeof n) < 0 && errno != ECANCELED && errno != EAGAIN) return;
    ClockSource::instance()->notifyJumped();
}

// ---- one instance -----------------------------------------------------------------

void Instance::activate(const QString &token, const QString &page)
{
    if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
    Q_EMIT activateRequested(page);
}

void Instance::background()
{
    Q_EMIT backgroundRequested();
}
