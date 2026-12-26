/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "desktop.h"

#include <KConfig>
#include <KConfigGroup>

#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDebug>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QKeyEvent>
#include <QLinearGradient>
#include <QMimeData>
#include <QPainter>
#include <QQuickWindow>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QWindow>

using namespace Qt::StringLiterals;

// the entry points QtTest uses: key and mouse events as if from the
// window system (shortcuts included); exported by QtGui for that
Q_GUI_EXPORT void qt_handleKeyEvent(QWindow *window, QEvent::Type t, int k, Qt::KeyboardModifiers mods, const QString &text, bool autorep, ushort count);
Q_GUI_EXPORT bool qt_sendShortcutOverrideEvent(QObject *o, ulong timestamp, int k, Qt::KeyboardModifiers mods, const QString &text, bool autorep,
                                               ushort count);
Q_GUI_EXPORT void qt_handleMouseEvent(QWindow *window, const QPointF &local, const QPointF &global, Qt::MouseButtons state, Qt::MouseButton button,
                                      QEvent::Type type, Qt::KeyboardModifiers mods, int timestamp);

namespace
{
const QString kService = u"org.kde.rebreeze.notes"_s;

QString jsString(QString s)
{
    s.replace(u'\\', u"\\\\"_s).replace(u'"', u"\\\""_s).replace(u'\n', u"\\n"_s);
    return u'"' + s + u'"';
}

QString shortcutFile()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/kglobalaccel/org.kde.rebreeze.notes.desktop"_s;
}
}

Desktop::Desktop(bool background, QObject *parent)
    : QObject(parent)
    , m_background(background)
{
}

Desktop::~Desktop()
{
    stop();
}

bool Desktop::wayland() const
{
    return QGuiApplication::platformName().startsWith(u"wayland"_s);
}

bool Desktop::autostart() const
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return QFile::exists(config + u"/systemd/user/rebreeze-notes.service"_s);
}

// ---- the KWin script ----------------------------------------------------------------------

void Desktop::start()
{
    if (!wayland()) return;
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
    if (!scripting.isValid()) return;
    const qint64 pid = QCoreApplication::applicationPid();
    m_scriptName = u"rebreeze-notes-%1"_s.arg(pid);
    m_scriptPath = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u'/' + m_scriptName + u".js"_s;
    const QString code = uR"((function () {
const PID = %1;
function send(kind, w, id) {
    const g = w.frameGeometry;
    callDBus("%2", "/Notes", "org.kde.rebreeze.Notes", "report", [kind, String(w.internalId), id,
        Math.round(g.x), Math.round(g.y), Math.round(g.width), Math.round(g.height),
        w.keepAbove ? 1 : 0, w.skipTaskbar ? 1 : 0, w.minimized ? 1 : 0, workspace.activeWindow === w ? 1 : 0].join("\n"));
}
const tracked = {}, waiting = {};
function track(w) {
    if (!w || w.pid !== PID || tracked[String(w.internalId)]) return;
    const m = /^rbnote:([A-Za-z0-9_.-]+):(-?\d+):(-?\d+):([01])(?:\s|$)/.exec(w.caption);
    if (!m) {
        // the title may come a moment later
        if (!waiting[String(w.internalId)]) {
            waiting[String(w.internalId)] = true;
            w.captionChanged.connect(function () { track(w); });
        }
        return;
    }
    tracked[String(w.internalId)] = true;
    w.skipTaskbar = true;
    w.skipPager = true;
    const x = parseInt(m[2]), y = parseInt(m[3]);
    if (!(x === -1 && y === -1)) {
        const g = w.frameGeometry;
        w.frameGeometry = { x: x, y: y, width: g.width, height: g.height };
    }
    w.keepAbove = m[4] === "1";
    send("added", w, m[1]);
    w.frameGeometryChanged.connect(function () { send("moved", w, ""); });
    if (w.keepAboveChanged) w.keepAboveChanged.connect(function () { send("moved", w, ""); });
}
workspace.windowAdded.connect(track);
console.info("rebreeze-notes: tracking windows of", PID);
workspace.windowActivated.connect(function (w) { if (w && w.pid === PID && w.skipTaskbar) send("moved", w, ""); });
})();)"_s.arg(pid)
                             .arg(kService);
    QFile f(m_scriptPath);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(code.toUtf8());
    f.close();
    scripting.call(u"unloadScript"_s, m_scriptName);
    const QDBusReply<int> id = scripting.call(u"loadScript"_s, m_scriptPath, m_scriptName);
    if (!id.isValid() || id.value() < 0) {
        QFile::remove(m_scriptPath);
        return;
    }
    scripting.call(u"start"_s);
    m_scriptLoaded = true;
    Q_EMIT trackedChanged();
}

