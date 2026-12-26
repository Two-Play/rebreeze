/*
    ReBreeze UI Gallery: every building block of ReBreeze.Ui and the
    ReBreeze.Style controls, live and with the code to use them.

      rebreeze-gallery

    Test build only (testhooks.h): REBREEZE_GALLERY_TEST=<file.qml> loads
    that file instead of the window (tests/run.sh), REBREEZE_GALLERY_SHOTS=<folder>
    is where it puts its pictures.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "gallery.h"
#include "glass.h"
#include "testhooks.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>

using namespace Qt::StringLiterals;

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    // NativeMenu (the menus of ReBreeze.Ui) is a real QMenu: a QApplication
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-gallery");
    app.setWindowIcon(QIcon::fromTheme(u"applications-development"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.gallery"_s);

    KAboutData about(u"rebreeze-gallery"_s, i18n("UI Gallery"), u"0.1"_s, i18n("Every building block of the ReBreeze apps, live and with its code"),
                     KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.gallery"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // the controls as every ReBreeze app has them (also the shared setting
    // for the system's controls)
    Glass::applyControlStyle();

    Gallery gallery;
    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.Gallery", 1, 0, "Gallery", &gallery);

    const QString test = TEST_ENV("REBREEZE_GALLERY_TEST");
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_GALLERY_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}
