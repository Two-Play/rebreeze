/*
    ReBreeze Clock

      rebreeze-clock                  the window (a second start brings the
                                      running clock's window up)
      rebreeze-clock --page timer     … on that page (alarms, timer,
                                      stopwatch, world, focus, settings)
      rebreeze-clock --background     the background part: no window at
                                      first, rings alarms and timers, and
                                      stays when the window is closed
                                      (started by the systemd user unit
                                      that clock.sh install sets up)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "alarms.h"
#include "clocksource.h"
#include "config.h"
#include "focus.h"
#include "glass.h"
#include "testhooks.h"
#include "stopwatch.h"
#include "system.h"
#include "timers.h"
#include "worldclock.h"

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
const QString kService = u"org.kde.rebreeze.clock"_s;
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-clock");
    app.setWindowIcon(QIcon::fromTheme(u"preferences-system-time"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.clock"_s);
    // the background part stays; the window quits by itself when it is not that
    app.setQuitOnLastWindowClosed(false);

    KAboutData about(u"rebreeze-clock"_s, i18n("Clock"), u"0.1"_s, i18n("Alarms, timers, a stopwatch, a world clock and focus sessions"),
                     KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.clock"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"background"_s, i18n("Run in the background without a window, to ring alarms and timers")});
    parser.addOption({u"page"_s, i18n("Open this page: alarms, timer, stopwatch, world, focus or settings"), u"page"_s});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);
    const bool background = parser.isSet(u"background"_s);
    const QString page = parser.value(u"page"_s);

    // development: the test drives the window, on a test clock
    const QString test = TEST_ENV("REBREEZE_CLOCK_TEST");
    ClockSource clock(!test.isEmpty());

    auto bus = QDBusConnection::sessionBus();
    Instance instance;
    if (test.isEmpty()) {
        if (!bus.registerService(kService)) {
            // already running (the background part, or an open window): a
            // window that is open then stays running when it is closed
            if (background) {
                QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Clock"_s, u"org.kde.rebreeze.Clock"_s, u"background"_s);
                bus.call(msg, QDBus::Block, 3000);
                return 0;
            }
            QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Clock"_s, u"org.kde.rebreeze.Clock"_s, u"activate"_s);
            msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN") << page;
            bus.call(msg, QDBus::Block, 3000);
            return 0;
        }
        bus.registerObject(u"/Clock"_s, &instance, QDBusConnection::ExportScriptableSlots);
    }

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();

    Config config;
    System system(background);
    QObject::connect(&instance, &Instance::backgroundRequested, &system, [&system] { system.setBackground(true); });
    system.applyTheme(config.theme());
    QString theme = config.theme();
    QObject::connect(&config, &Config::changed, &system, [&] {
        if (config.theme() == theme) return;
        theme = config.theme();
        system.applyTheme(theme);
    });

    AlarmModel alarms;
    TimerModel timers;
    Stopwatch stopwatch;
    WorldClocks world;
    Focus focus;

    // the wake-up timer at the next alarm, timer or end of a focus phase
    auto rearm = [&] { system.arm({alarms.nextDue(), timers.nextDue(), focus.nextDue()}); };
    QObject::connect(&alarms, &AlarmModel::scheduleChanged, &system, rearm);
    QObject::connect(&timers, &TimerModel::stateChanged, &system, rearm);
    QObject::connect(&focus, &Focus::changed, &system, rearm);
    QObject::connect(&clock, &ClockSource::jumped, &system, rearm);
    rearm();

    QQmlApplicationEngine qml;
    KLocalization::setupLocalizedContext(&qml);
    const char *uri = "ReBreeze.Clock";
    qmlRegisterSingletonInstance(uri, 1, 0, "Clock", &clock);
    qmlRegisterSingletonInstance(uri, 1, 0, "Config", &config);
    qmlRegisterSingletonInstance(uri, 1, 0, "System", &system);
    qmlRegisterSingletonInstance(uri, 1, 0, "Alarms", &alarms);
    qmlRegisterSingletonInstance(uri, 1, 0, "Timers", &timers);
    qmlRegisterSingletonInstance(uri, 1, 0, "Stopwatch", &stopwatch);
    qmlRegisterSingletonInstance(uri, 1, 0, "World", &world);
    qmlRegisterSingletonInstance(uri, 1, 0, "Focus", &focus);
    qmlRegisterSingletonInstance(uri, 1, 0, "Instance", &instance);

#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_CLOCK_SHOTS"));
    qml.rootContext()->setContextProperty(u"startPage"_s, page);
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    // only now, with the surface connected: what is due rings or is missed
    alarms.check();
    timers.check();
    return app.exec();
}
