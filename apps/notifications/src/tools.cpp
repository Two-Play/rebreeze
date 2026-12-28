/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "tools.h"

#include <QDBusConnectionInterface>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QGuiApplication>
#include <QImage>
#include <QMouseEvent>
#include <QPainter>
#include <QQuickWindow>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.freedesktop.Notifications"_s;
const QString kPath = u"/org/freedesktop/Notifications"_s;

// a connection of its own, like another app (not the service's own)
QDBusConnection bus()
{
    static QDBusConnection c = QDBusConnection::connectToBus(QDBusConnection::SessionBus, u"rebreeze-notifications-tools"_s);
    return c;
}

// image-data: (iiibiiay)
struct ImageData {
    int width = 0, height = 0, stride = 0;
    bool alpha = true;
    int bits = 8, channels = 4;
    QByteArray pixels;
};
}
Q_DECLARE_METATYPE(ImageData)

static QDBusArgument &operator<<(QDBusArgument &arg, const ImageData &d)
{
    arg.beginStructure();
    arg << d.width << d.height << d.stride << d.alpha << d.bits << d.channels << d.pixels;
    arg.endStructure();
    return arg;
}
static const QDBusArgument &operator>>(const QDBusArgument &arg, ImageData &d)
{
    arg.beginStructure();
    arg >> d.width >> d.height >> d.stride >> d.alpha >> d.bits >> d.channels >> d.pixels;
    arg.endStructure();
    return arg;
}

Tools::Tools(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<ImageData>();
    bus().connect(kService, kPath, kService, u"NotificationClosed"_s, this, SLOT(onClosed(uint, uint)));
    bus().connect(kService, kPath, kService, u"ActionInvoked"_s, this, SLOT(onAction(uint, QString)));
    bus().connect(kService, kPath, kService, u"NotificationReplied"_s, this, SLOT(onReplied(uint, QString)));
}

void Tools::onReplied(uint id, const QString &text)
{
    m_lastReplyId = id;
    m_lastReply = text;
    Q_EMIT signalled();
}

void Tools::hover(QObject *window, qreal x, qreal y)
{
    auto *w = qobject_cast<QWindow *>(window);
    if (!w) return;
    const QPointF local(x, y);
    QMouseEvent move(QEvent::MouseMove, local, w->mapToGlobal(local), Qt::NoButton, Qt::NoButton, Qt::NoModifier);
    QCoreApplication::sendEvent(w, &move);
}

void Tools::onClosed(uint id, uint reason)
{
    m_lastClosed = id;
    m_lastReason = reason;
    Q_EMIT signalled();
}

void Tools::onAction(uint id, const QString &key)
{
    m_lastActionId = id;
    m_lastAction = key;
    Q_EMIT signalled();
}

uint Tools::notify(const QString &appName, const QString &appIcon, const QString &summary, const QString &body, const QStringList &actions,
                   const QVariantMap &hints, int timeout, uint replacesId)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, kService, u"Notify"_s);
    msg << appName << replacesId << appIcon << summary << body << actions << hints << timeout;
    const QDBusReply<uint> reply = bus().call(msg, QDBus::BlockWithGui, 3000);
    return reply.isValid() ? reply.value() : 0;
}

uint Tools::notifyWithImage(const QString &appName, const QString &summary, const QString &body, const QColor &from, const QColor &to)
{
    QImage image(96, 96, QImage::Format_RGBA8888);
    image.fill(Qt::transparent);
    {
        QPainter p(&image);
        p.setRenderHint(QPainter::Antialiasing);
        QLinearGradient g(0, 0, 96, 96);
        g.setColorAt(0, from);
        g.setColorAt(1, to);
        p.setBrush(g);
        p.setPen(Qt::NoPen);
        p.drawEllipse(QRectF(4, 4, 88, 88));
    }
    ImageData d;
    d.width = image.width();
    d.height = image.height();
    d.stride = int(image.bytesPerLine());
    d.pixels = QByteArray(reinterpret_cast<const char *>(image.constBits()), int(image.sizeInBytes()));
    QVariantMap hints{{u"image-data"_s, QVariant::fromValue(d)}};
    // a message one can answer in the popup (KDE's inline reply)
    hints.insert(u"x-kde-reply-placeholder-text"_s, u"Reply to %1"_s.arg(summary));
    return notify(appName, u"im-user"_s, summary, body, {u"default"_s, u"Open"_s, u"inline-reply"_s, u"Reply"_s}, hints);
}

uint Tools::notifyWithBadImage(int width, int height, int stride, int pixelBytes)
{
    ImageData d;
    d.width = width;
    d.height = height;
    d.stride = stride;
    d.pixels = QByteArray(pixelBytes, '\x7f');
    // (each as an app of its own: only two popups of one app show at once)
    static int serial = 0;
    return notify(u"Bad %1"_s.arg(++serial), u"dialog-information"_s, u"Bad picture"_s, u"image-data with wrong numbers"_s, {},
                  {{u"image-data"_s, QVariant::fromValue(d)}}, 0);
}

