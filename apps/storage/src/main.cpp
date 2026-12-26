/*
    ReBreeze Storage

      rebreeze-storage                  the window
      rebreeze-storage --page cleanup   … on that page (overview, cleanup,
                                        snapshots, automatic)
      rebreeze-storage --auto           the automatic clean-up and the
                                        low-space warning, without a window
                                        (what the systemd user timer runs)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "autoclean.h"
#include "glass.h"
#include "storage.h"
#include "sys.h"
#include "testhooks.h"
#ifdef REBREEZE_TEST_HOOKS
#include "testtools.h"
#endif

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDateTime>
#include <QEventLoop>
#include <QIcon>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTextStream>
#include <QTimer>

using namespace Qt::StringLiterals;

namespace
{
// the timer's run: rules, warning, and (if the warning is clicked) the window
int runAuto()
{
    const AutoReport r = AutoClean::run(QDateTime::currentSecsSinceEpoch());
    QTextStream out(stdout);
    if (r.ran) {
        out << (r.lowSpace ? "automatic clean-up (low space)" : "automatic clean-up") << '\n';
        for (const QString &line : r.done) out << "  " << line << '\n';
        for (const QString &line : r.errors) out << "  error: " << line << '\n';
    }
    if (r.warned) out << "warning: " << r.warning << '\n';
    out.flush();
    if (!r.warned || Paths::testMode()) return 0;
    // a while for a click on the warning: then the window opens
    WarningWaiter waiter;
    if (waiter.wait(5 * 60 * 1000)) QProcess::startDetached(QCoreApplication::applicationFilePath(), {u"--page"_s, u"overview"_s});
    return 0;
}
}

int main(int argc, char **argv)
{
    // "rebreeze-storage --has-test-hooks": 0 in a test build, 1 otherwise (tests/run.sh asks)
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    bool autoRun = false;
    for (int i = 1; i < argc; ++i)
        if (qstrcmp(argv[i], "--auto") == 0) autoRun = true;
    if (autoRun) {
        QCoreApplication app(argc, argv);
        KLocalizedString::setApplicationDomain("rebreeze-storage");
        return runAuto();
    }

    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-storage");
    app.setWindowIcon(QIcon::fromTheme(u"drive-harddisk"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.storage"_s);

    KAboutData about(u"rebreeze-storage"_s, i18n("Storage"), u"0.1"_s, i18n("See what takes space on the disks and free it safely"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.storage"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"auto"_s, i18n("Run the automatic clean-up and the low-space warning without a window")});
    parser.addOption({u"page"_s, i18n("Open this page: overview, cleanup, snapshots or automatic"), u"page"_s});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();

    Config config;
    Storage storage(&config);

    QQmlApplicationEngine qml;
    KLocalization::setupLocalizedContext(&qml);
    const char *uri = "ReBreeze.Storage";
    qmlRegisterSingletonInstance(uri, 1, 0, "Storage", &storage);
    qmlRegisterSingletonInstance(uri, 1, 0, "Config", &config);
    qmlRegisterUncreatableType<Category>(uri, 1, 0, "Category", u"from Storage.categories"_s);

    // development: the test drives the window
    const QString test = TEST_ENV("REBREEZE_STORAGE_TEST_QML");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_STORAGE_SHOTS"));
    qml.rootContext()->setContextProperty(u"startPage"_s, parser.value(u"page"_s));
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
