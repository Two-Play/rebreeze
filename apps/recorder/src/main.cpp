/*
    ReBreeze Voice Recorder

      rebreeze-recorder            the window (a second start brings it up)
      rebreeze-recorder --toggle   starts a recording, or stops and saves
                                   the one that runs (for a keyboard shortcut)

    Records from a microphone with QtMultimedia (used from QML), keeps
    the recordings in a folder, plays them, trims and cuts them (ffmpeg)
    and, when whisper.cpp is installed, writes down what was said.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "editor.h"
#include "glass.h"
#include "library.h"
#include "meter.h"
#include "recorder.h"
#include "testhooks.h"
#include "waveform.h"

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
const QString kService = u"org.kde.rebreeze.recorder"_s;
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-recorder");
    app.setWindowIcon(QIcon::fromTheme(u"audio-input-microphone"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.recorder"_s);
    // a recording keeps running in the tray when the window is closed
    app.setQuitOnLastWindowClosed(false);

    KAboutData about(u"rebreeze-recorder"_s, i18n("Voice Recorder"), u"0.1"_s, i18n("Records, plays and trims voice recordings"),
                     KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.recorder"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"toggle"_s, i18n("Start a recording, or stop and save the one that runs")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);
    const bool toggle = parser.isSet(u"toggle"_s);

    // development: the test drives the window (test build only, testhooks.h)
    const QString test = TEST_ENV("REBREEZE_RECORDER_TEST");

    auto bus = QDBusConnection::sessionBus();
    if (test.isEmpty() && !bus.registerService(kService)) {
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Recorder"_s, u"org.kde.rebreeze.Recorder"_s, toggle ? u"toggle"_s : u"activate"_s);
        if (!toggle) msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        const QDBusMessage reply = bus.call(msg, QDBus::Block, 3000);
        if (reply.type() == QDBusMessage::ReplyMessage) return 0;
        // the other one does not answer: a window of our own
    }

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();

    Config config;
    Meter meter;
    Library library;
    library.setFolder(config.folder());
    QObject::connect(&config, &Config::changed, &library, [&] { library.setFolder(config.folder()); });
    Editor editor(&library);
    Recorder recorder(&config, &meter, &library, &editor);
    Instance instance(&recorder);
    System system;
    if (test.isEmpty()) bus.registerObject(u"/Recorder"_s, &instance, QDBusConnection::ExportScriptableSlots);

    qmlRegisterType<Waveform>("ReBreeze.Recorder", 1, 0, "Waveform");
    QQmlApplicationEngine qml;
    KLocalization::setupLocalizedContext(&qml);
    const char *uri = "ReBreeze.Recorder";
    qmlRegisterSingletonInstance(uri, 1, 0, "Config", &config);
    qmlRegisterSingletonInstance(uri, 1, 0, "Meter", &meter);
    qmlRegisterSingletonInstance(uri, 1, 0, "Library", &library);
    qmlRegisterSingletonInstance(uri, 1, 0, "Editor", &editor);
    qmlRegisterSingletonInstance(uri, 1, 0, "Recorder", &recorder);
    qmlRegisterSingletonInstance(uri, 1, 0, "Instance", &instance);
    qmlRegisterSingletonInstance(uri, 1, 0, "System", &system);

#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_RECORDER_SHOTS"));
    qml.rootContext()->setContextProperty(u"startRecording"_s, toggle);
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
