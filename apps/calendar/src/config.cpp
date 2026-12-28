/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"

#include <KConfigGroup>

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QWheelEvent>

using namespace Qt::StringLiterals;

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-calendarrc"_s))
{
}

template<typename T>
T Config::read(const char *key, const T &def) const
{
    return m_config->group(u"General"_s).readEntry(key, def);
}

template<typename T>
void Config::write(const char *key, const T &value)
{
    KConfigGroup g = m_config->group(u"General"_s);
    if (g.hasKey(key) && g.readEntry(key, T()) == value) return;
    g.writeEntry(key, value);
    m_config->sync();
    Q_EMIT changed();
}

QString Config::view() const
{
    const QString v = read("View", u"month"_s);
    return QStringList{u"month"_s, u"week"_s, u"day"_s, u"agenda"_s}.contains(v) ? v : u"month"_s;
}

void Config::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return false;
    // a window that was just made anew may not be shown yet
    QElapsedTimer waited;
    waited.start();
    while (!quick->isExposed() && waited.elapsed() < 3000) QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    if (!quick->isExposed()) return false;
    return quick->grabWindow().save(path);
}

void TestTools::press(QWindow *window, int key, int modifiers, const QString &text)
{
    if (!window) return;
    QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &press);
    QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &release);
}

void TestTools::mouse(QWindow *window, const QString &what, qreal x, qreal y, int modifiers)
{
    if (!window) return;
    const QPointF local(x, y), global = window->mapToGlobal(local);
    const auto mods = Qt::KeyboardModifiers(modifiers);
    if (what == u"press") {
        QMouseEvent e(QEvent::MouseButtonPress, local, global, Qt::LeftButton, Qt::LeftButton, mods);
        QGuiApplication::sendEvent(window, &e);
    } else if (what == u"move") {
        QMouseEvent e(QEvent::MouseMove, local, global, Qt::NoButton, Qt::LeftButton, mods);
        QGuiApplication::sendEvent(window, &e);
    } else if (what == u"hover") {
        QMouseEvent e(QEvent::MouseMove, local, global, Qt::NoButton, Qt::NoButton, mods);
        QGuiApplication::sendEvent(window, &e);
    } else if (what == u"release") {
        QMouseEvent e(QEvent::MouseButtonRelease, local, global, Qt::LeftButton, Qt::NoButton, mods);
        QGuiApplication::sendEvent(window, &e);
    } else if (what == u"double") {
        QMouseEvent e(QEvent::MouseButtonDblClick, local, global, Qt::LeftButton, Qt::LeftButton, mods);
        QGuiApplication::sendEvent(window, &e);
    }
}

void TestTools::wheel(QWindow *window, qreal x, qreal y, int delta)
{
    if (!window) return;
    const QPointF local(x, y);
    QWheelEvent e(local, window->mapToGlobal(local), QPoint(), QPoint(0, delta), Qt::NoButton, Qt::NoModifier, Qt::NoScrollPhase, false);
    QGuiApplication::sendEvent(window, &e);
}

bool TestTools::writeFile(const QString &path, const QString &text)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    f.write(text.toUtf8());
    return true;
}

QString TestTools::readFile(const QString &path) const
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool TestTools::removeFile(const QString &path)
{
    // only below the test's own folders
    if (!path.startsWith(tempFolder() + u'/') && !path.startsWith(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u'/')) return false;
    return QFile::remove(path);
}

bool TestTools::copyFile(const QString &from, const QString &to)
{
    QFile::remove(to);
    return QFile::copy(from, to);
}

QString TestTools::tempFolder() const
{
    return QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
}
#endif
