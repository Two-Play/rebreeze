/*
    The backup cycle with real tools on a test home: backups (rsync, and
    restic when it is there), changes and deletions, a second backup, the
    timeline, restoring a file and a folder, older versions, search,
    retention, an encrypted backup with its password from the fake
    password store, exclusions, a backup on drive plug-in, pausing on
    battery, failure and "too old" notifications, and the system snapshots
    through the fake snapper.

    Runs only inside tests/run.sh: HOME, the XDG folders and the runtime
    folder are the test's, REBREEZE_BACKUP_TEST is set.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "backups.h"
#include "common.h"
#include "engine.h"
#include "retention.h"
#include "settings.h"
#include "snapper.h"
#include "system.h"
#include "timeline.h"
#include "testhooks.h"

#include <KLocalizedString>

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QSignalSpy>
#include <QTest>

// without the test switches the test would use the real snapper, password
// store and drives
#ifndef REBREEZE_TEST_HOOKS
#error "backuptest needs a test build (cmake -DREBREEZE_TEST_HOOKS=ON)"
#endif

using namespace Qt::StringLiterals;

// a scheduled run that must not fail; says why if it does
#define RUN_OK(plug)                                                                                                               \
    do {                                                                                                                           \
        const int code = backups->runScheduled(plug);                                                                              \
        QVERIFY2(code == 0, qPrintable(backups->lastError()));                                                                     \
    } while (false)

namespace
{
QString home()
{
    return QDir::homePath();
}

void write(const QString &path, const QByteArray &data)
{
    QDir().mkpath(QFileInfo(path).path());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
    f.write(data);
}

QByteArray read(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return f.readAll();
}

QString scratch()
{
    return qEnvironmentVariable("REBREEZE_TEST_SCRATCH");
}
}

class BackupTest : public QObject
{
    Q_OBJECT

private:
    Settings *settings = nullptr;
    System *system = nullptr;
    Drives *drives = nullptr;
    Backups *backups = nullptr;
    Timeline *timeline = nullptr;

    void makeHome()
    {
        write(home() + u"/Documents/report.txt"_s, "report version 1\n");
        write(home() + u"/Documents/notes/a.md"_s, "# note a\n");
        write(home() + u"/Documents/notes/b.md"_s, "# note b\n");
        write(home() + u"/Pictures/sea.svg"_s, "<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'/>");
        write(home() + u"/.cache/junk.bin"_s, QByteArray(4096, 'j'));
        write(home() + u"/.local/share/Trash/files/old.txt"_s, "in the trash\n");
        write(home() + u"/Downloads/big.iso"_s, QByteArray(8192, 'd'));
        write(home() + u"/code/app/node_modules/lib/index.js"_s, "module.exports = 1;\n");
        write(home() + u"/code/app/main.cpp"_s, "int main() {}\n");
        write(home() + u"/.var/app/org.test.App/data/state"_s, "flatpak data\n");
        write(home() + u"/scratch.tmp"_s, "temporary\n");
    }

    // waits for the refresh to be done
    void refreshed()
    {
        backups->refresh();
        QTRY_VERIFY_WITH_TIMEOUT(!backups->loading(), 30000);
    }

    QStringList ids() const
    {
        QStringList out;
        for (const QVariant &v : backups->snapshots()) out << v.toMap().value(u"id"_s).toString();
        return out;
    }

    void restoreAndWait(const QString &snapshot, const QString &path, const QString &dest, const QString &mode, QString *where)
    {
        QSignalSpy done(timeline, &Timeline::restored);
        timeline->restore(snapshot, path, dest, mode);
        QVERIFY(done.wait(30000));
        const auto args = done.takeFirst();
        QVERIFY2(args.at(0).toBool(), qPrintable(args.at(2).toString()));
        *where = args.at(1).toString();
    }

    void configure(const QString &engine, const QString &target)
    {
        settings->setEngine(engine);
        settings->setTargetKind(u"folder"_s);
        settings->setTargetPath(target);
        settings->setBackupHome(true);
        settings->setPresets({u"caches"_s, u"trash"_s, u"flatpak"_s, u"downloads"_s, u"build"_s});
        settings->setExcludes({u"*.tmp"_s});
        settings->setSchedule(u"hourly"_s);
        settings->setEncrypted(false);
        settings->setKeepHourly(24);
        settings->setKeepDaily(7);
        settings->setKeepWeekly(4);
        settings->setKeepMonthly(12);
        settings->setPauseOnBattery(true);
    }

    void cycle(const QString &engine)
    {
        const QString target = scratch() + u"/target-"_s + engine;
        QDir().mkpath(target);
        // a fresh home and state for each engine
        QDir(home()).removeRecursively();
        QDir().mkpath(home());
        QFile::remove(Backup::stateDir() + u"/state.json"_s);
        makeHome();
        // an empty trash: "replace" puts the current file there
        const QString trashDir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/Trash"_s;
        QDir(trashDir).removeRecursively();
        Backup::setNow(QDateTime(QDate(2026, 12, 7), QTime(9, 0)));
        configure(engine, target);
        QCOMPARE(settings->engineInUse(), engine);

        // ---- the first backup ----
        RUN_OK(false);
        QVERIFY2(backups->lastError().isEmpty(), qPrintable(backups->lastError()));
        QCOMPARE(backups->lastSuccess(), Backup::now());
        refreshed();
        QCOMPARE(backups->snapshots().size(), 1);
        const QString first = ids().first();
        const QVariantMap s1 = backups->snapshots().first().toMap();
        QVERIFY(s1.value(u"added"_s).toLongLong() > 0);
        QVERIFY(backups->repoSize() > 0);
        QVERIFY(backups->targetReady());

        // ---- exclusions ----
        auto engineFor = Backup::Engine::create(backups->currentRepo());
        Backup::Result r;
        QStringList names;
        for (const auto &e : engineFor->list(first, home(), &r)) names << e.name;
        QVERIFY2(r.ok, qPrintable(r.error));
        QVERIFY2(names.contains(u"Documents"_s) && names.contains(u"code"_s), qPrintable(names.join(u',')));
        QVERIFY2(!names.contains(u".cache"_s), "caches excluded");
        QVERIFY2(!names.contains(u"Downloads"_s), "downloads excluded");
        QVERIFY2(!names.contains(u"scratch.tmp"_s), "own pattern excluded");
        names.clear();
        for (const auto &e : engineFor->list(first, home() + u"/.var"_s, &r)) names << e.name;
        QVERIFY2(!names.contains(u"app"_s), "flatpak data excluded");
        names.clear();
        for (const auto &e : engineFor->list(first, home(), &r)) names << e.name;
        QVERIFY2(!names.contains(u"scratch.tmp"_s), "own pattern excluded");
        names.clear();
        for (const auto &e : engineFor->list(first, home() + u"/.local/share"_s, &r)) names << e.name;
        QVERIFY2(!names.contains(u"Trash"_s), "trash excluded");
        names.clear();
        for (const auto &e : engineFor->list(first, home() + u"/code/app"_s, &r)) names << e.name;
        QCOMPARE(names, QStringList{u"main.cpp"_s});

        // ---- not due yet after 30 minutes ----
        Backup::advance(30 * 60);
        RUN_OK(false);
        refreshed();
        QCOMPARE(backups->snapshots().size(), 1);

        // ---- changes, deletions, the second backup ----
        write(home() + u"/Documents/report.txt"_s, "report version 2, longer than before\n");
        QDir(home() + u"/Documents/notes"_s).removeRecursively();
        write(home() + u"/Documents/new.txt"_s, "a new file\n");
        Backup::advance(31 * 60);
        // paused on battery
        system->setOnBattery(true);
        RUN_OK(false);
        QCOMPARE(backups->pausedReason(), u"battery"_s);
        refreshed();
        QCOMPARE(backups->snapshots().size(), 1);
        system->setOnBattery(false);
        RUN_OK(false);
        QVERIFY(backups->pausedReason().isEmpty());
        refreshed();
        QCOMPARE(backups->snapshots().size(), 2);
        const QString second = ids().last();
        // the second one needed little: only what changed
        QVERIFY2(backups->snapshots().last().toMap().value(u"added"_s).toLongLong() < s1.value(u"added"_s).toLongLong(),
                 qPrintable(backups->snapshots().last().toMap().value(u"added"_s).toString()));
        QCOMPARE(backups->history().size(), 2);
        if (engine == u"rsync") {
            // removing the first frees what only it holds
            QVERIFY(backups->snapshots().first().toMap().value(u"frees"_s).toLongLong() > 0);
        }

        // ---- the timeline ----
        QSignalSpy browsed(timeline, &Timeline::browsed);
        timeline->browseHome(first);
        QVERIFY(browsed.wait(30000));
        QCOMPARE(timeline->path(), home());
        QStringList top;
        for (const QVariant &v : timeline->entries()) top << v.toMap().value(u"name"_s).toString();
        // folders first
        QVERIFY(timeline->entries().first().toMap().value(u"dir"_s).toBool());
        QVERIFY(top.contains(u"Documents"_s) && top.contains(u"Pictures"_s));
        timeline->browse(first, home() + u"/Documents"_s);
        QVERIFY(browsed.wait(30000));
        top.clear();
        for (const QVariant &v : timeline->entries()) top << v.toMap().value(u"name"_s).toString();
        QCOMPARE(top, (QStringList{u"notes"_s, u"report.txt"_s}));
        timeline->up();
        QVERIFY(browsed.wait(30000));
        QCOMPARE(timeline->path(), home());

        // ---- preview ----
        QSignalSpy previewed(timeline, &Timeline::previewed);
        timeline->preview(first, home() + u"/Documents/report.txt"_s, false);
        QVERIFY(previewed.wait(30000));
        QCOMPARE(timeline->previewKind(), u"text"_s);
        QCOMPARE(timeline->previewText(), u"report version 1\n"_s);
        timeline->preview(first, home() + u"/Pictures/sea.svg"_s, false);
        QVERIFY(previewed.wait(30000));
        QCOMPARE(timeline->previewKind(), u"image"_s);
        QVERIFY(QFile::exists(QUrl(timeline->previewImage()).toLocalFile()));

        // ---- search ----
        QSignalSpy searched(timeline, &Timeline::searched);
        timeline->search(u"REPORT"_s, true);
        QVERIFY(searched.wait(30000));
        QCOMPARE(timeline->results().size(), 2);  // in both backups
        timeline->browse(second, home());
        QVERIFY(browsed.wait(30000));
        timeline->search(u"a.md"_s, false);       // only in the first
        QVERIFY(searched.wait(30000));
        QCOMPARE(timeline->results().size(), 0);
        timeline->search(u"a.md"_s, true);
        QVERIFY(searched.wait(30000));
        QCOMPARE(timeline->results().size(), 1);

        // ---- versions of one file ----
        QSignalSpy versions(timeline, &Timeline::versionsChanged);
        timeline->findVersions(home() + u"/Documents/report.txt"_s);
        QTRY_COMPARE_WITH_TIMEOUT(timeline->versions().size(), 2, 30000);
        QCOMPARE(timeline->versions().first().toMap().value(u"snapshot"_s).toString(), second);

        // ---- restore a file: keep both, then replace ----
        QString where;
        restoreAndWait(first, home() + u"/Documents/report.txt"_s, QString(), u"keep"_s, &where);
        QVERIFY2(where.startsWith(home() + u"/Documents/report (restored 2026-12-07 09.00)"_s), qPrintable(where));
        QCOMPARE(read(where), QByteArray("report version 1\n"));
        QCOMPARE(read(home() + u"/Documents/report.txt"_s), QByteArray("report version 2, longer than before\n"));
        restoreAndWait(first, home() + u"/Documents/report.txt"_s, QString(), u"replace"_s, &where);
        QCOMPARE(where, home() + u"/Documents/report.txt"_s);
        QCOMPARE(read(where), QByteArray("report version 1\n"));
        // what was there went to the trash
        const QString trash = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/Trash/files/report.txt"_s;
        QCOMPARE(read(trash), QByteArray("report version 2, longer than before\n"));
        QFile::remove(trash);
        // no stage folder is left behind
        QVERIFY(QDir(home() + u"/Documents"_s).entryList({u".rebreeze-restore-*"_s}, QDir::AllEntries | QDir::Hidden).isEmpty());

        // ---- restore a deleted folder to its place, and one elsewhere ----
        restoreAndWait(first, home() + u"/Documents/notes"_s, QString(), u"keep"_s, &where);
        QCOMPARE(where, home() + u"/Documents/notes"_s);
        QCOMPARE(read(where + u"/a.md"_s), QByteArray("# note a\n"));
        QCOMPARE(read(where + u"/b.md"_s), QByteArray("# note b\n"));
        restoreAndWait(first, home() + u"/Documents/notes"_s, home() + u"/Restored"_s, u"keep"_s, &where);
        QCOMPARE(where, home() + u"/Restored/notes"_s);
        QVERIFY(QFile::exists(where + u"/a.md"_s));

        // ---- retention: hourly backups, keep 3 hours and 2 days ----
        settings->setKeepHourly(3);
        settings->setKeepDaily(2);
        settings->setKeepWeekly(0);
        settings->setKeepMonthly(0);
        for (int i = 0; i < 4; ++i) {
            write(home() + u"/Documents/hour.txt"_s, QByteArray::number(i));
            Backup::advance(3600);
            RUN_OK(false);
            QVERIFY2(backups->lastError().isEmpty(), qPrintable(backups->lastError()));
        }
        refreshed();
        // 6 backups on one day: the newest three hours stay
        QCOMPARE(backups->snapshots().size(), 3);
        QCOMPARE(backups->snapshots().last().toMap().value(u"time"_s).toDateTime(), Backup::now());
        QVERIFY(!ids().contains(first));
        QCOMPARE(backups->history().first().toMap().value(u"removed"_s).toInt(), 1);
        // a tighter rule shows beforehand what it would remove
        QCOMPARE(backups->wouldRemove(1, 1, 0, 0), 2);
        QCOMPARE(backups->pruneCount(), 0);
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY2(Backup::testMode(), "run through tests/run.sh");
        KLocalizedString::setApplicationDomain("rebreeze-backup");
        QVERIFY2(!scratch().isEmpty() && home().startsWith(scratch() + u'/'), "run through tests/run.sh");
        settings = new Settings(this);
        system = new System(this);
        drives = new Drives(this);
        backups = new Backups(settings, system, drives, this);
        timeline = new Timeline(backups, this);
    }

    void retentionRules()
    {
        // a backup every hour for 60 days
        QList<QDateTime> times;
        const QDateTime start(QDate(2026, 10, 1), QTime(0, 30));
        for (int h = 0; h < 60 * 24; ++h) times << start.addSecs(h * 3600);
        const QSet<int> kept = Backup::keep(times, {24, 7, 4, 12});
        // 24 hours (the newest day: one of them is also the day's), 6 more
        // days, the weeks before, and months: restic's rules
        int hours = 0;
        const QDateTime newest = times.last();
        for (int i : kept)
            if (times[i] > newest.addSecs(-24 * 3600)) ++hours;
        QCOMPARE(hours, 24);
        QVERIFY(kept.contains(times.size() - 1));
        QVERIFY(kept.size() >= 24 + 6 + 2 && kept.size() <= 24 + 6 + 3 + 3);
        // nothing kept: all of them stay
        QCOMPARE(Backup::keep(times.mid(0, 5), {0, 0, 0, 0}).size(), 5);
        // keep 1 hourly: only the newest
        QCOMPARE(Backup::keep(times.mid(0, 5), {1, 0, 0, 0}), QSet<int>{4});
    }

    void rsyncCycle()
    {
        cycle(u"rsync"_s);
    }

    void resticCycle()
    {
        if (Backup::Engine::resticPath().isEmpty()) QSKIP("restic is not installed");
        cycle(u"restic"_s);
    }

    void encrypted()
    {
        if (Backup::Engine::resticPath().isEmpty()) QSKIP("restic is not installed");
        const QString target = scratch() + u"/target-encrypted"_s;
        QDir().mkpath(target);
        QFile::remove(Backup::stateDir() + u"/state.json"_s);
        Backup::setNow(QDateTime(QDate(2026, 12, 10), QTime(9, 0)));
        configure(u"restic"_s, target);
        write(home() + u"/Documents/secret.txt"_s, "MARKER-PLAINTEXT-4711\n");
        settings->setRepoId(QString());
        settings->setEncrypted(true);
        // no password yet: the backup refuses
        QCOMPARE(backups->runScheduled(false), 1);
        QVERIFY2(backups->lastError().contains(u"password"_s), qPrintable(backups->lastError()));
        QVERIFY(backups->setPassword(u"correct horse battery"_s));
        QVERIFY(backups->passwordStored());
        QVERIFY(!settings->repoId().isEmpty());
        Backup::advance(3600);
        RUN_OK(false);
        refreshed();
        QCOMPARE(backups->snapshots().size(), 1);
        QVERIFY(backups->currentRepo().location.endsWith(u"rebreeze-backup-encrypted"_s));
        // nothing readable at the target
        QDirIterator it(target, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) QVERIFY2(!read(it.next()).contains("MARKER-PLAINTEXT"), qPrintable(it.filePath()));
        // and restorable with the password
        auto engine = Backup::Engine::create(backups->currentRepo());
        Backup::Result r;
        QCOMPARE(engine->read(ids().first(), home() + u"/Documents/secret.txt"_s, 1000, &r), QByteArray("MARKER-PLAINTEXT-4711\n"));
        // a wrong password in the store
        QVERIFY(backups->setPassword(u"wrong"_s));
        Backup::advance(3600);
        QCOMPARE(backups->runScheduled(false), 1);
        QVERIFY2(backups->lastError().contains(u"password"_s), qPrintable(backups->lastError()));
        QCOMPARE(system->sent().last().toMap().value(u"summary"_s).toString(), u"Backup failed"_s);
        // the password gone from the store
        backups->forgetPassword();
        QVERIFY(!backups->passwordStored());
        settings->setEncrypted(false);
        QFile::remove(home() + u"/Documents/secret.txt"_s);
    }

    void failureAndStale()
    {
        QFile::remove(Backup::stateDir() + u"/state.json"_s);
        const QString target = scratch() + u"/target-gone"_s;
        QDir().mkpath(target);
        configure(u"rsync"_s, target);
        Backup::setNow(QDateTime(QDate(2026, 12, 12), QTime(9, 0)));
        RUN_OK(false);
        const int sentBefore = system->sent().size();
        // the target is gone (a share not mounted)
        QDir(target).removeRecursively();
        Backup::advance(2 * 3600);
        QCOMPARE(backups->runScheduled(false), 1);
        QCOMPARE(system->sent().size(), sentBefore + 1);
        const QVariantMap n = system->sent().last().toMap();
        QCOMPARE(n.value(u"summary"_s).toString(), u"Backup failed"_s);
        QCOMPARE(n.value(u"urgency"_s).toInt(), 2);
        QVERIFY(!backups->lastError().isEmpty());
        // tried again only after an hour
        Backup::advance(10 * 60);
        RUN_OK(false);
        QCOMPARE(system->sent().size(), sentBefore + 1);
        // eight days without a backup: a warning, once a day
        settings->setSchedule(u"manual"_s);
        settings->setWarnDays(7);
        Backup::advance(8 * 86400);
        QVERIFY(backups->stale());
        RUN_OK(false);
        QCOMPARE(system->sent().last().toMap().value(u"summary"_s).toString(), u"No recent backup"_s);
        const int warned = system->sent().size();
        Backup::advance(3600);
        backups->runScheduled(false);
        QCOMPARE(system->sent().size(), warned);
        Backup::advance(86400);
        backups->runScheduled(false);
        QCOMPARE(system->sent().size(), warned + 1);
    }

    void drivePlugIn()
    {
        QFile::remove(Backup::stateDir() + u"/state.json"_s);
        configure(u"rsync"_s, QString());
        settings->setTargetKind(u"drive"_s);
        settings->setTargetPath(QString());
        settings->setTargetDrive(u"TEST-DRIVE-1"_s);
        settings->setSchedule(u"plug"_s);
        Backup::setNow(QDateTime(QDate(2026, 12, 20), QTime(18, 0)));
        drives->simulate(u"TEST-DRIVE-1"_s, false);
        QVERIFY(!drives->present(u"TEST-DRIVE-1"_s));
        // not plugged in: waits, no failure
        RUN_OK(false);
        QVERIFY(!backups->lastSuccess().isValid());
        QVERIFY(backups->lastError().isEmpty());
        QSignalSpy plugged(drives, &Drives::plugged);
        drives->simulate(u"TEST-DRIVE-1"_s, true);
        QCOMPARE(plugged.size(), 1);
        RUN_OK(true);
        QCOMPARE(backups->lastSuccess(), Backup::now());
        QVERIFY(QDir(scratch() + u"/drive/rebreeze-backup-rsync"_s).exists());
        // plugged in again ten minutes later: not again
        Backup::advance(600);
        RUN_OK(true);
        QCOMPARE(backups->history().size(), 1);
    }

    void systemSnapshots()
    {
        Snapper snapper;
        QVERIFY(snapper.available());
        QSignalSpy changed(&snapper, &Snapper::changed);
        snapper.refresh();
        QTRY_VERIFY_WITH_TIMEOUT(!snapper.loading(), 10000);
        QCOMPARE(snapper.configs().size(), 2);
        QCOMPARE(snapper.config(), u"conf"_s);
        QCOMPARE(snapper.snapshots().size(), 4);
        QVERIFY(snapper.snapshotsUsed() > 0);
        QVERIFY(snapper.diskLow());
        QCOMPARE(snapper.settings().value(u"TIMELINE_LIMIT_HOURLY"_s).toString(), u"10"_s);
        snapper.setConfig(u"home"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!snapper.loading() && snapper.config() == u"home"_s, 10000);
        QCOMPARE(snapper.subvolume(), QFileInfo(home()).path());
        // browse a snapshot like a folder
        snapper.browse(2, home() + u"/Documents"_s);
        QVERIFY2(snapper.browseError().isEmpty(), qPrintable(snapper.browseError()));
        QStringList names;
        for (const QVariant &v : snapper.entries()) names << v.toMap().value(u"name"_s).toString();
        QCOMPARE(names, QStringList{u"from-snapshot.txt"_s});
        // and restore a file from it into the home folder
        QVERIFY(snapper.canRestoreInPlace(home() + u"/Documents/from-snapshot.txt"_s));
        QVERIFY(!snapper.canRestoreInPlace(u"/etc/fstab"_s));
        QSignalSpy restored(&snapper, &Snapper::restored);
        snapper.restore(2, home() + u"/Documents/from-snapshot.txt"_s, QString(), u"keep"_s);
        QVERIFY(restored.wait(10000));
        QVERIFY2(restored.first().at(0).toBool(), qPrintable(restored.first().at(2).toString()));
        QCOMPARE(read(home() + u"/Documents/from-snapshot.txt"_s), QByteArray("from snapshot 2\n"));
        // changes need the administrator: only recorded in the tests
        snapper.setLimits(5, 7, 0, 0, 0);
        snapper.removeSnapshots({1, 2});
        snapper.cleanUp();
        QCOMPARE(snapper.rootCommands(),
                 (QStringList{u"pkexec snapper -c home set-config TIMELINE_LIMIT_HOURLY=5 TIMELINE_LIMIT_DAILY=7 TIMELINE_LIMIT_WEEKLY=0 TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_YEARLY=0"_s,
                              u"pkexec snapper -c home delete 1 2"_s, u"pkexec snapper -c home cleanup timeline"_s}));
        // the fake snapper refused nothing: the app never asked it to change anything
        QVERIFY(!QFile::exists(qEnvironmentVariable("FAKE_SNAPPER") + u"/refused"_s));
    }
};

int main(int argc, char **argv)
{
    // "backuptest --has-test-hooks": tests/run.sh asks before it starts
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QCoreApplication app(argc, argv);
    BackupTest test;
    QTEST_SET_MAIN_SOURCE_PATH
    return QTest::qExec(&test, argc, argv);
}
#include "backuptest.moc"
