/*
    ReBreeze Terminal

      rebreeze-terminal                      a window with the default shell
      rebreeze-terminal --workdir <folder>   starting in that folder
      rebreeze-terminal -e <command> [args]  running a command instead of the shell

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "glass.h"
#include "testhooks.h"
#include "terminalview.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDir>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>

using namespace Qt::StringLiterals;

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    // everything after -e is the command and its arguments, untouched
    QStringList command;
    int qtArgc = argc;
    for (int i = 1; i < argc; ++i) {
        if (qstrcmp(argv[i], "-e") == 0 || qstrcmp(argv[i], "--command") == 0) {
            for (int j = i + 1; j < argc; ++j) command << QString::fromLocal8Bit(argv[j]);
            qtArgc = i;
            break;
        }
    }

    QApplication app(qtArgc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-terminal");
    app.setWindowIcon(QIcon::fromTheme(u"utilities-terminal"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.terminal"_s);

    KAboutData about(u"rebreeze-terminal"_s, i18n("Terminal"), u"0.1"_s, i18n("A terminal with tabs in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.terminal"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"workdir"_s, i18n("Start in this folder"), i18n("folder")});
    parser.addOption({{u"e"_s, u"command"_s}, i18n("Run this command (and the arguments after it) instead of the shell")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);
    QString folder = parser.value(u"workdir"_s);
    if (!folder.isEmpty()) folder = QDir(folder).absolutePath();

    // ReBreeze.Style (its sliders, fields, drop-down lists), or KDE's own
    // controls if the user chose those for all ReBreeze apps
    Glass::applyControlStyle();

    Config config;
    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterType<TerminalView>("ReBreeze.Terminal", 1, 0, "TerminalView");
    qmlRegisterSingletonInstance("ReBreeze.Terminal", 1, 0, "Config", &config);
    engine.rootContext()->setContextProperty(u"startCommand"_s, command);
    engine.rootContext()->setContextProperty(u"startFolder"_s, folder);

    // development: the test drives the window and puts its pictures here
    const QString test = TEST_ENV("REBREEZE_TERMINAL_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.Terminal", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_TERMINAL_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) return 1;
    return app.exec();
}
