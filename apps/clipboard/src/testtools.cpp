/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "testtools.h"

#include "popup.h"

#include <KSystemClipboard>

#include <QBuffer>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QLinearGradient>
#include <QMimeData>
#include <QPainter>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

using namespace Qt::StringLiterals;

namespace
{
void put(QMimeData *data)
{
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
}
}

TestTools::TestTools(Popup *popup)
    : m_popup(popup)
{
}

TestTools::~TestTools()
{
    stopTarget();
}

int TestTools::target(int argc, char **argv, const QString &file)
{
    QGuiApplication app(argc, argv);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(u"outFile"_s, file);
    engine.loadData(R"(
import QtQuick
import QtQuick.Controls
Window {
    width: 420; height: 160; visible: true; title: "Test window"; color: "#20242a"
    TextArea {
        id: field
        objectName: "field"
        anchors.fill: parent; anchors.margins: 12
        focus: true; color: "white"; font.pointSize: 14
        placeholderText: "Test window"
    }
    Component.onCompleted: { requestActivate(); field.forceActiveFocus(); }
    property string text: field.text
}
)");
    if (engine.rootObjects().isEmpty()) return 1;
    QObject *window = engine.rootObjects().constFirst();
    auto write = [window, file] {
        QFile f(file);
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(window->property("text").toString().toUtf8());
    };
    QTimer poll;
    QString last = u"\x01"_s;
    QObject::connect(&poll, &QTimer::timeout, &app, [&] {
        const QString now = window->property("text").toString();
        if (now != last) {
            last = now;
            write();
        }
    });
    poll.start(50);
    return app.exec();
}

int TestTools::press(int argc, char **argv, const QString &key)
{
    QGuiApplication app(argc, argv);
    Paster paster;
    if (!paster.available()) return 3;
    const uint code = key == "period"_L1 ? 52 /* KEY_DOT */ : 47 /* KEY_V */;
    paster.key(125 /* KEY_LEFTMETA */, true);
    paster.key(code, true);
    paster.key(code, false);
    paster.key(125, false);
    // let the compositor read it before the connection closes
    QTimer::singleShot(300, &app, &QCoreApplication::quit);
    return app.exec();
}

void TestTools::logShown(Popup *popup)
{
    const QString folder = qEnvironmentVariable("XDG_CACHE_HOME");
    if (folder.isEmpty()) return;
    const QString file = u"%1/../started-%2.log"_s.arg(folder).arg(QCoreApplication::applicationPid());
    const auto log = [popup, file] {
        if (!popup->open()) return;
        QFile f(file);
        if (f.open(QIODevice::Append)) f.write("SHOWN " + popup->mode().toUtf8() + "\n");
    };
    QObject::connect(popup, &Popup::openChanged, popup, log);
    // the other shortcut while it is open changes the page only
    QObject::connect(popup, &Popup::modeChanged, popup, log);
}

void TestTools::copyText(const QString &text)
{
    auto *data = new QMimeData;
    data->setText(text);
    put(data);
}

void TestTools::copySecret(const QString &text)
{
    auto *data = new QMimeData;
    data->setText(text);
    data->setData(u"x-kde-passwordManagerHint"_s, "secret");
    put(data);
}

void TestTools::copyImage(int width, int height, const QColor &colour)
{
    QImage image(width, height, QImage::Format_RGB32);
    {
        QPainter p(&image);
        QLinearGradient g(0, 0, width, height);
        g.setColorAt(0, colour);
        g.setColorAt(1, colour.darker(220));
        p.fillRect(image.rect(), g);
    }
    QByteArray png;
    QBuffer buffer(&png);
    buffer.open(QIODevice::WriteOnly);
    image.save(&buffer, "PNG");
    auto *data = new QMimeData;
    data->setData(u"image/png"_s, png);
    put(data);
}

void TestTools::copyFiles(const QStringList &paths)
{
    QList<QUrl> urls;
    for (const QString &p : paths) urls << QUrl::fromLocalFile(p);
    auto *data = new QMimeData;
    data->setUrls(urls);
    put(data);
}

QString TestTools::clipboardText() const
{
    return KSystemClipboard::instance()->text(QClipboard::Clipboard);
}

QStringList TestTools::clipboardFormats() const
{
    const QMimeData *data = KSystemClipboard::instance()->mimeData(QClipboard::Clipboard);
    return data ? data->formats() : QStringList();
}

bool TestTools::writeFile(const QString &path, const QString &text)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    return f.open(QIODevice::WriteOnly) && f.write(text.toUtf8()) >= 0;
}

QString TestTools::readFile(const QString &path) const
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

QString TestTools::home() const
{
    return QDir::homePath();
}

bool TestTools::fakeInput() const
{
    return m_input.available();
}

void TestTools::movePointer(qreal x, qreal y)
{
    m_input.movePointer(x, y);
}

void TestTools::click()
{
    m_input.click();
}

void TestTools::key(uint code, const QList<uint> &modifiers)
{
    for (const uint m : modifiers) m_input.key(m, true);
    m_input.key(code, true);
    m_input.key(code, false);
    for (const uint m : modifiers) m_input.key(m, false);
}

void TestTools::startTarget(const QString &file)
{
    stopTarget();
    m_target.setProcessChannelMode(QProcess::ForwardedChannels);
    m_target.start(QCoreApplication::applicationFilePath(), {u"--test-target"_s, file});
}

void TestTools::stopTarget()
{
    if (m_target.state() == QProcess::NotRunning) return;
    m_target.terminate();
    if (!m_target.waitForFinished(2000)) m_target.kill();
    m_target.waitForFinished(1000);
}

int TestTools::grabWindows(const QString &folder, const QString &prefix)
{
    int n = 0;
    for (QWindow *w : QGuiApplication::topLevelWindows()) {
        auto *quick = qobject_cast<QQuickWindow *>(w);
        if (!quick || !quick->isVisible() || quick->width() < 2) continue;
        // on a wallpaper-like gradient: the popup's window is see-through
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

QObject *TestTools::window(const QString &objectName)
{
    for (QWindow *w : QGuiApplication::topLevelWindows())
        if (w->objectName() == objectName) return w;
    return nullptr;
}

void TestTools::sendKey(QObject *window, int key, int modifiers, const QString &text)
{
    auto *w = qobject_cast<QWindow *>(window);
    if (!w) return;
    QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
    QCoreApplication::sendEvent(w, &press);
    QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
    QCoreApplication::sendEvent(w, &release);
}
