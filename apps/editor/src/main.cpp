/*
    ReBreeze Editor: a text and code editor with tabs.

      rebreeze-editor [files…]           opens the files (in a running editor, if there is one)
      rebreeze-editor --line 42 file     at that line
      rebreeze-editor --new-instance     a window of its own

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "app.h"
#include "config.h"
#include "document.h"
#include "editorview.h"
#include "findinfiles.h"
#include "glass.h"
#include "testhooks.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QFileInfo>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>

using namespace Qt::StringLiterals;

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-editor");
    app.setWindowIcon(QIcon::fromTheme(u"accessories-text-editor"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.editor"_s);

    KAboutData about(u"rebreeze-editor"_s, i18n("Editor"), u"0.1"_s, i18n("A text and code editor in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.editor"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addPositionalArgument(u"files"_s, i18n("Files to open"), u"[files…]"_s);
    parser.addOption({u"line"_s, i18n("Go to this line in the (first) file"), i18n("line")});
    parser.addOption({{u"n"_s, u"new-instance"_s}, i18n("Open a window of its own instead of using a running editor")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    QStringList files;
    for (const QString &arg : parser.positionalArguments()) {
        const QUrl url(arg);
        files << QFileInfo(url.isLocalFile() ? url.toLocalFile() : arg).absoluteFilePath();
    }
    const QString test = TEST_ENV("REBREEZE_EDITOR_TEST");

    // one window for all: an editor that already runs takes the files
    if (test.isEmpty() && !parser.isSet(u"new-instance"_s) && App::handOver(files)) return 0;

    Glass::applyControlStyle();

    Config config;
    App appTools(files, parser.value(u"line"_s).toInt());
    // only an editor that is the one others hand their files to keeps the session
    if (test.isEmpty()) appTools.setOwnsSession(!parser.isSet(u"new-instance"_s) && appTools.registerService());

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    Document::setEngine(&engine);
    qmlRegisterType<Document>("ReBreeze.Editor", 1, 0, "Document");
    qmlRegisterType<EditorView>("ReBreeze.Editor", 1, 0, "EditorView");
    qmlRegisterType<FindInFiles>("ReBreeze.Editor", 1, 0, "FindInFiles");
    qmlRegisterType<WorkspaceModel>("ReBreeze.Editor", 1, 0, "WorkspaceModel");
    qmlRegisterSingletonInstance("ReBreeze.Editor", 1, 0, "Config", &config);
    qmlRegisterSingletonInstance("ReBreeze.Editor", 1, 0, "App", &appTools);

    // development: the test drives the window and puts its pictures here
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.Editor", 1, 0, "TestTools", &testTools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_EDITOR_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) return 1;
    return app.exec();
}
