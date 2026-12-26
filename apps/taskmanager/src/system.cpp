/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "system.h"
#include "async.h"
#include "gpuprocs.h"
#include "hardware.h"
#include "processmodel.h"
#include "sensors.h"

#include <KConfigGroup>
#include <KFormat>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusServiceWatcher>
#include <QClipboard>
#include <QDBusMessage>
#include <QDesktopServices>
#include <QUrl>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QKeySequence>
#include <QLineF>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QQuickWindow>
#include <QWindow>

#include <sched.h>
#include <sys/syscall.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QString kWatcherService = u"org.kde.rebreeze.taskmanager.watcher"_s;
const QString kDesktopFile = u"org.kde.rebreeze.taskmanager.desktop"_s;

KConfigGroup settings()
{
    return KSharedConfig::openConfig(u"rebreeze-taskmanagerrc"_s)->group(u"General"_s);
}

KConfigGroup performanceSettings()
{
    return KSharedConfig::openConfig(u"rebreeze-taskmanagerrc"_s)->group(u"Performance"_s);
}

QString colorKey(const QString &category)
{
    return u"Color-"_s + category;
}

QVariantList push(QVariantList list, double value, int length)
{
    list << value;
    while (list.size() > length) list.removeFirst();
    return list;
}
}

System::System(QObject *parent)
    : QObject(parent)
    , m_model(new ProcessModel(this))
    , m_hardware(new Hardware(60, this))
    , m_sensors(new Sensors(60, this))
    , m_gpu(new GpuProcesses(this))
{
    m_scanner.setDiskRates(true);
    m_cpuName = m_sensors->cpuInfo().value(u"model"_s).toString();
    for (int i = 0; i < historyLength(); ++i) {
        m_cpuHistory << 0.0;
        m_memHistory << 0.0;
    }
    connect(&m_timer, &QTimer::timeout, this, &System::sample);
    m_timer.start(interval());
    sample();
    // the first CPU shares need two readings
    QTimer::singleShot(400, this, &System::sample);

    // the watcher may start or end while the window is open
    auto *watch = new QDBusServiceWatcher(kWatcherService, QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watch, &QDBusServiceWatcher::serviceOwnerChanged, this, &System::checkWatcher);
    checkWatcher();
}

void System::checkWatcher()
{
    const bool running = QDBusConnection::sessionBus().interface()->isServiceRegistered(kWatcherService);
    if (running != m_watcherRunning) {
        m_watcherRunning = running;
        Q_EMIT watcherChanged();
    }
}

void System::sample()
{
    QList<Proc> procs = m_scanner.scan();
    m_gpu->update(procs, interval());
    m_model->update(procs);
    m_hardware->sample();
    m_sensors->sample(m_hardware->gpus());
    m_threads = 0;
    for (const Proc &p : std::as_const(procs)) m_threads += p.threads;
    // open files ("handles"): a folder per process, so only every few seconds
    if (m_handleTick++ % 5 == 0) {
        int handles = 0;
        for (const Proc &p : std::as_const(procs)) {
            QDir fd(u"/proc/"_s + QString::number(p.pid) + u"/fd"_s);
            handles += int(fd.entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System).size());
        }
        m_handles = handles;
    }
    m_mem = readMemInfo();
    m_cpu = m_scanner.cpuTotal();
    m_cpuHistory = push(m_cpuHistory, m_cpu, historyLength());
    m_memHistory = push(m_memHistory, m_mem.percent(), historyLength());
    m_cores.clear();
    for (double c : m_scanner.cpuCores()) m_cores << c;
    Q_EMIT updated();
}

void System::setPaused(bool p)
{
    if (m_paused == p) return;
    m_paused = p;
    if (p || m_hidden) m_timer.stop();
    else m_timer.start(interval());
    Q_EMIT pausedChanged();
}

void System::setHidden(bool h)
{
    if (m_hidden == h) return;
    m_hidden = h;
    if (h) {
        m_timer.stop();
    } else if (!m_paused) {
        // back in view: current numbers at once, then on as before
        sample();
        m_timer.start(interval());
    }
    Q_EMIT hiddenChanged();
}

QString System::uptime() const
{
    QFile f(u"/proc/uptime"_s);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const qint64 s = qint64(f.readAll().split(' ').value(0).toDouble());
    const QString time = u"%1:%2:%3"_s.arg(s / 3600 % 24, 2, 10, u'0').arg(s / 60 % 60, 2, 10, u'0').arg(s % 60, 2, 10, u'0');
    return s >= 86400 ? i18ncp("uptime", "%1 day, %2", "%1 days, %2", s / 86400, time) : time;
}

