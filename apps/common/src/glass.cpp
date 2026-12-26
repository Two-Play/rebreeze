/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"

#include <KConfig>
#include <KConfigGroup>
#include <KWindowEffects>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QPainterPath>
#include <QQuickStyle>
#include <QRegion>
#include <QPlatformSurfaceEvent>
#include <QStandardPaths>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QTimer>

#include <climits>

using namespace Qt::StringLiterals;

namespace
{
const char *kGroup = "Glass";
const QString kObjectPath = u"/org/kde/rebreeze/Glass"_s;

QString appletsrc()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/plasma-org.kde.plasma.desktop-appletsrc"_s;
}

// "Image" of Plasma's picture wallpaper: a file, or a wallpaper package
// (a folder with contents/images/<width>x<height>.<ext>)
QUrl resolveWallpaper(QString image)
{
    if (image.startsWith(u"file://"_s)) image = QUrl(image).toLocalFile();
    if (image.isEmpty()) return {};
    const QFileInfo info(image);
    if (info.isFile()) return QUrl::fromLocalFile(info.absoluteFilePath());
    if (!info.isDir()) return {};
    // the largest picture of the package (it is blurred anyway)
    const QDir images(image + u"/contents/images"_s);
    QString best;
    qint64 bestPixels = -1;
    for (const QFileInfo &f : images.entryInfoList(QDir::Files)) {
        const QStringList wh = f.baseName().split(u'x');
        const qint64 pixels = wh.size() == 2 ? wh[0].toLongLong() * wh[1].toLongLong() : 0;
        if (pixels > bestPixels) {
            bestPixels = pixels;
            best = f.absoluteFilePath();
        }
    }
    return best.isEmpty() ? QUrl() : QUrl::fromLocalFile(best);
}

// tells the app (its D-Bus name and process id are filled in) where KWin
// has its windows; sent again when a window moves, changes its size or
// screen, and when the activity or the screens change
const char16_t *kScript = uR"((function () {
const pid = %1, service = "%2";
function line(w) {
    const c = w.clientGeometry, o = w.output, g = o.geometry;
    return [Math.round(c.x), Math.round(c.y), Math.round(c.width), Math.round(c.height),
            workspace.screens.indexOf(o), g.x, g.y, g.width, g.height, workspace.currentActivity].join(" ");
}
function send() {
    const lines = workspace.windowList().filter(w => w.pid === pid && !w.deleted && w.output).map(line);
    callDBus(service, "%3", "org.kde.rebreeze.Glass", "place", lines.join("\n"));
}
function watch(w) {
    if (w.pid !== pid) return;
    w.frameGeometryChanged.connect(send);
    w.outputChanged.connect(send);
    send();
}
workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
workspace.windowRemoved.connect(w => { if (w.pid === pid) send(); });
workspace.currentActivityChanged.connect(send);
workspace.screensChanged.connect(send);
})();
)";

void registerTypes()
{
    // see-through windows need an alpha channel, also inside KWin's frame;
    // only possible before the first window
    QQuickWindow::setDefaultAlphaBuffer(true);
    qmlRegisterSingletonType<Glass>("ReBreeze.Ui.Native", 1, 0, "Glass", [](QQmlEngine *, QJSEngine *) -> QObject * {
        QQmlEngine::setObjectOwnership(Glass::self(), QQmlEngine::CppOwnership);
        return Glass::self();
    });
    qmlRegisterType<WindowGlass>("ReBreeze.Ui.Native", 1, 0, "GlassRequest");
}
}
// every app that has ReBreeze.Ui gets the types, no call needed
Q_COREAPP_STARTUP_FUNCTION(registerTypes)

Glass *Glass::self()
{
    static Glass *glass = new Glass(QCoreApplication::instance());
    return glass;
}

Glass::Glass(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreezerc"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    // switched in another ReBreeze app: follow at once
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
        if (group.name() == QLatin1String(kGroup) || group.name() == QLatin1String("Windows")
            || group.name() == QLatin1String("Apps")) Q_EMIT changed();
    });
    // a new wallpaper: Plasma writes its file anew
    m_fileWatcher = new QFileSystemWatcher(this);
    connect(m_fileWatcher, &QFileSystemWatcher::fileChanged, this, [this] {
        QTimer::singleShot(200, this, [this] {
            if (!m_fileWatcher->files().contains(appletsrc()) && QFile::exists(appletsrc())) m_fileWatcher->addPath(appletsrc());
            readWallpapers();
            if (!m_lastPlace.isEmpty()) place(m_lastPlace);
            Q_EMIT wallpapersChanged();
        });
    });
    if (QFile::exists(appletsrc())) m_fileWatcher->addPath(appletsrc());
    readWallpapers();
    connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, &Glass::stopScript);
}

