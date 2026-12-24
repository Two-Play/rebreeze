/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "app.h"

#include <KLocalizedString>
#include <KWindowSystem>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDBusArgument>
#include <QDropEvent>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QMimeData>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QUrl>

using namespace Qt::StringLiterals;

void Instance::activate(const QString &token)
{
    m_token = token;
    Q_EMIT activateRequested();
}

void Instance::open(const QStringList &urls, const QString &token)
{
    m_token = token;
    Q_EMIT openRequested(urls);
    Q_EMIT activateRequested();
}

void Instance::raise(QWindow *window)
{
    if (!window) return;
    if (!m_token.isEmpty()) KWindowSystem::setCurrentXdgActivationToken(m_token);
    m_token.clear();
    window->show();
    window->raise();
    KWindowSystem::activateWindow(window);
}

// ---- tests ----------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

qreal TestTools::brightShare(QWindow *window, qreal x, qreal y, qreal w, qreal h)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return -1;
    QImage img = quick->grabWindow();
    const qreal dpr = img.devicePixelRatio();
    const QRect r = QRectF(x * dpr, y * dpr, w * dpr, h * dpr).toRect().intersected(img.rect());
    if (r.isEmpty()) return -1;
    int bright = 0, all = 0;
    for (int yy = r.top(); yy <= r.bottom(); yy += 4)
        for (int xx = r.left(); xx <= r.right(); xx += 4) {
            ++all;
            if (qGray(img.pixel(xx, yy)) > 40) ++bright;
        }
    return all ? qreal(bright) / all : 0;
}

QString TestTools::configFile(const QString &name) const
{
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u'/' + name);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool TestTools::drop(QWindow *window, const QPointF &at, const QStringList &urls)
{
    if (!window) return false;
    QMimeData data;
    QList<QUrl> list;
    for (const QString &u : urls) list << QUrl(u);
    data.setUrls(list);
    QDragEnterEvent enter(at.toPoint(), Qt::CopyAction | Qt::MoveAction | Qt::LinkAction, &data, Qt::NoButton, Qt::NoModifier);
    QCoreApplication::sendEvent(window, &enter);
    QDragMoveEvent move(at.toPoint(), Qt::CopyAction | Qt::MoveAction | Qt::LinkAction, &data, Qt::NoButton, Qt::NoModifier);
    QCoreApplication::sendEvent(window, &move);
    QDropEvent drop(at, Qt::CopyAction | Qt::MoveAction | Qt::LinkAction, &data, Qt::NoButton, Qt::NoModifier);
    QCoreApplication::sendEvent(window, &drop);
    return drop.isAccepted();
}

static QVariant unwrap(const QVariant &v)
{
    if (v.canConvert<QDBusVariant>()) return unwrap(v.value<QDBusVariant>().variant());
    if (v.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = v.value<QDBusArgument>();
        if (arg.currentType() == QDBusArgument::MapType) {
            QVariantMap m;
            arg >> m;
            for (auto it = m.begin(); it != m.end(); ++it) it.value() = unwrap(it.value());
            return m;
        }
    }
    if (v.canConvert<QDBusObjectPath>() && v.metaType() == QMetaType::fromType<QDBusObjectPath>()) return v.value<QDBusObjectPath>().path();
    return v;
}

QVariant TestTools::dbusProperty(const QString &service, const QString &path, const QString &interface, const QString &name)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    msg << interface << name;
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return QVariant();
    return unwrap(reply.arguments().first());
}

QVariantMap TestTools::mprisMetadata(const QString &service)
{
    return dbusProperty(service, u"/org/mpris/MediaPlayer2"_s, u"org.mpris.MediaPlayer2.Player"_s, u"Metadata"_s).toMap();
}

bool TestTools::dbusCall(const QString &service, const QString &path, const QString &interface, const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, interface, method);
    for (const QVariant &a : args) msg << a;
    const QDBusMessage reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000);
    return reply.type() == QDBusMessage::ReplyMessage;
}

bool TestTools::dbusSetProperty(const QString &service, const QString &path, const QString &interface, const QString &name, const QVariant &value)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Set"_s);
    msg << interface << name << QVariant::fromValue(QDBusVariant(value));
    return QDBusConnection::sessionBus().call(msg, QDBus::Block, 3000).type() == QDBusMessage::ReplyMessage;
}

QStringList TestTools::dbusNames()
{
    return QDBusConnection::sessionBus().interface()->registeredServiceNames().value();
}

#endif

// ---- screen saver ---------------------------------------------------------------

namespace
{
QDBusMessage screenSaverCall(const QString &method)
{
    return QDBusMessage::createMethodCall(u"org.freedesktop.ScreenSaver"_s, u"/org/freedesktop/ScreenSaver"_s, u"org.freedesktop.ScreenSaver"_s, method);
}
}

void ScreenSaver::setInhibit(bool on)
{
    if (on == m_inhibit) return;
    m_inhibit = on;
    Q_EMIT inhibitChanged();
    auto bus = QDBusConnection::sessionBus();
    if (on) {
        m_releaseAtOnce = false;
        QDBusMessage msg = screenSaverCall(u"Inhibit"_s);
        msg << QCoreApplication::applicationName() << i18n("Playing a video");
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(msg), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<quint32> reply = *w;
            w->deleteLater();
            if (!reply.isValid()) return;
            // stopped while the answer was on its way
            if (m_releaseAtOnce || !m_inhibit) {
                QDBusMessage msg = screenSaverCall(u"UnInhibit"_s);
                msg << reply.value();
                QDBusConnection::sessionBus().asyncCall(msg);
            } else {
                m_cookie = reply.value();
            }
        });
    } else if (m_cookie != 0) {
        QDBusMessage msg = screenSaverCall(u"UnInhibit"_s);
        msg << m_cookie;
        bus.asyncCall(msg);
        m_cookie = 0;
    } else {
        m_releaseAtOnce = true;
    }
}

ScreenSaver::~ScreenSaver()
{
    if (m_cookie != 0) {
        QDBusMessage msg = screenSaverCall(u"UnInhibit"_s);
        msg << m_cookie;
        QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
    }
}

#ifdef REBREEZE_TEST_HOOKS
static FakeScreenSaver *g_fakeScreenSaver = nullptr;

bool TestTools::fakeScreenSaver()
{
    if (g_fakeScreenSaver) return true;
    auto bus = QDBusConnection::sessionBus();
    auto *fake = new FakeScreenSaver(this);
    if (!bus.registerService(u"org.freedesktop.ScreenSaver"_s) || !bus.registerObject(u"/org/freedesktop/ScreenSaver"_s, fake, QDBusConnection::ExportScriptableSlots)) {
        delete fake;
        return false;
    }
    g_fakeScreenSaver = fake;
    return true;
}

int TestTools::screenSaverInhibitors() const
{
    return g_fakeScreenSaver ? int(g_fakeScreenSaver->cookies.size()) : -1;
}

QString TestTools::makeCoverFiles(int count)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + u"/covers-prune-test"_s;
    QDir().mkpath(dir);
    for (int i = 0; i < count; ++i) {
        QFile f(dir + u'/' + QString::number(i) + u".png"_s);
        if (f.open(QIODevice::WriteOnly)) {
            f.write("x");
            f.setFileTime(QDateTime::currentDateTime().addSecs(i), QFileDevice::FileModificationTime);
        }
    }
    return dir;
}
#endif
