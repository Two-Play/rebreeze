/*
    ReBreeze Media Player

      rebreeze-mediaplayer [files or folders…]

    Plays music and videos (QtMultimedia), with a library of the music and
    video folders. A second start hands its files to the open player.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "app.h"
#include "config.h"
#include "glass.h"
#include "testhooks.h"
#include "library.h"
#include "mpris.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.mediaplayer"_s;
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-mediaplayer");
    app.setWindowIcon(QIcon::fromTheme(u"multimedia-player"_s, QIcon::fromTheme(u"media-playback-start"_s)));
    app.setDesktopFileName(u"org.kde.rebreeze.mediaplayer"_s);

    KAboutData about(u"rebreeze-mediaplayer"_s, i18n("Media Player"), u"0.1"_s, i18n("Music and videos in the ReBreeze style"),
                     KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.mediaplayer"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addPositionalArgument(u"files"_s, i18n("Files or folders to play"), u"[files…]"_s);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    QStringList urls;
    for (const QString &a : parser.positionalArguments()) urls << Library::urlFromArgument(a).toString();

    const QString test = TEST_ENV("REBREEZE_MEDIAPLAYER_TEST");
    auto bus = QDBusConnection::sessionBus();
    if (!bus.registerService(kService)) {
        // already open: it plays these files
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/MediaPlayer"_s, u"org.kde.rebreeze.MediaPlayer"_s,
                                                          urls.isEmpty() ? u"activate"_s : u"open"_s);
        if (!urls.isEmpty()) msg << urls;
        msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        const QDBusMessage reply = bus.call(msg, QDBus::Block, 3000);
        if (reply.type() == QDBusMessage::ReplyMessage) return 0;
        // the other one does not answer: open a window of our own
    }
    Instance instance;
    instance.m_startUrls = urls;
    bus.registerObject(u"/MediaPlayer"_s, &instance, QDBusConnection::ExportScriptableSlots);

    Glass::applyControlStyle();

    Config config;
    Library library(&config);
    Mpris mpris;
    ScreenSaver screenSaver;

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    engine.addImageProvider(u"cover"_s, new CoverProvider);
    engine.addImageProvider(u"thumb"_s, new ThumbnailProvider);
    qmlRegisterSingletonInstance("ReBreeze.MediaPlayer", 1, 0, "Config", &config);
    qmlRegisterSingletonInstance("ReBreeze.MediaPlayer", 1, 0, "Library", &library);
    qmlRegisterSingletonInstance("ReBreeze.MediaPlayer", 1, 0, "Mpris", &mpris);
    qmlRegisterSingletonInstance("ReBreeze.MediaPlayer", 1, 0, "Instance", &instance);
    qmlRegisterSingletonInstance("ReBreeze.MediaPlayer", 1, 0, "ScreenSaver", &screenSaver);

#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.MediaPlayer", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_MEDIAPLAYER_SHOTS"));
    engine.rootContext()->setContextProperty(u"testMedia"_s, TEST_ENV("REBREEZE_MEDIAPLAYER_MEDIA"));

    library.rescan();
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) return 1;
    return app.exec();
}
