/*
    ReBreeze Setup

      rebreeze-installer

    The installation assistant of ReBreeze: colours, accent, sounds,
    panel and apps chosen in a window, then the scripts of the repository
    run with a progress view. Started by ./setup.sh.

    Test build only (testhooks.h): REBREEZE_INSTALLER_TEST=<file.qml> loads
    that file instead of the window (tests/run.sh), REBREEZE_INSTALLER_SHOTS=<folder>
    is where it puts its pictures.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "testhooks.h"
#include "installer.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>

using namespace Qt::StringLiterals;

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    // NativeMenu (the menus of ReBreeze.Ui) is a real QMenu: a QApplication
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-installer");
    // the translation lies in the repository until something is installed
    KLocalizedString::addDomainLocaleDir("rebreeze-installer", QStringLiteral(REBREEZE_LOCALE_DIR));
    app.setWindowIcon(QIcon::fromTheme(u"system-software-install"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.installer"_s);

    KAboutData about(u"rebreeze-installer"_s, i18n("ReBreeze Setup"), u"0.1"_s, i18n("Install and set up ReBreeze"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.installer"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // ReBreeze.Style, or KDE's own controls when the shared setting says so
    Glass::applyControlStyle();

    Installer installer;
    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.Installer", 1, 0, "Installer", &installer);

    // test build only (testhooks.h)
    const QString test = TEST_ENV("REBREEZE_INSTALLER_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    qmlRegisterSingletonInstance("ReBreeze.Installer", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_INSTALLER_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) return 1;
    installer.detect();
    return app.exec();
}