void Glass::readWallpapers()
{
    m_wallpapers.clear();
    KConfig config(appletsrc(), KConfig::SimpleConfig);
    const KConfigGroup containments = config.group(u"Containments"_s);
    for (const QString &id : containments.groupList()) {
        const KConfigGroup c = containments.group(id);
        const QString plugin = c.readEntry("plugin");
        if (plugin != u"org.kde.plasma.folder"_s && plugin != u"org.kde.desktopcontainment"_s) continue;
        if (c.readEntry("wallpaperplugin") != u"org.kde.image"_s) continue;
        const QUrl url = resolveWallpaper(c.group(u"Wallpaper"_s).group(u"org.kde.image"_s).group(u"General"_s).readEntry("Image"));
        if (!url.isEmpty()) m_wallpapers.insert(QString::number(c.readEntry("lastScreen", 0)) + u'|' + c.readEntry("activityId"), url);
    }
}

QUrl Glass::wallpaper(int screen, const QString &activity) const
{
    const QString key = QString::number(screen) + u'|' + activity;
    if (m_wallpapers.contains(key)) return m_wallpapers.value(key);
    // another activity, or no activities: any desktop of that screen
    const QString prefix = QString::number(screen) + u'|';
    for (auto it = m_wallpapers.cbegin(); it != m_wallpapers.cend(); ++it) {
        if (it.key().startsWith(prefix)) return it.value();
    }
    return {};
}

void Glass::addWindow(WindowGlass *window)
{
    m_windows.append(window);
    startScript();
}

void Glass::removeWindow(WindowGlass *window)
{
    m_windows.removeAll(window);
}

namespace
{
// the process ids whose KWin script may be loaded: a script of a process
// that crashed stays loaded in KWin, so the next start unloads those
QString scriptRegistry()
{
    return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u"/rebreeze-glass-scripts"_s;
}

QStringList registeredPids()
{
    QFile f(scriptRegistry());
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.readAll()).split(u'\n', Qt::SkipEmptyParts);
}

void writeRegisteredPids(const QStringList &pids)
{
    QFile f(scriptRegistry());
    if (pids.isEmpty()) {
        f.remove();
        return;
    }
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(pids.join(u'\n').toUtf8());
}

QDBusMessage scriptingCall(const QString &method)
{
    return QDBusMessage::createMethodCall(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s, method);
}
}

void Glass::startScript()
{
    if (m_starting || !m_scriptName.isEmpty() || QGuiApplication::platformName() != u"wayland"_s) return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;
    bus.registerObject(kObjectPath, this, QDBusConnection::ExportScriptableSlots);
    const qint64 ownPid = QCoreApplication::applicationPid();
    const QString name = u"rebreeze-glass-%1"_s.arg(ownPid);
    // scripts of processes that no longer exist (a crash never unloaded them)
    QStringList alive;
    for (const QString &pid : registeredPids()) {
        if (pid.toLongLong() == ownPid) continue;
        if (QFileInfo::exists(u"/proc/"_s + pid)) alive << pid;
        else bus.asyncCall(scriptingCall(u"unloadScript"_s) << u"rebreeze-glass-%1"_s.arg(pid));
    }
    const QString path = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u'/' + name + u".js"_s;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(QString::fromUtf16(kScript).arg(ownPid).arg(bus.baseService(), kObjectPath).toUtf8());
    f.close();
    // asynchronous: the window is not held up by KWin; the name counts as
    // ours only once KWin has loaded the script. A script left over from an
    // earlier run with the same process id is unloaded first, and only when
    // KWin has answered that is ours loaded (else the unload could come
    // after the load and remove the new script)
    m_starting = true;
    auto *unloading = new QDBusPendingCallWatcher(bus.asyncCall(scriptingCall(u"unloadScript"_s) << name), this);
    connect(unloading, &QDBusPendingCallWatcher::finished, this, [this, unloading, path, name, alive, ownPid] {
        unloading->deleteLater();
        QDBusConnection bus = QDBusConnection::sessionBus();
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(scriptingCall(u"loadScript"_s) << path << name), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, path, name, alive, ownPid] {
            watcher->deleteLater();
            m_starting = false;
            const QDBusPendingReply<int> id = *watcher;
            if (id.isError() || id.value() < 0) {
                QFile::remove(path);
                writeRegisteredPids(alive);
                return;
            }
            m_scriptName = name;
            writeRegisteredPids(alive + QStringList{QString::number(ownPid)});
            auto *running = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(
                u"org.kde.KWin"_s, u"/Scripting/Script%1"_s.arg(id.value()), u"org.kde.kwin.Script"_s, u"run"_s)), this);
            // KWin reads the file only when the script runs
            connect(running, &QDBusPendingCallWatcher::finished, this, [running, path] {
                QFile::remove(path);
                running->deleteLater();
            });
        });
    });
}

