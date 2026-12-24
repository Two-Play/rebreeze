/*
    ReBreeze Settings

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "testhooks.h"
#include "catalog.h"
#include "desktop.h"
#include "gamepads.h"
#include "previews.h"
#include "sys.h"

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
    // started again by itself to draw a preview picture (see previews.h)
    if (isPreviewRender(argc, argv)) {
        return renderPreview(argc, argv);
    }
    // QApplication (not QGuiApplication): the style previews draw widgets
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-settings");
    app.setWindowIcon(QIcon::fromTheme(u"preferences-system"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.settings"_s);

    KAboutData about(u"rebreeze-settings"_s, i18n("Settings"), u"0.1"_s, i18n("Settings in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.settings"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addPositionalArgument(u"module"_s, i18n("Settings module or category to open, e.g. kcm_mouse or network"));
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    Glass::applyControlStyle();

    // the helpers first: they die after the engine, whose pages may still
    // use them while they are torn down
    Catalog catalog;
    Desktop desktop;
    Gamepads gamepads;
    Sys sys;
    Previews previews;
    auto engine = std::make_shared<QQmlApplicationEngine>();
    KLocalization::setupLocalizedContext(engine.get());
    qmlRegisterSingletonInstance("ReBreeze.Settings", 1, 0, "Catalog", &catalog);
    qmlRegisterSingletonInstance("ReBreeze.Settings", 1, 0, "Desktop", &desktop);
    qmlRegisterSingletonInstance("ReBreeze.Settings", 1, 0, "Gamepads", &gamepads);
    qmlRegisterSingletonInstance("ReBreeze.Settings", 1, 0, "Sys", &sys);
    qmlRegisterSingletonInstance("ReBreeze.Settings", 1, 0, "Previews", &previews);
    qmlRegisterSingletonType(QUrl(u"qrc:/qml/Nav.qml"_s), "ReBreeze.Settings", 1, 0, "Nav");

    engine->rootContext()->setContextProperty(u"startModule"_s, parser.positionalArguments().value(0));
    // test build only (testhooks.h): a QML file that drives the pages instead of the window
    const QString test = TEST_ENV("REBREEZE_SETTINGS_TEST");
    engine->load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine->rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}
