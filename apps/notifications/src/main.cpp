/*
    ReBreeze Notifications: the notification popups of the desktop in the
    ReBreeze look (like the toasts of Windows 11), in place of Plasma's.

      rebreeze-notifications            the service (starts before plasmashell,
                                        see notifications.sh)
      rebreeze-notifications --replace  take the name over from a running
                                        service that allows it
      rebreeze-notifications --demo     send a few sample notifications to the
                                        service that runs, and quit

    REBREEZE_NOTIFICATIONS_TEST=<file.qml> also loads that file (tests/run.sh),
    REBREEZE_NOTIFICATIONS_SHOTS=<folder> is where it puts its pictures.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "server.h"
#include "tools.h"
#include "tray.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QTextStream>

using namespace Qt::StringLiterals;

int main(int argc, char **argv)
{
    for (int i = 1; i < argc; ++i) {
        if (qstrcmp(argv[i], "--demo") == 0) {
            QCoreApplication app(argc, argv);
            Tools::demo();
            return 0;
        }
    }

    // NativeMenu (ReBreeze.Ui) is a real QMenu: a QApplication
    QApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    KLocalizedString::setApplicationDomain("rebreeze-notifications");
    app.setDesktopFileName(u"org.kde.rebreeze.notifications"_s);

    KAboutData about(u"rebreeze-notifications"_s, i18n("Notifications"), u"0.1"_s, i18n("The notification popups of the desktop in the ReBreeze look"),
                     KAboutLicense::GPL);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"replace"_s, i18n("Take over from a notification service that is running")});
    parser.addOption({u"demo"_s, i18n("Send a few sample notifications and quit")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(u"ReBreeze.Style"_s);
    }

    Server server;
    if (!server.registerOn(parser.isSet(u"replace"_s))) {
        QTextStream(stderr) << "rebreeze-notifications: another notification service is running (Plasma's?). "
                               "Start this one before plasmashell, or with --replace.\n";
        return 1;
    }
    if (server.waiting()) {
        QTextStream(stderr) << "rebreeze-notifications: waiting for org.freedesktop.Notifications; "
                               "Plasma gives it up when plasmashell restarts.\n";
    }

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    engine.addImageProvider(u"notification"_s, new NotificationImages(&server));
    qmlRegisterSingletonInstance("ReBreeze.Notifications", 1, 0, "Server", &server);
    qmlRegisterUncreatableType<NotificationList>("ReBreeze.Notifications", 1, 0, "NotificationList", u"from Server.history"_s);
    Tray tray(&server);
    qmlRegisterSingletonInstance("ReBreeze.Notifications", 1, 0, "Tray", &tray);

    const QString test = qEnvironmentVariable("REBREEZE_NOTIFICATIONS_TEST");
    Tools tools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.Notifications", 1, 0, "Tools", &tools);
    engine.rootContext()->setContextProperty(u"testOutput"_s, qEnvironmentVariable("REBREEZE_NOTIFICATIONS_SHOTS"));

    engine.load(QUrl(u"qrc:/qml/Main.qml"_s));
    engine.load(QUrl(u"qrc:/qml/Centre.qml"_s));
    if (engine.rootObjects().size() < 2) return 1;
    if (!test.isEmpty()) engine.load(QUrl::fromLocalFile(test));
    return app.exec();
}