void Glass::stopScript()
{
    if (m_scriptName.isEmpty()) return;
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
    scripting.call(u"unloadScript"_s, m_scriptName);
    m_scriptName.clear();
    QStringList pids = registeredPids();
    pids.removeAll(QString::number(QCoreApplication::applicationPid()));
    writeRegisteredPids(pids);
}

void Glass::place(const QString &windows)
{
    m_lastPlace = windows;
    QList<WindowGlass *> open;
    for (const auto &w : std::as_const(m_windows)) {
        if (w && w->window() && w->window()->isVisible()) open.append(w);
    }
    const QStringList lines = windows.split(u'\n', Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QStringList p = line.split(u' ');
        if (p.size() < 9) continue;
        const QRect client(p[0].toInt(), p[1].toInt(), p[2].toInt(), p[3].toInt());
        const QRect screen(p[5].toInt(), p[6].toInt(), p[7].toInt(), p[8].toInt());
        const QUrl url = wallpaper(p[4].toInt(), p.value(9));
        // the app's window of that size (KWin knows no Qt window), the
        // nearest one to where it was if there are several
        WindowGlass *match = nullptr;
        int best = INT_MAX;
        for (WindowGlass *w : std::as_const(open)) {
            const QSize s = w->window()->size();
            if (qAbs(s.width() - client.width()) > 2 || qAbs(s.height() - client.height()) > 2) continue;
            const int d = (w->offset() + QPoint() - (client.topLeft() - screen.topLeft())).manhattanLength();
            if (d < best) {
                best = d;
                match = w;
            }
        }
        // while a window is being resized its size may lag behind
        // (only when KWin reports exactly one window: else it may be another one)
        if (!match && open.size() == 1 && lines.size() == 1) match = open.first();
        if (!match) continue;
        open.removeAll(match);
        match->setPlace(client, screen, url);
    }
}

bool Glass::transparency() const
{
    return m_config->group(QLatin1String(kGroup)).readEntry("Transparency", true);
}

