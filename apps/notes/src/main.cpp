/*
    ReBreeze Notes: sticky notes on the desktop

      rebreeze-notes                  the overview and the notes on the
                                      desktop (a second start brings the
                                      running overview up)
      rebreeze-notes --new            a new note (also in the running one)
      rebreeze-notes --background     only the notes, no overview; stays
                                      when every window is closed (started
                                      with the session by the systemd user
                                      unit that notes.sh install sets up)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "desktop.h"
#include "glass.h"
#include "noteeditor.h"
#include "notestore.h"
#include "testhooks.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QIcon>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlNetworkAccessManagerFactory>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.notes"_s;

// A note (imported, synced) must not make the program reach the network:
// the text field loads the pictures of a note by itself, remote ones
// too. Only local and built-in addresses get through.
class OfflineAccessManager : public QNetworkAccessManager
{
public:
    using QNetworkAccessManager::QNetworkAccessManager;

protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *body) override
    {
        const QString scheme = request.url().scheme();
        if (scheme == u"file" || scheme == u"qrc" || scheme == u"data") return QNetworkAccessManager::createRequest(op, request, body);
        QNetworkRequest blocked(request);
        blocked.setUrl(QUrl(u"blocked:/"_s));
        return QNetworkAccessManager::createRequest(op, blocked, body);
    }
};

class OfflineFactory : public QQmlNetworkAccessManagerFactory
{
public:
    QNetworkAccessManager *create(QObject *parent) override { return new OfflineAccessManager(parent); }
};
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-notes");
    app.setWindowIcon(QIcon::fromTheme(u"view-pim-notes"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.notes"_s);
    // the notes stay on the desktop when the overview is closed: the
    // windows decide when the program ends (Main.qml)
    app.setQuitOnLastWindowClosed(false);

    KAboutData about(u"rebreeze-notes"_s, i18n("Notes"), u"0.1"_s, i18n("Sticky notes on the desktop"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.notes"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"background"_s, i18n("Show only the notes, without the overview, and keep running")});
    parser.addOption({u"new"_s, i18n("Start a new note")});
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);
    const bool background = parser.isSet(u"background"_s);
    const bool newNote = parser.isSet(u"new"_s);

    // development: the test drives the windows, in a private session (test build only, testhooks.h)
    const QString test = TEST_ENV("REBREEZE_NOTES_TEST");

    auto bus = QDBusConnection::sessionBus();
    Desktop desktop(background);
    if (!bus.registerService(kService)) {
        // already running: hand over to it
        if (background && !newNote) return 0;
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Notes"_s, u"org.kde.rebreeze.Notes"_s, newNote ? u"newNote"_s : u"activateHub"_s);
        msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        bus.call(msg, QDBus::Block, 3000);
        return 0;
    }
    bus.registerObject(u"/Notes"_s, &desktop, QDBusConnection::ExportScriptableSlots);
    desktop.start();

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();

    NoteStore store;
    Settings settings;

    QQmlApplicationEngine qml;
    OfflineFactory offline;
    qml.setNetworkAccessManagerFactory(&offline);
    KLocalization::setupLocalizedContext(&qml);
    const char *uri = "ReBreeze.Notes";
    qmlRegisterSingletonInstance(uri, 1, 0, "Notes", &store);
    qmlRegisterSingletonInstance(uri, 1, 0, "Desktop", &desktop);
    qmlRegisterSingletonInstance(uri, 1, 0, "Settings", &settings);
    qmlRegisterType<NoteFilter>(uri, 1, 0, "NoteFilter");
    qmlRegisterType<NoteEditor>(uri, 1, 0, "NoteEditor");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_NOTES_SHOTS"));
    qml.rootContext()->setContextProperty(u"startNew"_s, newNote);

    QObject::connect(&app, &QCoreApplication::aboutToQuit, &store, [&] {
        store.flush();
        desktop.stop();
    });

    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    return app.exec();
}