int System::interval() const
{
    return std::clamp(settings().readEntry("Interval", 1500), 500, 10000);
}

void System::setInterval(int ms)
{
    settings().writeEntry("Interval", ms);
    settings().sync();
    if (!m_paused && !m_hidden) m_timer.start(interval());
    Q_EMIT settingsChanged();
}

bool System::alwaysOnTop() const
{
    return settings().readEntry("AlwaysOnTop", false);
}

void System::setAlwaysOnTop(bool on)
{
    settings().writeEntry("AlwaysOnTop", on);
    settings().sync();
    Q_EMIT settingsChanged();
}

bool System::warnEnabled() const
{
    return settings().readEntry("WarnEnabled", true);
}

void System::setWarnEnabled(bool on)
{
    settings().writeEntry("WarnEnabled", on);
    settings().sync();
    // the watcher reads the file on every check and ends itself when off
    if (on) startWatcher();
    Q_EMIT settingsChanged();
}

bool System::sidebarCollapsed() const
{
    return settings().readEntry("SidebarCollapsed", false);
}

void System::setSidebarCollapsed(bool on)
{
    settings().writeEntry("SidebarCollapsed", on);
    settings().sync();
    Q_EMIT settingsChanged();
}

QStringList System::processColumns() const
{
    return settings().readEntry("ProcessColumns", QStringList());
}

void System::setProcessColumns(const QStringList &columns)
{
    if (columns == processColumns()) return;
    settings().writeEntry("ProcessColumns", columns);
    settings().sync();
    Q_EMIT settingsChanged();
}

void System::copyText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

void System::showInFolder(const QString &path)
{
    const QUrl url = QUrl::fromLocalFile(path);
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.FileManager1"_s, u"/org/freedesktop/FileManager1"_s,
                                                      u"org.freedesktop.FileManager1"_s, u"ShowItems"_s);
    msg << QStringList{url.toString()} << QString();
    // no answer or an error (no file manager): open the folder instead
    Async::call(
        this, QDBusConnection::sessionBus(), msg,
        [path](const Async::Reply &reply) {
            if (!reply.ok) QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).absolutePath()));
        },
        3000);
}

bool System::launchWatchEnabled() const
{
    return settings().readEntry("LaunchWatchEnabled", true);
}

void System::setLaunchWatchEnabled(bool on)
{
    settings().writeEntry("LaunchWatchEnabled", on);
    settings().sync();
    // the watcher reads the setting at every failed start
    if (on) startWatcher();
    Q_EMIT settingsChanged();
}

int System::warnThreshold() const
{
    return std::clamp(settings().readEntry("WarnThreshold", 90), 50, 99);
}

void System::setWarnThreshold(int percent)
{
    settings().writeEntry("WarnThreshold", percent);
    settings().sync();
    Q_EMIT settingsChanged();
}

QStringList System::defaultPerformanceOrder()
{
    return {u"cpu"_s, u"memory"_s, u"disk"_s, u"net"_s, u"gpu"_s, u"npu"_s, u"battery"_s, u"temp"_s, u"fan"_s};
}

QStringList System::performanceOrder() const
{
    // only known categories, each once; new or missing ones at the end
    const QStringList known = defaultPerformanceOrder();
    QStringList out;
    for (const QString &c : performanceSettings().readEntry("Order", QStringList())) {
        if (known.contains(c) && !out.contains(c)) out << c;
    }
    for (const QString &c : known) {
        if (!out.contains(c)) out << c;
    }
    return out;
}

void System::setPerformanceOrder(const QStringList &order)
{
    KConfigGroup g = performanceSettings();
    g.writeEntry("Order", order);
    // the default order needs no entry
    if (performanceOrder() == defaultPerformanceOrder()) g.deleteEntry("Order");
    g.sync();
    Q_EMIT performanceLayoutChanged();
}

QVariantMap System::graphColors() const
{
    QVariantMap out;
    const KConfigGroup g = performanceSettings();
    for (const QString &c : defaultPerformanceOrder()) {
        const QColor color(g.readEntry(colorKey(c), QString()));
        if (color.isValid()) out.insert(c, color.name());
    }
    return out;
}