void Desktop::stop()
{
    if (!m_scriptLoaded) return;
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
    scripting.call(u"unloadScript"_s, m_scriptName);
    QFile::remove(m_scriptPath);
    m_scriptLoaded = false;
}

void Desktop::runScript(const QString &code)
{
    // a short script for KWin: load, run, unload again
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QString name = u"rebreeze-notes-%1-%2"_s.arg(QCoreApplication::applicationPid()).arg(++m_scriptCount);
    const QString path = dir + u'/' + name + u".js"_s;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return;
    f.write(code.toUtf8());
    f.close();
    QDBusInterface scripting(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
    const QDBusReply<int> id = scripting.call(u"loadScript"_s, path, name);
    // start() runs the scripts loaded and not yet running: the number in
    // /Scripting/Script<n> is reused by KWin and may name another script
    if (id.isValid() && id.value() >= 0) scripting.call(u"start"_s);
    QTimer::singleShot(1500, this, [name, path] {
        QDBusInterface s(u"org.kde.KWin"_s, u"/Scripting"_s, u"org.kde.kwin.Scripting"_s);
        s.call(u"unloadScript"_s, name);
        QFile::remove(path);
    });
}

QString Desktop::scriptFor(const QString &id, const QString &body) const
{
    const QString uuid = m_uuidToId.key(id);
    // the change, then the window's state reported back
    return uR"((function () {
for (const w of workspace.windowList()) {
    if (String(w.internalId) !== %1) continue;
    %2
    const rg = w.frameGeometry;
    callDBus("%3", "/Notes", "org.kde.rebreeze.Notes", "report", ["moved", String(w.internalId), "",
        Math.round(rg.x), Math.round(rg.y), Math.round(rg.width), Math.round(rg.height),
        w.keepAbove ? 1 : 0, w.skipTaskbar ? 1 : 0, w.minimized ? 1 : 0, workspace.activeWindow === w ? 1 : 0].join("\n"));
}
})();)"_s.arg(jsString(uuid), body, kService);
}

QString Desktop::tag(const QString &id, int x, int y, bool above) const
{
    return u"rbnote:%1:%2:%3:%4"_s.arg(id).arg(x).arg(y).arg(above ? 1 : 0);
}

void Desktop::place(QWindow *window, int x, int y, bool above)
{
    if (!window || wayland()) return;
    if (!(x == -1 && y == -1)) window->setPosition(x, y);
    window->setFlag(Qt::WindowStaysOnTopHint, above);
}

void Desktop::setAbove(QWindow *window, const QString &id, bool above)
{
    if (!wayland()) {
        if (window) window->setFlag(Qt::WindowStaysOnTopHint, above);
        return;
    }
    if (!m_uuidToId.key(id).isEmpty()) runScript(scriptFor(id, u"w.keepAbove = %1;"_s.arg(above ? u"true"_s : u"false"_s)));
}

void Desktop::activate(QWindow *window, const QString &id)
{
    if (window) {
        window->show();
        window->raise();
        window->requestActivate();
    }
    if (!wayland()) return;
    // KWin may refuse focus to a program that was not clicked
    if (!id.isEmpty() && !m_uuidToId.key(id).isEmpty()) {
        runScript(scriptFor(id, u"w.minimized = false; workspace.activeWindow = w;"_s));
    } else if (window) {
        runScript(uR"((function () {
for (const w of workspace.windowList()) {
    if (w.pid === %1 && w.caption.indexOf(%2) === 0) { w.minimized = false; workspace.activeWindow = w; }
}
})();)"_s.arg(QCoreApplication::applicationPid())
                      .arg(jsString(window->title())));
    }
}

void Desktop::move(const QString &id, int x, int y)
{
    runScript(scriptFor(id, u"const g = w.frameGeometry; w.frameGeometry = { x: %1, y: %2, width: g.width, height: g.height };"_s.arg(x).arg(y)));
}

void Desktop::setGeometry(const QString &id, int x, int y, int width, int height)
{
    runScript(scriptFor(id, u"w.frameGeometry = { x: %1, y: %2, width: %3, height: %4 };"_s.arg(x).arg(y).arg(width).arg(height)));
}

QVariantMap Desktop::windowState(const QString &id) const
{
    return m_state.value(id);
}

void Desktop::forget(const QString &id)
{
    m_state.remove(id);
    const QString uuid = m_uuidToId.key(id);
    if (!uuid.isEmpty()) m_uuidToId.remove(uuid);
}

