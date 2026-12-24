/*
    Which ends of an app unit count as "could not be started", and how
    unit names map to desktop ids. Pure functions: touches neither systemd
    nor the session.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "launchfailure.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;
using LaunchFailure::Exit;
using LaunchFailure::Reason;

Q_DECLARE_METATYPE(LaunchFailure::Reason)

class LaunchFailureTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void classify_data()
    {
        QTest::addColumn<QString>("result");
        QTest::addColumn<int>("code");
        QTest::addColumn<int>("status");
        QTest::addColumn<quint64>("runUs");
        QTest::addColumn<Reason>("reason");

        // as systemd reported a Type=exec unit with a missing program
        QTest::newRow("203/EXEC") << u"exit-code"_s << 1 << 203 << quint64(40'776) << Reason::NotFound;
        QTest::newRow("127 from a shell") << u"exit-code"_s << 1 << 127 << quint64(3'000) << Reason::NotFound;
        QTest::newRow("126") << u"exit-code"_s << 1 << 126 << quint64(3'000) << Reason::NotExecutable;
        QTest::newRow("200/CHDIR") << u"exit-code"_s << 1 << 200 << quint64(1'000) << Reason::NoWorkingFolder;
        QTest::newRow("217/USER") << u"exit-code"_s << 1 << 217 << quint64(1'000) << Reason::SystemError;
        QTest::newRow("exit 1 at once") << u"exit-code"_s << 1 << 1 << quint64(130'000) << Reason::QuitRightAway;
        QTest::newRow("exit 255 at once") << u"exit-code"_s << 1 << 255 << quint64(130'000) << Reason::QuitRightAway;
        QTest::newRow("exit 1 after a minute") << u"exit-code"_s << 1 << 1 << quint64(60'000'000) << Reason::None;
        QTest::newRow("203 after the window") << u"exit-code"_s << 1 << 203 << quint64(6'000'000) << Reason::None;
        QTest::newRow("clean exit") << u"success"_s << 1 << 0 << quint64(1'000) << Reason::None;
        QTest::newRow("crash (DrKonqi)") << u"core-dump"_s << 3 << 11 << quint64(1'000) << Reason::None;
        QTest::newRow("killed") << u"signal"_s << 2 << 9 << quint64(1'000) << Reason::None;
        QTest::newRow("no result yet") << QString() << 0 << 0 << quint64(0) << Reason::None;
        QTest::newRow("resources") << u"resources"_s << 0 << 0 << quint64(0) << Reason::SystemError;
        QTest::newRow("timeout") << u"timeout"_s << 0 << 0 << quint64(0) << Reason::None;
    }
    void classify()
    {
        QFETCH(QString, result);
        QFETCH(int, code);
        QFETCH(int, status);
        QFETCH(quint64, runUs);
        QFETCH(Reason, reason);
        Exit exit{result, code, status, 0, 0};
        if (runUs) {
            exit.startUs = 79'242'264'220;
            exit.exitUs = exit.startUs + runUs;
        }
        QCOMPARE(LaunchFailure::classify(exit), reason);
    }

    void unitFromPath()
    {
        QCOMPARE(LaunchFailure::unitFromPath(u"/org/freedesktop/systemd1/unit/app_2drebreezetest_40x3_2eservice"_s), u"app-rebreezetest@x3.service"_s);
        QCOMPARE(LaunchFailure::unitFromPath(u"/org/freedesktop/systemd1/unit/app_2dclaude_5cx2ddesktop_40abc_2eservice"_s),
                 u"app-claude\\x2ddesktop@abc.service"_s);
        QCOMPARE(LaunchFailure::unitFromPath(u"/org/freedesktop/systemd1"_s), QString());
    }

    void desktopId_data()
    {
        QTest::addColumn<QString>("unit");
        QTest::addColumn<QString>("id");
        QTest::newRow("dolphin") << u"app-org.kde.dolphin@b84cd5ed0c9e4431916b1dec334e4493.service"_s << u"org.kde.dolphin"_s;
        QTest::newRow("escaped dash") << u"app-claude\\x2ddesktop\\x2dunofficial@88cb.service"_s << u"claude-desktop-unofficial"_s;
        QTest::newRow("autostart") << u"app-dev.vencord.Vesktop@autostart.service"_s << QString();
        QTest::newRow("scope") << u"app-org.kde.konsole-1379345.scope"_s << QString();
        QTest::newRow("no instance") << u"app-foo.service"_s << QString();
        QTest::newRow("other unit") << u"plasma-plasmashell.service"_s << QString();
    }
    void desktopId()
    {
        QFETCH(QString, unit);
        QFETCH(QString, id);
        QCOMPARE(LaunchFailure::desktopIdFromUnit(unit), id);
    }

    void hint()
    {
        using LaunchFailure::Hint;
        // as it was in the journal when Spotify did not start
        QCOMPARE(LaunchFailure::hintFromJournal(
                     u"Started app-flatpak-com.spotify.Client-4274742833.scope.\n"
                     u"bwrap: Can't find source path /run/user/1000/doc/by-app/com.spotify.Client: No such file or directory\n"_s),
                 Hint::DocumentPortal);
        QCOMPARE(LaunchFailure::hintFromJournal(u"bwrap: Can't mount /run/user/1000/doc: Transport endpoint is not connected"_s), Hint::DocumentPortal);
        QCOMPARE(LaunchFailure::hintFromJournal(u"bwrap: Can't find source path /home/x/Music: No such file or directory"_s), Hint::None);
        QCOMPARE(LaunchFailure::hintFromJournal(u"Main process exited, code=exited, status=1/FAILURE"_s), Hint::None);
        QVERIFY(!LaunchFailure::hintMessage(Hint::DocumentPortal).isEmpty());
    }

    void journalArgs()
    {
        Exit exit;
        exit.startRealUs = 1'796'569'686'100'000;
        exit.exitRealUs = 1'796'569'686'400'000;
        const QStringList args = LaunchFailure::journalArgs(u"app-com.spotify.Client@dd81.service"_s, exit);
        QVERIFY(args.contains(u"app-com.spotify.Client@dd81.service"_s));
        QVERIFY(args.contains(u"app-flatpak-com.spotify.Client-*.scope"_s));
        QVERIFY(args.contains(u"@1796569685"_s));
        QVERIFY(args.contains(u"@1796569689"_s));
        // without times: the last lines
        QVERIFY(LaunchFailure::journalArgs(u"app-foo@x.service"_s, Exit{}).contains(u"--lines"_s));
    }

    // the journal text arrives later, in the caller's thread, and the
    // caller is not blocked meanwhile (a stand-in journalctl in the PATH)
    void loadJournalLater()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QFile fake(dir.filePath(u"journalctl"_s));
        QVERIFY(fake.open(QIODevice::WriteOnly));
        fake.write("#!/bin/sh\nsleep 0.5\necho 'bwrap: Can not mount'\n");
        fake.close();
        fake.setPermissions(QFile::permissions(fake.fileName()) | QFileDevice::ExeOwner);
        const QByteArray oldPath = qgetenv("PATH");
        qputenv("PATH", QFile::encodeName(dir.path()) + ":" + oldPath);

        QObject context;
        QString text = u"unset"_s;
        QElapsedTimer timer;
        timer.start();
        LaunchFailure::loadJournal(&context, u"app-foo@x.service"_s, Exit{}, [&](const QString &t) { text = t; });
        QVERIFY2(timer.elapsed() < 300, "the call must return at once");
        QCOMPARE(text, u"unset"_s); // nothing yet
        QTRY_COMPARE_WITH_TIMEOUT(text, u"bwrap: Can not mount"_s, 5000);

        // no journalctl at all: an empty text, not a hang
        qputenv("PATH", QByteArray(dir.path().toLocal8Bit() + "/none"));
        text = u"unset"_s;
        LaunchFailure::loadJournal(&context, u"app-foo@x.service"_s, Exit{}, [&](const QString &t) { text = t; });
        QTRY_COMPARE_WITH_TIMEOUT(text, QString(), 5000);

        // too slow: stopped after the time limit, the answer still comes
        qputenv("PATH", QFile::encodeName(dir.path()) + ":" + oldPath);
        text = u"unset"_s;
        timer.restart();
        LaunchFailure::loadJournal(&context, u"app-foo@x.service"_s, Exit{}, [&](const QString &t) { text = t; }, 100);
        QTRY_COMPARE_WITH_TIMEOUT(text, QString(), 5000);
        QVERIFY(timer.elapsed() < 450);

        // the caller is gone first: no answer, nothing crashes
        bool called = false;
        {
            QObject gone;
            LaunchFailure::loadJournal(&gone, u"app-foo@x.service"_s, Exit{}, [&](const QString &) { called = true; });
        }
        QTest::qWait(900);
        QVERIFY(!called);
        qputenv("PATH", oldPath);
    }

    void messages()
    {
        QVERIFY(LaunchFailure::message(Reason::None, 0).isEmpty());
        QVERIFY(LaunchFailure::message(Reason::QuitRightAway, 3).contains(u"3"_s));
        QVERIFY(!LaunchFailure::message(Reason::NotFound, 203).isEmpty());
    }
};

QTEST_GUILESS_MAIN(LaunchFailureTest)
#include "launchfailuretest.moc"
