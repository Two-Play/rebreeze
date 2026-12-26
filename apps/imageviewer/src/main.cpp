/*
    ReBreeze Image Viewer

      rebreeze-imageviewer [picture or folder …]

    Shows a picture and lets one go through the other pictures of its
    folder, in the ReBreeze look.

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
    KLocalizedString::setApplicationDomain("rebreeze-imageviewer");
    app.setWindowIcon(QIcon::fromTheme(u"image-x-generic"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.imageviewer"_s);

    KAboutData about(u"rebreeze-imageviewer"_s, i18n("Photos"), u"0.1"_s, i18n("Look at pictures in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.imageviewer"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addPositionalArgument(u"files"_s, i18n("Pictures or folders to show"), u"[files…]"_s);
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
    qmlRegisterSingletonInstance("ReBreeze.ImageViewer", 1, 0, "Viewer", &viewer);

    // development: tests/pages.qml drives the window, pictures in a test folder
    const QString test = TEST_ENV("REBREEZE_IMAGEVIEWER_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.ImageViewer", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_IMAGEVIEWER_SHOTS"));
    engine.rootContext()->setContextProperty(u"testPictures"_s, TEST_ENV("REBREEZE_IMAGEVIEWER_PICTURES"));

    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) return 1;
    // after the window exists, so an error can be shown in it
    if (!urls.isEmpty()) viewer.openFirst(urls);
    return app.exec();
}