void System::setGraphColor(const QString &category, const QVariant &value)
{
    if (!defaultPerformanceOrder().contains(category)) return;
    const QColor color = value.typeId() == QMetaType::QColor ? value.value<QColor>() : QColor(value.toString());
    KConfigGroup g = performanceSettings();
    if (color.isValid()) g.writeEntry(colorKey(category), color.name());
    else g.deleteEntry(colorKey(category));
    g.sync();
    Q_EMIT performanceLayoutChanged();
}

bool System::performanceCustomized() const
{
    return performanceOrder() != defaultPerformanceOrder() || !graphColors().isEmpty();
}

void System::resetPerformanceLayout()
{
    KConfigGroup g = performanceSettings();
    g.deleteGroup();
    g.sync();
    Q_EMIT performanceLayoutChanged();
}

bool System::processGpuAvailable() const
{
    return m_gpu->available();
}

QString System::formatBytes(double bytes) const
{
    return KFormat().formatByteSize(bytes, 1, KFormat::JEDECBinaryDialect);
}

void System::startWatcher()
{
    if ((!warnEnabled() && !launchWatchEnabled()) || m_watcherRunning) return;
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {u"--watch"_s});
}

static QKeySequence launchKeys()
{
    const KConfigGroup g = KSharedConfig::openConfig(u"kglobalshortcutsrc"_s)->group(u"services"_s).group(kDesktopFile);
    const QString keys = g.readEntry("_launch", QString());
    if (keys.isEmpty() || keys == u"none"_s) return {};
    return QKeySequence::fromString(keys.section(u'\t', 0, 0), QKeySequence::PortableText);
}

QString System::shortcut() const
{
    return launchKeys().toString(QKeySequence::NativeText);
}

bool System::defaultShortcut() const
{
    return launchKeys() == QKeySequence(Qt::CTRL | Qt::SHIFT | Qt::Key_Escape);
}

void System::registerShortcut()
{
    // component "<desktop file>" with the action "_launch" starts the app
    const QStringList id = {kDesktopFile, u"_launch"_s, i18n("Task Manager"), i18n("Launch")};
    const QList<int> keys = {QKeySequence(Qt::CTRL | Qt::SHIFT | Qt::Key_Escape)[0].toCombined()};
    const QDBusConnection bus = QDBusConnection::sessionBus();
    auto message = [](const QString &method) {
        return QDBusMessage::createMethodCall(u"org.kde.kglobalaccel"_s, u"/kglobalaccel"_s, u"org.kde.KGlobalAccel"_s, method);
    };
    QDBusMessage reg = message(u"doRegister"_s);
    reg << id;
    QDBusMessage set = message(u"setForeignShortcut"_s);
    set << id << QVariant::fromValue(keys);
    // in this order: register, then set the keys (whatever the first one
    // answers, as before), then note it down
    Async::call(
        this, bus, reg,
        [this, bus, set](const Async::Reply &) {
            Async::call(
                this, bus, set,
                [this](const Async::Reply &) {
                    KSharedConfig::openConfig(u"kglobalshortcutsrc"_s)->reparseConfiguration();
                    settings().writeEntry("ShortcutRegistered", true);
                    settings().sync();
                    Q_EMIT shortcutChanged();
                },
                5000);
        },
        5000);
}

void System::runKWinScript(const QString &code)
{
    // a short script for KWin: load, run, unload again
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QString name = u"rebreeze-taskmanager-%1-%2"_s.arg(QCoreApplication::applicationPid()).arg(++m_scriptCount);
    const QString path = dir + u'/' + name + u".js"_s;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(code.toUtf8());
    f.close();
    const QDBusConnection bus = QDBusConnection::sessionBus();
    auto scripting = [](const QString &method) {
        return QDBusMessage::createMethodCall(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s, method);
    };
    QDBusMessage load = scripting(u"loadScript"_s);
    load << path << name;
    Async::call(
        this, bus, load,
        [this, bus](const Async::Reply &reply) {
            const int id = reply.ok ? reply.value<int>() : -1;
            if (id < 0) return;
            Async::call(this, bus,
                        QDBusMessage::createMethodCall(u"org.kde.KWin"_s, u"/Scripting/Script%1"_s.arg(id), u"org.kde.kwin.Script"_s, u"run"_s),
                        [](const Async::Reply &) {}, 5000);
        },
        5000);
    QTimer::singleShot(1500, this, [this, bus, scripting, name, path] {
        QDBusMessage unload = scripting(u"unloadScript"_s);
        unload << name;
        Async::call(this, bus, unload, [](const Async::Reply &) {}, 5000);
        QFile::remove(path);
    });
}

