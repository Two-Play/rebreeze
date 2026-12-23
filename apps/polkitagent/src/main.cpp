/*
    ReBreeze polkit agent: the "administrator password" prompt of the
    session, in the ReBreeze look (instead of KDE's
    polkit-kde-authentication-agent-1).

      rebreeze-polkit-agent     registers with polkitd for this login
                                session and waits for requests

    Tests: REBREEZE_POLKIT_TEST=<file.qml> loads that file instead and
    offers TestAgent (agent.h) – made-up requests, no system bus, no
    helper; REBREEZE_POLKIT_SHOTS=<folder> is where it puts screenshots.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "agent.h"
#include "capslock.h"
#include "glass.h"
#include "request.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <KSignalHandler>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>

#include <csignal>

using namespace Qt::StringLiterals;

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-polkit-agent");
    app.setQuitOnLastWindowClosed(false);
    app.setWindowIcon(QIcon::fromTheme(u"dialog-password"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.polkitagent"_s);

    KAboutData about(u"rebreeze-polkit-agent"_s, i18n("Authentication"), u"0.1"_s,
                     i18n("Asks for the password when an app needs administrator rights, in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.polkitagent"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    const QString test = qEnvironmentVariable("REBREEZE_POLKIT_TEST");

    Glass::applyControlStyle();
    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);

    Keyboard keyboard;
    qmlRegisterSingletonInstance("ReBreeze.PolkitAgent", 1, 0, "Keyboard", &keyboard);
    qmlRegisterUncreatableType<Request>("ReBreeze.PolkitAgent", 1, 0, "Request", u"from the agent"_s);

    Agent agent(&engine);

    if (!test.isEmpty()) {
        // made-up requests only: no system bus, no polkitd, no helper
        agent.setKeepFinished(true);
        TestAgent testAgent(&agent);
        qmlRegisterSingletonInstance("ReBreeze.PolkitAgent", 1, 0, "TestAgent", &testAgent);
        engine.rootContext()->setContextProperty(u"testOutput"_s, qEnvironmentVariable("REBREEZE_POLKIT_SHOTS"));
        engine.load(QUrl::fromLocalFile(test));
        if (engine.rootObjects().isEmpty()) return 1;
        return app.exec();
    }

    // one agent per session
    if (!QDBusConnection::sessionBus().registerService(u"org.kde.rebreeze.polkitagent"_s)) {
        qWarning("rebreeze-polkit-agent: already running");
        return 0;
    }
    if (!agent.registerWithPolkit()) return 1;
    agent.watchPolkit();

    // stopped by systemd or Ctrl+C: tell polkitd first
    KSignalHandler::self()->watchSignal(SIGTERM);
    KSignalHandler::self()->watchSignal(SIGINT);
    QObject::connect(KSignalHandler::self(), &KSignalHandler::signalReceived, &app, [] { QCoreApplication::quit(); });
    QObject::connect(&app, &QCoreApplication::aboutToQuit, &agent, &Agent::unregisterFromPolkit);
    return app.exec();
}