void Glass::setTransparency(bool on)
{
    if (on == transparency()) return;
    // Notify: the other ReBreeze apps hear it through their watcher
    m_config->group(QLatin1String(kGroup)).writeEntry("Transparency", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

bool Glass::blur() const
{
    return m_config->group(QLatin1String(kGroup)).readEntry("Blur", true);
}

void Glass::setBlur(bool on)
{
    if (on == blur()) return;
    m_config->group(QLatin1String(kGroup)).writeEntry("Blur", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

int Glass::blurStrength() const
{
    return qBound(0, m_config->group(QLatin1String(kGroup)).readEntry("BlurStrength", 67), 100);
}

void Glass::setBlurStrength(int strength)
{
    strength = qBound(0, strength, 100);
    if (strength == blurStrength()) return;
    m_config->group(QLatin1String(kGroup)).writeEntry("BlurStrength", strength, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

bool Glass::rounded() const
{
    return m_config->group(u"Windows"_s).readEntry("RoundedCorners", true);
}

void Glass::setRounded(bool on)
{
    if (on == rounded()) return;
    m_config->group(u"Windows"_s).writeEntry("RoundedCorners", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

int Glass::cornerRadius() const
{
    return rounded() ? qBound(0, m_config->group(u"Windows"_s).readEntry("CornerRadius", 12), 32) : 0;
}

bool Glass::systemControls() const
{
    return m_config->group(u"Apps"_s).readEntry("SystemControls", false);
}

void Glass::setSystemControls(bool on)
{
    if (on == systemControls()) return;
    m_config->group(u"Apps"_s).writeEntry("SystemControls", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

// the registration of the QML module ReBreeze.Style (libReBreezeStyle)
extern void qml_register_types_ReBreeze_Style();

void Glass::applyControlStyle()
{
    // the style's library has to be loaded with this one: its QML files are
    // in it. Naming a function of it keeps the linker from dropping it.
    static const volatile auto styleModule = &qml_register_types_ReBreeze_Style;
    Q_UNUSED(styleModule)
    if (!qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) return;
    // ReBreeze.Style: KDE's desktop style with soft hover fills, own text
    // fields and sliders and native lists
    const bool system = KSharedConfig::openConfig(u"rebreezerc"_s)->group(u"Apps"_s).readEntry("SystemControls", false);
    QQuickStyle::setStyle(system ? u"org.kde.desktop"_s : u"ReBreeze.Style"_s);
}

void Glass::setEnabled(bool on)
{
    if (on == enabled()) return;
    KConfigGroup group = m_config->group(QLatin1String(kGroup));
    group.writeEntry("Transparency", on, KConfig::Notify);
    group.writeEntry("Blur", on, KConfig::Notify);
    m_config->sync();
    Q_EMIT changed();
}

bool Glass::available() const
{
    return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
}

void Glass::use()
{
    if (m_used) return;
    m_used = true;
    Q_EMIT changed();
}

// ---- one window ----------------------------------------------------------

WindowGlass::WindowGlass(QObject *parent)
    : QObject(parent)
{
    Glass::self()->use();
    Glass::self()->addWindow(this);
    connect(Glass::self(), &Glass::changed, this, [this] {
        apply();
        Q_EMIT placeChanged();
    });
}

WindowGlass::~WindowGlass()
{
    Glass::self()->removeWindow(this);
    if (m_window) m_window->removeEventFilter(this);
}

bool WindowGlass::mica() const
{
    return m_enabled && Glass::self()->blurActive() && m_wallpaper.isValid() && m_screen.isValid();
}

void WindowGlass::setPlace(const QRect &client, const QRect &screen, const QUrl &wallpaper)
{
    if (client == m_client && screen == m_screen && wallpaper == m_wallpaper) return;
    const bool wasMica = mica();
    m_client = client;
    m_screen = screen;
    m_wallpaper = wallpaper;
    if (wasMica != mica()) apply();
    Q_EMIT placeChanged();
}

void WindowGlass::setWindow(QWindow *window)
{
    if (window == m_window) return;
    if (m_window) m_window->removeEventFilter(this);
    m_window = window;
    // a new surface (shown again, another frame) has to ask KWin again
    if (m_window) m_window->installEventFilter(this);
    apply();
    Q_EMIT windowChanged();
}

void WindowGlass::setEnabled(bool on)
{
    if (on == m_enabled) return;
    m_enabled = on;
    apply();
    Q_EMIT enabledChanged();
}

void WindowGlass::setRadius(int radius)
{
    if (radius == m_radius) return;
    m_radius = radius;
    apply();
    Q_EMIT radiusChanged();
}

// the window's shape: its size with the corners cut off
static QRegion rounded(const QSize &size, int radius)
{
    if (radius <= 0 || size.isEmpty()) return {};
    QPainterPath path;
    path.addRoundedRect(QRectF(QPointF(), QSizeF(size)), radius, radius);
    return QRegion(path.toFillPolygon().toPolygon());
}

void WindowGlass::apply()
{
    if (!m_window) return;
    // with Mica the window draws the wallpaper itself, KWin only blurs
    // the desktop behind while no wallpaper or position is known
    KWindowEffects::enableBlurBehind(m_window, m_enabled && Glass::self()->blurActive() && !mica(),
                                     rounded(m_window->size(), m_radius));
}

bool WindowGlass::eventFilter(QObject *watched, QEvent *event)
{
    const bool surface = event->type() == QEvent::PlatformSurface
        && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() == QPlatformSurfaceEvent::SurfaceCreated;
    if (watched == m_window && (surface || event->type() == QEvent::Show || (m_radius > 0 && event->type() == QEvent::Resize))) {
        QTimer::singleShot(0, this, &WindowGlass::apply);
    }
    return QObject::eventFilter(watched, event);
}
