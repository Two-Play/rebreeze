/*
    ReBreeze Task Manager

      rebreeze-taskmanager           the window (a second start brings the
                                     open window to the front)
      rebreeze-taskmanager --watch   the RAM watcher and the warning about
                                     apps that could not be started,
                                     without a window
      rebreeze-taskmanager --launch-details <unit> <title> <message> [<start µs> <exit µs>]
                                     the journal of an app that could not
                                     be started (from that warning)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "testhooks.h"
#include "hardware.h"
#include "launchwatcher.h"
#include "processmodel.h"
#include "sensors.h"
#include "installed.h"
#include "system.h"
#include "watcher.h"

#include <KAboutData>
#include <KConfigGroup>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDir>
#include <QDBusMessage>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.taskmanager"_s;
const QString kWatcherService = u"org.kde.rebreeze.taskmanager.watcher"_s;

int runWatcher(int argc, char **argv)
{
    // no window, no QML: the watcher stays small
    QCoreApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-taskmanager");
    app.setApplicationName(u"rebreeze-taskmanager"_s);
    if (!QDBusConnection::sessionBus().registerService(kWatcherService)) {
        return 0; // already watching
    }
    Watcher watcher;
    LaunchWatcher launches;
    return app.exec();
}

int runLaunchDetails(int argc, char **argv)
{
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-taskmanager");
    app.setApplicationName(u"rebreeze-taskmanager"_s);
    app.setDesktopFileName(u"org.kde.rebreeze.taskmanager"_s);
    const QStringList args = app.arguments();
    const qsizetype i = args.indexOf(u"--launch-details"_s);
    if (args.size() < i + 4) return 1;
    LaunchFailure::Exit exit;
    exit.startRealUs = args.value(i + 4).toULongLong();
    exit.exitRealUs = args.value(i + 5).toULongLong();
    return LaunchWatcher::showDetails(args.at(i + 1), args.at(i + 2), args.at(i + 3), exit);
}
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    for (int i = 1; i < argc; ++i) {
        if (qstrcmp(argv[i], "--watch") == 0) return runWatcher(argc, argv);
        if (qstrcmp(argv[i], "--launch-details") == 0) return runLaunchDetails(argc, argv);
    }

    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-taskmanager");
    app.setWindowIcon(QIcon::fromTheme(u"utilities-system-monitor"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.taskmanager"_s);

    KAboutData about(u"rebreeze-taskmanager"_s, i18n("Task Manager"), u"0.1"_s, i18n("Running apps, processor and memory in the ReBreeze style"),
                     KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.taskmanager"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"watch"_s, i18n("Only watch the memory and apps that could not be started, and warn (no window)")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    const QString test = TEST_ENV("REBREEZE_TASKMANAGER_TEST");
    auto bus = QDBusConnection::sessionBus();
    if (test.isEmpty() && !bus.registerService(kService)) {
        // already open: bring that window to the front instead
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/TaskManager"_s, u"org.kde.rebreeze.TaskManager"_s, u"activate"_s);
        msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        bus.call(msg, QDBus::Block, 3000);
        return 0;
    }
    Instance instance;
    bus.registerObject(u"/TaskManager"_s, &instance, QDBusConnection::ExportScriptableSlots);

    Glass::applyControlStyle();

    System system;
    // first start: Ctrl+Shift+Esc opens the task manager, and the watcher runs;
    // only for the installed program, never for one started from a build folder
    const QString appDir = QCoreApplication::applicationDirPath();
    const bool installed = runsInstalled(appDir, QDir::homePath());
    if (test.isEmpty() && installed) {
        KConfigGroup g = KSharedConfig::openConfig(u"rebreeze-taskmanagerrc"_s)->group(u"General"_s);
        if (!g.readEntry("ShortcutRegistered", false)) system.registerShortcut();
        system.startWatcher();
    }

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.TaskManager", 1, 0, "System", &system);
    qmlRegisterSingletonInstance("ReBreeze.TaskManager", 1, 0, "Instance", &instance);
    qmlRegisterUncreatableType<Hardware>("ReBreeze.TaskManager", 1, 0, "Hardware", u"from System.hardware"_s);
    qmlRegisterUncreatableType<Sensors>("ReBreeze.TaskManager", 1, 0, "Sensors", u"from System.sensors"_s);
    qmlRegisterUncreatableType<ProcessModel>("ReBreeze.TaskManager", 1, 0, "ProcessModel", u"from System.processes"_s);
    // the shared building blocks of the settings app import ReBreeze.Settings

    // development: where the test puts its screenshots
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.TaskManager", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_TASKMANAGER_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}
