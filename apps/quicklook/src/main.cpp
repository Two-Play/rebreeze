/*
    ReBreeze quick preview: a look at a file without starting its app.

      rebreeze-quicklook <file>                 that file
      rebreeze-quicklook <file> --list <files…> that file, the arrow keys go
                                                through the list
      rebreeze-quicklook --list <files…>        the first of the list

    One process for all: a second start hands its files over D-Bus
    (org.kde.rebreeze.quicklook, see preview.h) to the running one, which
    reuses its window. Hidden for a few minutes, it quits.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "placement.h"
#include "preview.h"
#include "testhooks.h"
#include "thumbnails.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QIcon>
#include <QKeyEvent>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QQmlNetworkAccessManagerFactory>
#ifdef REBREEZE_TEST_HOOKS
#include <QProcess>
#endif
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.quicklook"_s;
const QString kPath = u"/QuickLook"_s;
// how long a hidden preview waits for the next file before it quits
constexpr int kIdleQuit = 5 * 60 * 1000;
}

// A previewed file must not make the program reach the network: Qt Quick
// loads the pictures of rich text and Markdown, and remote images, by
// itself. Only local and built-in addresses get through.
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

#ifdef REBREEZE_TEST_HOOKS
// development (test build only): the test drives the window and saves pictures of it
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path)
    {
        auto *quick = qobject_cast<QQuickWindow *>(window);
        return quick && quick->grabWindow().save(path);
    }
    // a key press as if typed (to the item with the keyboard focus)
    Q_INVOKABLE void key(QWindow *window, int key, int modifiers, const QString &text)
    {
        QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
        QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
        QCoreApplication::sendEvent(window, &press);
        QCoreApplication::sendEvent(window, &release);
    }
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLatin1().constData()); }
    // this program again, as a second start would be
    Q_INVOKABLE void startAgain(const QStringList &args)
    {
        QProcess::startDetached(QCoreApplication::applicationFilePath(), args);
    }
};
#endif

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    // QApplication: KIO's open-with dialog is a widget
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-quicklook");
    app.setWindowIcon(QIcon::fromTheme(u"view-preview"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.quicklook"_s);
    app.setQuitOnLastWindowClosed(false);

    KAboutData about(u"rebreeze-quicklook"_s, i18n("Quick Preview"), u"0.1"_s, i18n("A look at a file without opening its app"),
                     KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.quicklook"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"list"_s, i18n("The files after the first are the ones the arrow keys go through")});
    parser.addPositionalArgument(u"file"_s, i18n("The file to show"), u"<file> [--list files…]"_s);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    QStringList args;
    for (const QString &arg : parser.positionalArguments()) {
        const QUrl url = QUrl::fromUserInput(arg, QDir::currentPath(), QUrl::AssumeLocalFile);
        if (url.isValid()) args.append(url.toString());
    }
    QStringList files = args;
    int index = 0;
    if (parser.isSet(u"list"_s) && args.size() > 1) {
        // <file> --list a b c: the file among the others
        files = args.mid(1);
        index = int(files.indexOf(args.first()));
        if (index < 0) {
            files.prepend(args.first());
            index = 0;
        }
    }

    // test build only (testhooks.h)
    const QString test = TEST_ENV("REBREEZE_QUICKLOOK_TEST");
    if (files.isEmpty() && test.isEmpty()) {
        parser.showHelp(1);
    }

    Preview preview;
    auto bus = QDBusConnection::sessionBus();
    if (!bus.registerService(kService)) {
        // already running: it shows the files
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, kPath, u"org.kde.rebreeze.QuickLook"_s, u"show"_s);
        msg << files << index << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        bus.call(msg, QDBus::Block, 5000);
        return 0;
    }
    bus.registerObject(kPath, &preview, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals);

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();
    // created here, so it lives in the main thread (the provider runs in others)
    Thumbnailer::self();

    // hidden for a while: quit (the next file starts it again)
    QTimer idle;
    idle.setSingleShot(true);
    idle.setInterval(kIdleQuit);
    QObject::connect(&idle, &QTimer::timeout, &app, &QCoreApplication::quit);
    QObject::connect(&preview, &Preview::shownChanged, &idle, [&](bool shown) {
        if (shown || !test.isEmpty()) idle.stop();
        else idle.start();
    });

    Placement placement;
    QQmlApplicationEngine qml;
    OfflineFactory offline;
    qml.setNetworkAccessManagerFactory(&offline);
    KLocalization::setupLocalizedContext(&qml);
    qml.addImageProvider(u"thumb"_s, new ThumbProvider);
    const char *uri = "ReBreeze.QuickLook";
    qmlRegisterSingletonInstance(uri, 1, 0, "Preview", &preview);
    qmlRegisterSingletonInstance(uri, 1, 0, "Placement", &placement);
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_QUICKLOOK_SHOTS"));
    qml.rootContext()->setContextProperty(u"testMode"_s, !test.isEmpty());
    qml.rootContext()->setContextProperty(u"testDir"_s, TEST_ENV("REBREEZE_QUICKLOOK_DIR"));
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    if (!files.isEmpty()) preview.show(files, index, qEnvironmentVariable("XDG_ACTIVATION_TOKEN"));
    return app.exec();
}

#include "main.moc"
