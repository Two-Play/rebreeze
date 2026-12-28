/*
    ReBreeze Clipboard: the clipboard history and the emoji picker, two
    small popups at the pointer.

      rebreeze-clipboard --history   show the clipboard history (Meta+V)
      rebreeze-clipboard --emoji     show the emoji picker (Meta+.)
      rebreeze-clipboard --quit      end the program that runs
      rebreeze-clipboard --shortcuts enable|disable|status
                                     give Meta+V and Meta+. to this program,
                                     or back (see shortcuts.h)
      rebreeze-clipboard --paste on|off|status
                                     whether choosing an entry also sends the
                                     paste keys to the focused window (off
                                     until turned on, see paster.h)

    The first call stays in the background, later ones only tell it what
    to show. It keeps no clipboard history of its own and does not watch
    the clipboard: the history is Klipper's (see history.h).

    Test build only (testhooks.h): REBREEZE_CLIPBOARD_TEST=<file.qml> also
    loads that file (tests/run.sh), REBREEZE_CLIPBOARD_SHOTS=<folder> is
    where it puts its pictures, REBREEZE_CLIPBOARD_EMOJI=<folder> where the
    dictionaries are, --test-target <file> is a plain window with a text
    field that writes what it holds to the file, --test-press v|period
    presses Meta+V or Meta+. through KWin's fake input (tests/shortcuts.sh),
    and every popup shown is noted in <XDG_CACHE_HOME>/../started-<pid>.log.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "emoji.h"
#include "glass.h"
#include "history.h"
#include "popup.h"
#include "shortcuts.h"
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
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>
#include <QTextStream>

using namespace Qt::StringLiterals;

namespace
{
const QString Service = u"org.kde.rebreeze.clipboard"_s;

bool tell(const QString &method)
{
    const QDBusMessage m = QDBusMessage::createMethodCall(Service, u"/Popup"_s, Service, method);
    return QDBusConnection::sessionBus().call(m, QDBus::Block, 3000).type() == QDBusMessage::ReplyMessage;
}
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    for (int i = 1; i + 1 < argc; ++i) {
        if (qstrcmp(argv[i], "--shortcuts") == 0) {
            QCoreApplication app(argc, argv);
            return Shortcuts::run(QString::fromLocal8Bit(argv[i + 1]),
                                  QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/rebreeze/backup/clipboard-shortcuts.json"_s);
        }
    }
    for (int i = 1; i + 1 < argc; ++i) {
        if (qstrcmp(argv[i], "--paste") == 0) {
            QCoreApplication app(argc, argv);
            const QByteArray verb(argv[i + 1]);
            if (verb == "on" || verb == "off") Popup::setPasteWanted(verb == "on");
            else if (verb != "status") return 64;
            QTextStream(stdout) << (Popup::pasteWanted() ? "pasting: on\n" : "pasting: off (copy only)\n");
            return 0;
        }
    }
#ifdef REBREEZE_TEST_HOOKS
    for (int i = 1; i + 1 < argc; ++i)
        if (qstrcmp(argv[i], "--test-target") == 0) return TestTools::target(argc, argv, QString::fromLocal8Bit(argv[i + 1]));
    for (int i = 1; i + 1 < argc; ++i)
        if (qstrcmp(argv[i], "--test-press") == 0) return TestTools::press(argc, argv, QString::fromLocal8Bit(argv[i + 1]));
#endif

    // NativeMenu (ReBreeze.Ui) is a real QMenu: a QApplication
    QApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    KLocalizedString::setApplicationDomain("rebreeze-clipboard");
    app.setDesktopFileName(u"org.kde.rebreeze.clipboard"_s);

    KAboutData about(u"rebreeze-clipboard"_s, i18n("Clipboard"), u"0.1"_s, i18n("The clipboard history and the emoji picker of the desktop"),
                     KAboutLicense::GPL);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"history"_s, i18n("Show the clipboard history")});
    parser.addOption({u"emoji"_s, i18n("Show the emoji picker")});
    parser.addOption({u"quit"_s, i18n("End the program that runs in the background")});
    parser.addOption({u"paste"_s, i18n("Paste the chosen entry into the focused window (on), only copy it (off), or show which it is (status)"), u"on|off|status"_s});
    parser.addOption({u"shortcuts"_s, i18n("Give Meta+V and Meta+. to this program (enable), give them back (disable) or show who has them (status)"), u"verb"_s});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    const QString method = parser.isSet(u"emoji"_s) ? u"showEmoji"_s : u"showHistory"_s;
    const bool show = parser.isSet(u"emoji"_s) || parser.isSet(u"history"_s);
    const bool running = QDBusConnection::sessionBus().interface() && QDBusConnection::sessionBus().interface()->isServiceRegistered(Service);
    if (parser.isSet(u"quit"_s)) {
        if (running) tell(u"quit"_s);
        return 0;
    }
    if (running) return tell(method) ? 0 : 1;

    Glass::applyControlStyle();
    Glass::self()->use();

    QString folder = TEST_ENV("REBREEZE_CLIPBOARD_EMOJI");
    if (folder.isEmpty()) folder = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"plasma/emoji"_s, QStandardPaths::LocateDirectory);
    Emoji emoji(folder, KLocalizedString::languages());
    Popup popup(&emoji);
    if (!popup.registerOn()) {
        QTextStream(stderr) << "rebreeze-clipboard: cannot take the name org.kde.rebreeze.clipboard on the session bus.\n";
        return 1;
    }

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.Clipboard", 1, 0, "Popup", &popup);
    qmlRegisterUncreatableType<History>("ReBreeze.Clipboard", 1, 0, "History", u"from Popup.history"_s);
    qmlRegisterUncreatableType<Emoji>("ReBreeze.Clipboard", 1, 0, "Emoji", u"from Popup.emoji"_s);

    const QString test = TEST_ENV("REBREEZE_CLIPBOARD_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools tools(&popup);
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.Clipboard", 1, 0, "Tools", &tools);
#endif
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_CLIPBOARD_SHOTS"));
    // the log of the stand-in for Klipper (tests/fake-klipper.py), when that run uses one
    engine.rootContext()->setContextProperty(u"klipperLog"_s, TEST_ENV("REBREEZE_TEST_KLIPPERLOG"));

    engine.load(QUrl(u"qrc:/qml/Main.qml"_s));
    if (engine.rootObjects().isEmpty()) return 1;
    if (!test.isEmpty()) engine.load(QUrl::fromLocalFile(test));
#ifdef REBREEZE_TEST_HOOKS
    TestTools::logShown(&popup);
#endif
    if (show) QMetaObject::invokeMethod(&popup, method.toUtf8().constData(), Qt::QueuedConnection);
    return app.exec();
}
