/*
    ReBreeze Task Manager

      rebreeze-taskmanager           the window (a second start brings the
                                     open window to the front)
      rebreeze-taskmanager --watch   the RAM watcher, without a window

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "hardware.h"
#include "processmodel.h"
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
#include <QDBusMessage>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>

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
    return app.exec();
}
}

int main(int argc, char **argv)
{
    for (int i = 1; i < argc; ++i) {
        if (qstrcmp(argv[i], "--watch") == 0) return runWatcher(argc, argv);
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
    parser.addOption({u"watch"_s, i18n("Only watch the memory and warn when it is almost full (no window)")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    const QString test = qEnvironmentVariable("REBREEZE_TASKMANAGER_TEST");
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

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(u"org.kde.desktop"_s);
    }

    System system;
    // first start: Ctrl+Shift+Esc opens the task manager, and the watcher runs
    if (test.isEmpty()) {
        KConfigGroup g = KSharedConfig::openConfig(u"rebreeze-taskmanagerrc"_s)->group(u"General"_s);
        if (!g.readEntry("ShortcutRegistered", false)) system.registerShortcut();
        system.startWatcher();
    }

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.TaskManager", 1, 0, "System", &system);
    qmlRegisterSingletonInstance("ReBreeze.TaskManager", 1, 0, "Instance", &instance);
    qmlRegisterUncreatableType<Hardware>("ReBreeze.TaskManager", 1, 0, "Hardware", u"from System.hardware"_s);
    qmlRegisterUncreatableType<ProcessModel>("ReBreeze.TaskManager", 1, 0, "ProcessModel", u"from System.processes"_s);
    // the shared building blocks of the settings app import ReBreeze.Settings
    qmlRegisterSingletonType(QUrl(u"qrc:/qml/Style.qml"_s), "ReBreeze.Settings", 1, 0, "Style");
    qmlRegisterSingletonType(QUrl(u"qrc:/qml/Style.qml"_s), "ReBreeze.TaskManager", 1, 0, "Style");

    // development: where the test puts its screenshots
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.TaskManager", 1, 0, "TestTools", &testTools);
    engine.rootContext()->setContextProperty(u"testOutput"_s, qEnvironmentVariable("REBREEZE_TASKMANAGER_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}