void Tools::close(uint id)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, kService, u"CloseNotification"_s);
    msg << id;
    bus().call(msg, QDBus::BlockWithGui, 3000);
}

QStringList Tools::capabilities()
{
    const QDBusReply<QStringList> reply =
        bus().call(QDBusMessage::createMethodCall(kService, kPath, kService, u"GetCapabilities"_s), QDBus::BlockWithGui, 3000);
    return reply.value();
}

QString Tools::serverName()
{
    const QDBusMessage reply = bus().call(
        QDBusMessage::createMethodCall(kService, kPath, kService, u"GetServerInformation"_s), QDBus::BlockWithGui, 3000);
    return reply.arguments().isEmpty() ? QString() : reply.arguments().constFirst().toString();
}

int Tools::grabWindows(const QString &folder, const QString &prefix)
{
    int n = 0;
    for (QWindow *w : QGuiApplication::topLevelWindows()) {
        auto *quick = qobject_cast<QQuickWindow *>(w);
        if (!quick || !quick->isVisible() || quick->width() < 2) continue;
        // on a wallpaper-like gradient: the popups' own window is see-through
        const QImage shot = quick->grabWindow();
        QImage out(shot.size(), QImage::Format_ARGB32_Premultiplied);
        {
            QPainter p(&out);
            QLinearGradient g(0, 0, out.width(), out.height());
            g.setColorAt(0, QColor(u"#3a6073"_s));
            g.setColorAt(1, QColor(u"#16222a"_s));
            p.fillRect(out.rect(), g);
            p.drawImage(0, 0, shot);
        }
        if (out.save(u"%1/%2-%3.png"_s.arg(folder, prefix).arg(++n))) continue;
        --n;
    }
    return n;
}

QVariantList Tools::windows()
{
    QVariantList out;
    for (QWindow *w : QGuiApplication::topLevelWindows()) {
        if (!w->isVisible() || w->width() < 2) continue;
        out << QVariantMap{{u"width"_s, w->width()}, {u"height"_s, w->height()}, {u"title"_s, w->title()}};
    }
    return out;
}

bool Tools::occupy()
{
    const auto reply = bus().interface()->registerService(u"org.freedesktop.Notifications"_s,
                                                          QDBusConnectionInterface::DontQueueService,
                                                          QDBusConnectionInterface::DontAllowReplacement);
    return reply.isValid() && reply.value() == QDBusConnectionInterface::ServiceRegistered;
}

bool Tools::takeOver()
{
    // as plasmashell asks at its start: replace whoever has the name, do not wait
    const auto reply = bus().interface()->registerService(u"org.freedesktop.Notifications"_s,
                                                          QDBusConnectionInterface::ReplaceExistingService,
                                                          QDBusConnectionInterface::DontAllowReplacement);
    return reply.isValid() && reply.value() == QDBusConnectionInterface::ServiceRegistered;
}

uint Tools::inhibit(const QString &desktopEntry, const QString &reason)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s,
                                                      u"org.freedesktop.Notifications"_s, u"Inhibit"_s);
    msg << desktopEntry << reason << QVariantMap();
    const QDBusMessage reply = bus().call(msg, QDBus::BlockWithGui, 3000);
    return reply.arguments().isEmpty() ? 0 : reply.arguments().first().toUInt();
}

void Tools::uninhibit(uint cookie)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s,
                                                      u"org.freedesktop.Notifications"_s, u"UnInhibit"_s);
    msg << cookie;
    bus().call(msg, QDBus::BlockWithGui, 3000);
}

void Tools::vacate()
{
    bus().interface()->unregisterService(u"org.freedesktop.Notifications"_s);
}

QObject *Tools::window(const QString &objectName)
{
    for (QWindow *w : QGuiApplication::topLevelWindows())
        if (w->objectName() == objectName) return w;
    return nullptr;
}

void Tools::demo()
{
    Tools t;
    t.notify(u"Files"_s, u"system-file-manager"_s, u"Copied 12 files"_s, u"to <b>Test folder</b>"_s, {u"default"_s, u"Open"_s, u"open"_s, u"Open folder"_s},
             {{u"desktop-entry"_s, u"org.kde.dolphin"_s}});
    t.notifyWithImage(u"Messages"_s, u"Test User"_s, u"Are we still meeting at 3?\nI booked the small room."_s, QColor(u"#4fb3d9"_s), QColor(u"#1d4e89"_s));
    t.notify(u"Updates"_s, u"system-software-update"_s, u"Updates ready"_s, u"5 updates can be installed. The computer restarts afterwards."_s,
             {u"install"_s, u"Restart and install"_s, u"later"_s, u"Later"_s}, {{u"urgency"_s, 2}});
    t.notify(u"Backup"_s, u"drive-removable-media"_s, u"Backing up"_s, u"Test folder › Pictures"_s, {}, {{u"value"_s, 64}});
}
