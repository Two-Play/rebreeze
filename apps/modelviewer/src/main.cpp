/*
    ReBreeze 3D Viewer

      rebreeze-modelviewer [3D file]

    Shows a 3D model (glTF/GLB, OBJ, STL, PLY, FBX, …) to turn around,
    light and look at, and plays its animations.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "testhooks.h"
#include "viewer.h"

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
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-modelviewer");
    app.setWindowIcon(QIcon::fromTheme(u"application-x-model"_s, QIcon::fromTheme(u"draw-cuboid"_s)));
    app.setDesktopFileName(u"org.kde.rebreeze.modelviewer"_s);

    KAboutData about(u"rebreeze-modelviewer"_s, i18n("3D Viewer"), u"0.1"_s, i18n("Look at 3D models in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.modelviewer"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addPositionalArgument(u"file"_s, i18n("The 3D model to show"), u"[file]"_s);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // ReBreeze.Style, or KDE's own controls when the shared setting says so
    Glass::applyControlStyle();

    Viewer viewer;
    QList<QUrl> urls;
    const QStringList args = parser.positionalArguments();
    for (const QString &a : args) urls << QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile);

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.ModelViewer", 1, 0, "Viewer", &viewer);

    // development: tests/pages.qml drives the window, models in a test folder
    const QString test = TEST_ENV("REBREEZE_MODELVIEWER_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.ModelViewer", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_MODELVIEWER_SHOTS"));
    engine.rootContext()->setContextProperty(u"testModels"_s, TEST_ENV("REBREEZE_MODELVIEWER_MODELS"));
    engine.rootContext()->setContextProperty(u"testLanguage"_s, qEnvironmentVariable("LANGUAGE"));

    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) return 1;
    // after the window exists, so an error can be shown in it
    if (!urls.isEmpty()) viewer.openFirst(urls);
    return app.exec();
}
