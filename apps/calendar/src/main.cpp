/*
    ReBreeze Calendar

      rebreeze-calendar                    the window (a second start brings
                                           the running calendar's window up)
      rebreeze-calendar --date 2026-12-24  … on that day
      rebreeze-calendar file.ics           … and imports the file (it asks where to)
      rebreeze-calendar --background       the background part: no window at
                                           first, shows reminders, and stays
                                           when the window is closed (started
                                           by the systemd user unit that
                                           calendar.sh install sets up)
      rebreeze-calendar --events 2026-12-01 2026-12-31
                                           prints the events of these days as
                                           JSON and quits; no window, nothing
                                           is written (the date applet in the
                                           panel asks this way)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "dates.h"
#include "glass.h"
#include "reminders.h"
#include "store.h"
#include "system.h"
#include "testhooks.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QFileInfo>
#include <QIcon>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>

#include <cstdio>
#include <cstring>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.calendar"_s;

// --events FROM TO: the visible events of these days, for the panel
int printEvents(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-calendar");
    const QStringList args = app.arguments();
    const int at = args.indexOf(u"--events"_s);
    const QDate from = Dates::day(args.value(at + 1)), to = Dates::day(args.value(at + 2));
    if (!from.isValid() || !to.isValid() || to < from || from.daysTo(to) > 400) {
        std::fputs("usage: rebreeze-calendar --events YYYY-MM-DD YYYY-MM-DD (at most 400 days)\n", stderr);
        return 2;
    }
    Dates dates;
    Store store(Store::ReadOnly);
    // the panel has its own holidays (Plasma's calendar plugins)
    const QList<Occurrence> all = store.occurrences(QDateTime(from, QTime(0, 0)), QDateTime(to.addDays(1), QTime(0, 0)), false);
    QJsonArray out;
    for (const Occurrence &o : all) {
        if (out.size() >= 2000) break;
        out << QJsonObject{{u"title"_s, o.title.isEmpty() ? i18n("(No title)") : o.title},
                           {u"location"_s, o.location},
                           {u"start"_s, o.start.toString(u"yyyy-MM-ddTHH:mm"_s)},
                           {u"end"_s, o.end.toString(u"yyyy-MM-ddTHH:mm"_s)},
                           {u"allDay"_s, o.allDay},
                           {u"color"_s, o.color}};
    }
    std::fputs(QJsonDocument(out).toJson(QJsonDocument::Compact).constData(), stdout);
    std::fputc('\n', stdout);
    return 0;
}
}

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    for (int i = 1; i < argc; ++i)
        if (std::strcmp(argv[i], "--events") == 0) return printEvents(argc, argv);

    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-calendar");
    app.setWindowIcon(QIcon::fromTheme(u"view-calendar"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.calendar"_s);
    // the background part stays; the window quits by itself when it is not that
    app.setQuitOnLastWindowClosed(false);

    KAboutData about(u"rebreeze-calendar"_s, i18n("Calendar"), u"0.1"_s, i18n("Events in a month, week, day and agenda view, with reminders"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.calendar"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"background"_s, i18n("Run in the background without a window, to show reminders")});
    parser.addOption({u"date"_s, i18n("Open on this day (YYYY-MM-DD)"), u"date"_s});
    parser.addOption({u"events"_s, i18n("Print the events from this day to another as JSON and quit: --events FROM TO"), u"from"_s});
    parser.addPositionalArgument(u"files"_s, i18n("Calendar files (.ics) to import"), u"[files…]"_s);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);
    const bool background = parser.isSet(u"background"_s);
    const QString startDay = Dates::day(parser.value(u"date"_s)).isValid() ? parser.value(u"date"_s) : QString();
    QStringList files;
    for (const QString &f : parser.positionalArguments()) {
        const QFileInfo info(QUrl(f).isLocalFile() ? QUrl(f).toLocalFile() : f);
        if (info.isFile()) files << info.absoluteFilePath();
    }

    // development: the test drives the window, on a test clock
    const QString test = TEST_ENV("REBREEZE_CALENDAR_TEST");
    Dates dates(!test.isEmpty());

    auto bus = QDBusConnection::sessionBus();
    Instance instance;
    if (test.isEmpty()) {
        if (!bus.registerService(kService)) {
            // already running (the background part, or an open window)
            QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Calendar"_s, u"org.kde.rebreeze.Calendar"_s, background ? u"background"_s : u"activate"_s);
            if (!background) msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN") << startDay << files;
            bus.call(msg, QDBus::Block, 3000);
            return 0;
        }
        bus.registerObject(u"/Calendar"_s, &instance, QDBusConnection::ExportScriptableSlots);
    }

    // ReBreeze.Style, or KDE's own controls if the user chose those
    Glass::applyControlStyle();

    Config config;
    System system(background);
    QObject::connect(&instance, &Instance::backgroundRequested, &system, [&system] { system.setBackground(true); });
    system.applyTheme(config.theme());

    Store store;
    store.ensureDefault();
    auto applyDefaults = [&] {
        store.setProperty("defaultReminder", config.defaultReminder());
        store.setProperty("defaultDuration", config.defaultDuration());
        store.setProperty("defaultCalendar", config.defaultCalendar());
    };
    applyDefaults();
    QString theme = config.theme();
    QObject::connect(&config, &Config::changed, &system, [&] {
        applyDefaults();
        if (config.theme() == theme) return;
        theme = config.theme();
        system.applyTheme(theme);
    });

    Reminders reminders(&store);
    QObject::connect(&reminders, &Reminders::due, &system, &System::remind);

    QQmlApplicationEngine qml;
    KLocalization::setupLocalizedContext(&qml);
    const char *uri = "ReBreeze.Calendar";
    qmlRegisterSingletonInstance(uri, 1, 0, "Dates", &dates);
    qmlRegisterSingletonInstance(uri, 1, 0, "Config", &config);
    qmlRegisterSingletonInstance(uri, 1, 0, "System", &system);
    qmlRegisterSingletonInstance(uri, 1, 0, "Store", &store);
    qmlRegisterSingletonInstance(uri, 1, 0, "Reminders", &reminders);
    qmlRegisterSingletonInstance(uri, 1, 0, "Instance", &instance);

#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_CALENDAR_SHOTS"));
    qml.rootContext()->setContextProperty(u"startDay"_s, startDay);
    qml.rootContext()->setContextProperty(u"startFiles"_s, files);
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    // only now, with the window there for "Open": what is due is shown
    reminders.check();
    return app.exec();
}