void System::keepAbove(QWindow *window, bool above)
{
    if (!window) return;
    if (QGuiApplication::platformName() == u"xcb"_s) {
        window->setFlag(Qt::WindowStaysOnTopHint, above);
        window->show();
        return;
    }
    runKWinScript(uR"((function () {
    for (const w of workspace.windowList()) {
        if (w.pid === %1 && w.normalWindow) w.keepAbove = %2;
    }
})();)"_s.arg(QCoreApplication::applicationPid())
                      .arg(above ? u"true"_s : u"false"_s));
}

void System::activate(QWindow *window)
{
    if (!window) return;
    window->show();
    window->raise();
    window->requestActivate();
    if (QGuiApplication::platformName() == u"xcb"_s) return;
    // Wayland: KWin may refuse focus to an app that was not clicked; a
    // script may give it
    runKWinScript(uR"((function () {
    for (const w of workspace.windowList()) {
        if (w.pid === %1 && w.normalWindow) {
            w.minimized = false;
            workspace.activeWindow = w;
        }
    }
})();)"_s.arg(QCoreApplication::applicationPid()));
}

void System::openSettings(const QString &module)
{
    // installed next to this program (~/.local/bin is often not in the
    // session's PATH), else anywhere in PATH
    const QString besides = QCoreApplication::applicationDirPath() + u"/rebreeze-settings"_s;
    const QString settings = QFileInfo::exists(besides) ? besides : QStandardPaths::findExecutable(u"rebreeze-settings"_s);
    if (!settings.isEmpty()) {
        QProcess::startDetached(settings, {module});
    } else {
        QProcess::startDetached(u"systemsettings"_s, {module.startsWith(u'@') ? QString() : module});
    }
}

void Instance::activate(const QString &token)
{
    // the activation token of the second start lets this window take the focus
    if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
    Q_EMIT activateRequested();
}

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

void TestTools::drag(QWindow *window, const QPointF &from, const QPointF &to)
{
    if (!window) return;
    static quint64 time = 1000;
    auto send = [window](QEvent::Type type, const QPointF &at, Qt::MouseButtons buttons) {
        // the button that changed: none while moving
        const Qt::MouseButton button = type == QEvent::MouseMove ? Qt::NoButton : Qt::LeftButton;
        QMouseEvent e(type, at, window->mapToGlobal(at), button, buttons, Qt::NoModifier);
        // a real time step: handlers ignore moves without one
        e.setTimestamp(time += 16);
        QCoreApplication::sendEvent(window, &e);
    };
    send(QEvent::MouseButtonPress, from, Qt::LeftButton);
    // small steps, like a hand: a handler decides within its item
    const int steps = std::max(12, int(QLineF(from, to).length() / 4));
    for (int i = 1; i <= steps; ++i) {
        send(QEvent::MouseMove, from + (to - from) * i / steps, Qt::LeftButton);
        QCoreApplication::processEvents();
    }
    send(QEvent::MouseButtonRelease, to, Qt::NoButton);
}

void TestTools::key(QWindow *window, int key, int modifiers)
{
    if (!window) return;
    for (QEvent::Type type : {QEvent::KeyPress, QEvent::KeyRelease}) {
        QKeyEvent e(type, key, Qt::KeyboardModifiers(modifiers));
        QCoreApplication::sendEvent(window, &e);
    }
}

QString TestTools::configFile(const QString &name) const
{
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u'/' + name);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

QString TestTools::env(const QString &name) const
{
    return qEnvironmentVariable(name.toUtf8().constData());
}

QString TestTools::procState(int pid) const
{
    QFile f(u"/proc/%1/stat"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray stat = f.readAll();
    const int close = stat.lastIndexOf(')');
    return close < 0 || close + 2 >= stat.size() ? QString() : QString(QChar::fromLatin1(stat.at(close + 2)));
}

QString TestTools::readFile(const QString &path) const
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

int TestTools::pid() const
{
    return int(QCoreApplication::applicationPid());
}

QString TestTools::procField(int pid, int n) const
{
    QFile f(u"/proc/%1/stat"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray stat = f.readAll();
    const QList<QByteArray> fields = stat.mid(stat.lastIndexOf(')') + 2).trimmed().split(' ');
    return QString::fromLatin1(fields.value(n - 3));
}

int TestTools::schedPolicy(int pid) const
{
    return sched_getscheduler(pid);
}

int TestTools::ioClass(int pid) const
{
    const long v = syscall(SYS_ioprio_get, 1, pid);
    return v < 0 ? -1 : int(v >> 13);
}
#endif