void Desktop::report(const QString &data)
{
    const QStringList f = data.split(u'\n');
    if (f.size() < 11) return;
    const QString kind = f[0], uuid = f[1];
    QString id = f[2];
    if (kind == u"added") {
        // a window of the same note before it (closed and opened again)
        const QString old = m_uuidToId.key(id);
        if (!old.isEmpty()) m_uuidToId.remove(old);
        m_uuidToId.insert(uuid, id);
    } else {
        id = m_uuidToId.value(uuid);
    }
    if (id.isEmpty()) return;
    QVariantMap s;
    s[u"x"_s] = f[3].toInt();
    s[u"y"_s] = f[4].toInt();
    s[u"width"_s] = f[5].toInt();
    s[u"height"_s] = f[6].toInt();
    s[u"above"_s] = f[7] == u"1";
    s[u"skipTaskbar"_s] = f[8] == u"1";
    s[u"minimized"_s] = f[9] == u"1";
    s[u"active"_s] = f[10] == u"1";
    s[u"reports"_s] = m_state.value(id).value(u"reports"_s).toInt() + 1;
    m_state[id] = s;
    if (kind == u"added") Q_EMIT windowTracked(id);
    Q_EMIT windowMoved(id, f[3].toInt(), f[4].toInt(), f[5].toInt(), f[6].toInt());
}

void Desktop::activateHub(const QString &token)
{
    if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
    Q_EMIT hubRequested();
}

void Desktop::newNote(const QString &token)
{
    if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
    Q_EMIT newNoteRequested();
}

QString Desktop::swatch(const QString &color, bool current) const
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u"/rebreeze-notes-swatches"_s;
    const QString path = dir + u'/' + QString(color).remove(u'#') + (current ? u"-on"_s : QString()) + u".png"_s;
    if (QFile::exists(path)) return path;
    QDir().mkpath(dir);
    const int size = 64;
    QImage img(size, size, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing);
    p.setPen(QPen(QColor(0, 0, 0, 60), 2));
    p.setBrush(QColor(color));
    p.drawEllipse(QRectF(6, 6, size - 12, size - 12));
    if (current) {
        p.setPen(QPen(QColor(0, 0, 0, 170), 6, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
        p.drawPolyline(QPolygonF({QPointF(20, 33), QPointF(29, 42), QPointF(45, 24)}));
    }
    p.end();
    img.save(path);
    return path;
}

// ---- the global shortcut ------------------------------------------------------------------

QString Desktop::shortcutKeys() const
{
    return u"Meta+Alt+N"_s;
}

bool Desktop::globalShortcut() const
{
    return QFile::exists(shortcutFile());
}

void Desktop::setGlobalShortcut(bool on)
{
    if (on == globalShortcut()) return;
    if (on) {
        // KDE's global shortcuts read the actions of the program files in
        // this folder (and their keys from X-KDE-Shortcuts)
        QDir().mkpath(QFileInfo(shortcutFile()).absolutePath());
        const QString exec = QCoreApplication::applicationFilePath();
        QSaveFile f(shortcutFile());
        if (!f.open(QIODevice::WriteOnly)) return;
        f.write(uR"([Desktop Entry]
Type=Application
Name=Notes
Name[de]=Notizen
Icon=view-pim-notes
Exec=%1
NoDisplay=true
Actions=NewNote;

[Desktop Action NewNote]
Name=New note
Name[de]=Neue Notiz
Exec=%1 --new
X-KDE-Shortcuts=%2
)"_s.arg(exec, shortcutKeys())
                    .toUtf8());
        f.commit();
    } else {
        QFile::remove(shortcutFile());
    }
    Q_EMIT globalShortcutChanged();
}

// ---- settings -----------------------------------------------------------------------------

Settings::Settings(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-notesrc"_s, KConfig::SimpleConfig))
{
}

QString Settings::defaultColor() const
{
    return m_config->group(u"General"_s).readEntry("DefaultColor", u"yellow"_s);
}

void Settings::setDefaultColor(const QString &c)
{
    if (c == defaultColor()) return;
    m_config->group(u"General"_s).writeEntry("DefaultColor", c);
    m_config->sync();
    Q_EMIT changed();
}

int Settings::textScale() const
{
    return std::clamp(m_config->group(u"General"_s).readEntry("TextScale", 100), 80, 160);
}

void Settings::setTextScale(int s)
{
    if (s == textScale()) return;
    m_config->group(u"General"_s).writeEntry("TextScale", s);
    m_config->sync();
    Q_EMIT changed();
}

QString Settings::view() const
{
    return m_config->group(u"General"_s).readEntry("View", u"notes"_s);
}

void Settings::setView(const QString &v)
{
    if (v == view()) return;
    m_config->group(u"General"_s).writeEntry("View", v);
    m_config->sync();
    Q_EMIT changed();
}

// ---- tests --------------------------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS

bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return false;
    QElapsedTimer waited;
    waited.start();
    while (!quick->isExposed() && waited.elapsed() < 3000) QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    if (!quick->isExposed()) return false;
    return quick->grabWindow().save(path);
}

