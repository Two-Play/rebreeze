/*
    ReBreeze Calculator

      rebreeze-calculator    the calculator, in the mode used last

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "engine.h"
#include "glass.h"
#include "testhooks.h"
#include "units.h"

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
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-calculator");
    app.setWindowIcon(QIcon::fromTheme(u"accessories-calculator"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.calculator"_s);

    KAboutData about(u"rebreeze-calculator"_s, i18n("Calculator"), u"0.1"_s,
                     i18n("A calculator with scientific and programmer modes, date calculation and unit converters"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.calculator"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();

    Config config;
    Engine engine;
    Units units;
    const QString page = config.page();
    engine.setMode(page == u"scientific"_s ? Engine::Scientific : page == u"programmer"_s ? Engine::Programmer : Engine::Standard);
    engine.setAngleUnit(config.angleUnit());
    engine.setRadix(config.radix());
    engine.setWordSize(config.wordSize());
    // the keys F3–F8 change them too: keep what was chosen
    QObject::connect(&engine, &Engine::settingsChanged, &config, [&] {
        if (config.angleUnit() != engine.angleUnit()) config.setAngleUnit(engine.angleUnit());
        if (config.radix() != engine.radix()) config.setRadix(engine.radix());
        if (config.wordSize() != engine.wordSize()) config.setWordSize(engine.wordSize());
    });

    QQmlApplicationEngine qml;
    KLocalization::setupLocalizedContext(&qml);
    qmlRegisterSingletonInstance("ReBreeze.Calculator", 1, 0, "Config", &config);
    qmlRegisterSingletonInstance("ReBreeze.Calculator", 1, 0, "Calc", &engine);
    qmlRegisterSingletonInstance("ReBreeze.Calculator", 1, 0, "Units", &units);

    // development: the test drives the window and puts its pictures here
    const QString test = TEST_ENV("REBREEZE_CALCULATOR_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.Calculator", 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_CALCULATOR_SHOTS"));
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
