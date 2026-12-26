/*
    ReBreeze Backup

      rebreeze-backup                 the window (a second start brings the
                                      running window up)
      rebreeze-backup --page restore  … on that page (overview, restore,
                                      snapshots, setup)
      rebreeze-backup --scheduled     the background part, started by the
                                      systemd user timer: backs up if one is
                                      due and the computer may (battery,
                                      metered network), then quits
      rebreeze-backup --watch         stays and backs up when the backup
                                      drive is plugged in (user service)
      rebreeze-backup --now           one backup now, without a window

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "backups.h"
#include "common.h"
#include "engine.h"
#include "glass.h"
#include "settings.h"
#include "snapper.h"
#include "system.h"
#include "testhooks.h"
#include "timeline.h"

#include <KAboutData>
#include <KFormat>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTimer>
#include <QWindow>

#include <cstring>
#include <memory>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.backup"_s;

// a second start brings this window up
class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Backup")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &token, const QString &page)
    {
        if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
        Q_EMIT activateRequested(page);
    }
Q_SIGNALS:
    void activateRequested(const QString &page);
};

// sizes and dates for QML, in the language of the app
class Format : public QObject
{
    Q_OBJECT
    // changes every half minute (and when the test moves the clock): name
    // it in bindings that show "5 minutes ago"
    Q_PROPERTY(int tick READ tick NOTIFY ticked)
public:
    explicit Format(QObject *parent = nullptr)
        : QObject(parent)
    {
        auto *t = new QTimer(this);
        t->start(30000);
        connect(t, &QTimer::timeout, this, &Format::touch);
    }
    int tick() const { return m_tick; }
    Q_INVOKABLE void touch()
    {
        ++m_tick;
        Q_EMIT ticked();
    }
Q_SIGNALS:
    void ticked();

private:
    int m_tick = 0;

public:
    Q_INVOKABLE QString size(qint64 bytes) const
    {
        return bytes < 0 ? QString() : KFormat().formatByteSize(double(bytes), 1);
    }
    Q_INVOKABLE QString date(const QDateTime &t) const { return QLocale().toString(t, QLocale::ShortFormat); }
    Q_INVOKABLE QString day(const QDateTime &t) const
    {
        const QDate d = t.date(), today = Backup::now().date();
        if (d == today) return i18n("Today");
        if (d == today.addDays(-1)) return i18n("Yesterday");
        return QLocale().toString(d, u"dddd, d MMMM yyyy"_s);
    }
    Q_INVOKABLE QString time(const QDateTime &t) const { return QLocale().toString(t.time(), QLocale::ShortFormat); }
    // "5 minutes ago", "in 3 hours"
    Q_INVOKABLE QString relative(const QDateTime &t) const
    {
        if (!t.isValid()) return {};
        const qint64 s = Backup::now().secsTo(t);
        const qint64 a = std::abs(s);
        if (a < 60) return s <= 0 ? i18n("just now") : i18n("now");
        QString span;
        if (a < 3600) span = i18np("1 minute", "%1 minutes", a / 60);
        else if (a < 86400) span = i18np("1 hour", "%1 hours", a / 3600);
        else span = i18np("1 day", "%1 days", a / 86400);
        return s < 0 ? i18nc("time span in the past", "%1 ago", span) : i18nc("time span in the future", "in %1", span);
    }
    Q_INVOKABLE bool valid(const QDateTime &t) const { return t.isValid() && t.toMSecsSinceEpoch() > 0; }
    Q_INVOKABLE QString pretty(const QString &path) const { return Backup::prettyPath(path); }
    Q_INVOKABLE QString expand(const QString &path) const { return Backup::expandPath(path); }
    Q_INVOKABLE QString home() const { return QDir::homePath(); }
    Q_INVOKABLE qint64 nowMs() const { return Backup::now().toMSecsSinceEpoch(); }
};

bool hasArg(int argc, char **argv, const char *name)
{
    for (int i = 1; i < argc; ++i)
        if (std::strcmp(argv[i], name) == 0) return true;
    return false;
}
}

int main(int argc, char **argv)
{
    // "rebreeze-backup --has-test-hooks": 0 in a test build, 1 otherwise (tests/run.sh asks)
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    // the background modes need no display
    const bool headless = hasArg(argc, argv, "--scheduled") || hasArg(argc, argv, "--watch") || hasArg(argc, argv, "--now");
    std::unique_ptr<QCoreApplication> app;
    if (headless) app = std::make_unique<QCoreApplication>(argc, argv);
    else app = std::make_unique<QApplication>(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-backup");
    if (!headless) {
        QGuiApplication::setWindowIcon(QIcon::fromTheme(u"preferences-system-backup"_s));
        QGuiApplication::setDesktopFileName(u"org.kde.rebreeze.backup"_s);
    }

    KAboutData about(u"rebreeze-backup"_s, i18n("Backup"), u"0.1"_s, i18n("Back up your files and restore them"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.backup"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    parser.addOption({u"scheduled"_s, i18n("Back up if one is due (the systemd timer)")});
    parser.addOption({u"watch"_s, i18n("Stay and back up when the backup drive is plugged in")});
    parser.addOption({u"now"_s, i18n("Back up now, without a window")});
    parser.addOption({u"page"_s, i18n("Open this page: overview, restore, snapshots or setup"), u"page"_s});
    about.setupCommandLine(&parser);
    parser.process(*app);
    about.processCommandLine(&parser);

    Settings settings;
    System system;
    Drives drives;
    Backups backups(&settings, &system, &drives);

    if (parser.isSet(u"scheduled"_s)) return backups.runScheduled(false);
    if (parser.isSet(u"now"_s)) {
        QObject::connect(&backups, &Backups::finished, app.get(), [&](bool ok, const QString &msg) {
            if (!msg.isEmpty()) qWarning().noquote() << msg;
            app->exit(ok ? 0 : 1);
        });
        backups.backupNow();
        if (!backups.running()) return 1;
        return app->exec();
    }
    if (parser.isSet(u"watch"_s)) {
        QObject::connect(&drives, &Drives::plugged, &backups, [&](const QString &uuid) {
            settings.reload();
            if (settings.targetKind() == u"drive" && uuid == settings.targetDrive()) backups.runScheduled(true);
        });
        // also catch up on what is due while it runs
        backups.runScheduled(false);
        return app->exec();
    }

    const QString page = parser.value(u"page"_s);
    // development: the test drives the window (a test build only)
    const QString test = TEST_ENV("REBREEZE_BACKUP_TEST");
    auto bus = QDBusConnection::sessionBus();
    Instance instance;
    if (test.isEmpty()) {
        if (!bus.registerService(kService)) {
            QDBusMessage msg = QDBusMessage::createMethodCall(kService, u"/Backup"_s, u"org.kde.rebreeze.Backup"_s, u"activate"_s);
            msg << qEnvironmentVariable("XDG_ACTIVATION_TOKEN") << page;
            bus.call(msg, QDBus::Block, 3000);
            return 0;
        }
        bus.registerObject(u"/Backup"_s, &instance, QDBusConnection::ExportScriptableSlots);
    }

    Glass::applyControlStyle();
    system.applyTheme(settings.theme());
    QString theme = settings.theme();
    QObject::connect(&settings, &Settings::changed, &system, [&] {
        if (settings.theme() == theme) return;
        theme = settings.theme();
        system.applyTheme(theme);
    });

    Timeline timeline(&backups);
    Snapper snapper;
    Format format;

    QQmlApplicationEngine qml;
    KLocalization::setupLocalizedContext(&qml);
    const char *uri = "ReBreeze.Backup";
    qmlRegisterSingletonInstance(uri, 1, 0, "Settings", &settings);
    qmlRegisterSingletonInstance(uri, 1, 0, "System", &system);
    qmlRegisterSingletonInstance(uri, 1, 0, "Drives", &drives);
    qmlRegisterSingletonInstance(uri, 1, 0, "Backups", &backups);
    qmlRegisterSingletonInstance(uri, 1, 0, "Timeline", &timeline);
    qmlRegisterSingletonInstance(uri, 1, 0, "Snapper", &snapper);
    qmlRegisterSingletonInstance(uri, 1, 0, "Format", &format);
    qmlRegisterSingletonInstance(uri, 1, 0, "Instance", &instance);
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance(uri, 1, 0, "TestTools", &testTools);
#endif
    qml.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_BACKUP_SHOTS"));
    qml.rootContext()->setContextProperty(u"startPage"_s, page);
    qml.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (qml.rootObjects().isEmpty()) return 1;
    backups.refresh();
    snapper.refresh();
    return app->exec();
}

#include "main.moc"