bool TestTools::composite(const QString &path, const QVariantList &windows, int width, int height)
{
    QImage out(width, height, QImage::Format_ARGB32_Premultiplied);
    QPainter p(&out);
    // the test wallpaper (tests/run.sh)
    QLinearGradient g(0, 0, 0, height);
    g.setColorAt(0, QColor(u"#3a6ea5"_s));
    g.setColorAt(1, QColor(u"#c06c84"_s));
    p.fillRect(out.rect(), g);
    for (const QVariant &v : windows) {
        const QVariantMap m = v.toMap();
        auto *quick = qobject_cast<QQuickWindow *>(m.value(u"window"_s).value<QObject *>());
        if (!quick || !quick->isVisible() || !quick->isExposed()) continue;
        const QImage img = quick->grabWindow();
        p.drawImage(QRectF(m.value(u"x"_s).toReal(), m.value(u"y"_s).toReal(), quick->width(), quick->height()), img);
    }
    p.end();
    return out.save(path);
}

void TestTools::press(QWindow *window, int key, int modifiers, const QString &text)
{
    if (!window) return;
    const auto mods = Qt::KeyboardModifiers(modifiers);
    if (!qt_sendShortcutOverrideEvent(window, 0, key, mods, text, false, 1)) qt_handleKeyEvent(window, QEvent::KeyPress, key, mods, text, false, 1);
    qt_handleKeyEvent(window, QEvent::KeyRelease, key, mods, text, false, 1);
    QCoreApplication::processEvents();
}

void TestTools::type(QWindow *window, const QString &text)
{
    for (const QChar c : text) {
        int key = c.toUpper().unicode();
        if (c == u'\n') {
            press(window, Qt::Key_Return, 0, u"\r"_s);
            continue;
        }
        if (c == u' ') key = Qt::Key_Space;
        press(window, key, 0, QString(c));
    }
}

void TestTools::click(QWindow *window, qreal x, qreal y, int modifiers)
{
    if (!window) return;
    static int stamp = 1000;
    const QPointF local(x, y);
    const QPointF global = window->mapToGlobal(local);
    const auto mods = Qt::KeyboardModifiers(modifiers);
    // far from the last click: never a double click
    stamp += 2000;
    qt_handleMouseEvent(window, local, global, Qt::NoButton, Qt::NoButton, QEvent::MouseMove, mods, stamp);
    qt_handleMouseEvent(window, local, global, Qt::LeftButton, Qt::LeftButton, QEvent::MouseButtonPress, mods, ++stamp);
    qt_handleMouseEvent(window, local, global, Qt::NoButton, Qt::LeftButton, QEvent::MouseButtonRelease, mods, ++stamp);
    QCoreApplication::processEvents();
}

QString TestTools::readFile(const QString &path) const
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.readAll());
}

bool TestTools::writeFile(const QString &path, const QString &text)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    f.write(text.toUtf8());
    return true;
}

bool TestTools::exists(const QString &path) const
{
    return QFile::exists(path);
}

QStringList TestTools::files(const QString &dir) const
{
    return QDir(dir).entryList(QDir::Files, QDir::Name);
}

bool TestTools::makePicture(const QString &path, int width, int height, const QString &color)
{
    QImage img(width, height, QImage::Format_ARGB32);
    img.fill(QColor(color));
    QPainter p(&img);
    p.setPen(QPen(Qt::white, 4));
    p.drawEllipse(QRect(width / 4, height / 4, width / 2, height / 2));
    p.end();
    QDir().mkpath(QFileInfo(path).absolutePath());
    return img.save(path);
}

void TestTools::setClipboardImage(const QString &path)
{
    auto *mime = new QMimeData;
    mime->setImageData(QImage(path));
    QGuiApplication::clipboard()->setMimeData(mime);
}

void TestTools::setClipboardHtml(const QString &html, const QString &text)
{
    auto *mime = new QMimeData;
    mime->setHtml(html);
    mime->setText(text);
    QGuiApplication::clipboard()->setMimeData(mime);
}

QString TestTools::setting(const QString &file, const QString &group, const QString &key) const
{
    KConfig c(file, KConfig::SimpleConfig);
    return c.group(group).readEntry(key, QString());
}
#endif
