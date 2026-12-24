/*
    ReBreeze Store: find, install, update and remove apps (Flathub and the
    distribution's packages) in the ReBreeze look.

      rebreeze-store                 the window (a second start brings the
                                     open window to the front)
      rebreeze-store --updates       opens with the updates page
      rebreeze-store --notifier      the update watcher in the system tray
                                     (started with the session)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "testhooks.h"
#include "notifier.h"
#include "store.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <KWindowSystem>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.store"_s;

// the open window, for a second start
class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Store")
public:
    QQmlApplicationEngine *engine = nullptr;
public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &token, const QString &page)
    {
        if (!engine || engine->rootObjects().isEmpty()) return;
        auto *win = qobject_cast<QQuickWindow *>(engine->rootObjects().first());
        if (!win) return;
        if (!page.isEmpty()) QMetaObject::invokeMethod(win, "showPage", Q_ARG(QVariant, page));
        if (!token.isEmpty()) KWindowSystem::setCurrentXdgActivationToken(token);
        win->show();
        win->raise();
        win->requestActivate();
        KWindowSystem::activateWindow(win);
    }
};
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-store");
    // tests (test build only, testhooks.h): the translation of the build, not an installed one
    if (!TEST_ENV("REBREEZE_STORE_TEST").isEmpty() && !TEST_ENV("REBREEZE_LOCALE_DIR").isEmpty())
        KLocalizedString::addDomainLocaleDir("rebreeze-store", TEST_ENV("REBREEZE_LOCALE_DIR"));
    app.setWindowIcon(QIcon::fromTheme(u"plasmadiscover"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.store"_s);

    KAboutData about(u"rebreeze-store"_s, i18n("Store"), u"0.1"_s, i18n("Find, install and update apps in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.store"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"updates"_s, i18n("Open the updates page")});
    parser.addOption({u"notifier"_s, i18n("Watch for updates and show them in the system tray")});
    parser.addPositionalArgument(u"app"_s, i18n("An app id to show (e.g. org.kde.krita)"), u"[app]"_s);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);
    const QString startPage = parser.isSet(u"updates"_s) ? u"updates"_s : parser.positionalArguments().value(0);

    auto bus = QDBusConnection::sessionBus();
    if (parser.isSet(u"notifier"_s)) {
        // only one watcher: a second start looks for updates right away
        if (!bus.registerService(Notifier::service)) {
            QDBusMessage msg = QDBusMessage::createMethodCall(Notifier::service, u"/Notifier"_s, u"org.kde.rebreeze.StoreNotifier"_s, u"check"_s);
            bus.call(msg, QDBus::Block, 3000);
            return 0;
        }
        app.setQuitOnLastWindowClosed(false);
        app.setDesktopFileName(u"org.kde.rebreeze.store.notifier"_s);
        Notifier notifier;
        bus.registerObject(u"/Notifier"_s, &notifier, QDBusConnection::ExportScriptableSlots);
        return app.exec();
    }

    const QString test = TEST_ENV("REBREEZE_STORE_TEST");
    if (test.isEmpty() && !bus.registerService(kService)) {
        QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Store"_s, u"org.kde.rebreeze.Store"_s, u"activate"_s);
        msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN") << startPage;
        bus.call(msg, QDBus::Block, 3000);
        return 0;
    }
    Instance instance;
    bus.registerObject(u"/Store"_s, &instance, QDBusConnection::ExportScriptableSlots);

    Glass::applyControlStyle();

    Store store;
    QQmlApplicationEngine engine;
    instance.engine = &engine;
    KLocalization::setupLocalizedContext(&engine);
    qmlRegisterSingletonInstance("ReBreeze.Store", 1, 0, "Store", &store);
    qmlRegisterType<AppModel>("ReBreeze.Store", 1, 0, "AppModel");
    engine.rootContext()->setContextProperty(u"startPage"_s, startPage);
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_STORE_SHOTS"));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}

#include "main.moc"
