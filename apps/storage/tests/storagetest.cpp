/*
    The storage tool's logic on the test world of tests/fixture.sh: the
    sizes, what each clean-up removes (and that nothing outside the test
    home goes, also not through links), the safe choices (manual
    snapshots, running kernels, toolboxes, caches in use), that every
    administrator action goes through the elevation helper (a fake pkexec
    that only writes down), and the automatic clean-up's rules and
    warnings. Run it with tests/run.sh unit (a throw-away session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "autoclean.h"
#include "cleaners.h"
#include "scan.h"
#include "sys.h"
#include "testhooks.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTest>

// without the test switches the test would see the real system
#ifndef REBREEZE_TEST_HOOKS
#error "storagetest needs a test build (cmake -DREBREEZE_TEST_HOOKS=ON)"
#endif

using namespace Qt::StringLiterals;

class StorageTest : public QObject
{
    Q_OBJECT

    QString T, H, R;

    static QVariantMap find(const QVariantList &items, const QString &key)
    {
        for (const QVariant &v : items)
            if (v.toMap().value(u"key"_s).toString() == key) return v.toMap();
        return {};
    }
    static QStringList keys(const QVariantList &items)
    {
        QStringList out;
        for (const QVariant &v : items) out << v.toMap().value(u"key"_s).toString();
        return out;
    }
    static QVariantList checked(const QVariantList &items)
    {
        QVariantList out;
        for (const QVariant &v : items)
            if (v.toMap().value(u"checked"_s).toBool()) out << v;
        return out;
    }
    QString log() const
    {
        QFile f(T + u"/fake.log"_s);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
    }
    void clearLog() { QFile::remove(T + u"/fake.log"_s); }
    qint64 kib(qint64 n) { return n * 1024; }
    void make(const QString &path, int kb, int daysAgo)
    {
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(QByteArray(kb * 1024, 'x'));
        f.close();
        const QDateTime when = QDateTime::currentDateTime().addDays(-daysAgo);
        QVERIFY(f.open(QIODevice::ReadWrite));
        f.setFileTime(when, QFileDevice::FileModificationTime);
        f.setFileTime(when, QFileDevice::FileAccessTime);
    }

private Q_SLOTS:
    void initTestCase()
    {
        T = qEnvironmentVariable("STORAGE_TEST_DIR");
        QVERIFY2(!T.isEmpty(), "run it with tests/run.sh unit");
        H = T + u"/home"_s;
        R = T + u"/root"_s;
        QCOMPARE(QDir::homePath(), H);
        QVERIFY(Paths::testMode());
        QCOMPARE(Paths::downloads(), H + u"/Downloads"_s);
        QCOMPARE(Paths::cache(), H + u"/.cache"_s);
        QVERIFY(QFile::exists(T + u"/outside/precious.txt"_s));
    }

    // ---- ground floor -------------------------------------------------------------------
    void programsOnlyFromTheFakeFolder()
    {
        QCOMPARE(Run::find(u"snapper"_s), T + u"/bin/snapper"_s);
        QVERIFY(Run::find(u"ls"_s).isEmpty());
        QVERIFY(Run::find(u"/usr/bin/rm"_s).isEmpty());
        QVERIFY(!Run::exec(u"sh"_s, {u"-c"_s, u"true"_s}).started);
    }

    void elevationNeedsTheFakeHelper()
    {
        const QByteArray helper = qgetenv("REBREEZE_STORAGE_ELEVATE");
        qunsetenv("REBREEZE_STORAGE_ELEVATE");
        QCOMPARE(Elevate::run(u"dnf"_s, {u"clean"_s, u"all"_s}).status, Elevate::Status::Blocked);
        qputenv("REBREEZE_STORAGE_ELEVATE", "/usr/bin/pkexec");
        QCOMPARE(Elevate::run(u"dnf"_s, {u"clean"_s, u"all"_s}).status, Elevate::Status::Blocked);
        qputenv("REBREEZE_STORAGE_ELEVATE", helper);
        QVERIFY(!log().contains(u"dnf clean"_s));
    }

    void removeNeverLeavesItsRoot()
    {
        const QString precious = T + u"/outside/precious.txt"_s;
        QVERIFY(!Fs::removeTree(precious, H).ok);
        QVERIFY(!Fs::removeTree(H, H).ok);
        QVERIFY(!Fs::removeTree(H + u"/.cache/deep/linkdir/precious.txt"_s, H + u"/.cache"_s).ok);
        QVERIFY(!Fs::removeTree(H + u"/.cache/../../outside"_s, H + u"/.cache"_s).ok);
        QVERIFY(QFile::exists(precious));
    }

    void parseSizes()
    {
        QCOMPARE(Fs::parseSize(u"1.5G"_s), qint64(1.5 * 1024 * 1024 * 1024));
        QCOMPARE(Fs::parseSize(u"1.2 GB"_s), qint64(1200000000));
        QCOMPARE(Fs::parseSize(u"75.5MB"_s), qint64(75500000));
        QCOMPARE(Fs::parseSize(u"0B"_s), qint64(0));
    }

    void versions()
    {
        QVERIFY(Cleaners::compareVersions(u"6.19.1-100.fc45.x86_64"_s, u"6.18.3-200.fc45.x86_64"_s) > 0);
        QVERIFY(Cleaners::compareVersions(u"6.18.10-200.fc45"_s, u"6.18.9-200.fc45"_s) > 0);
        QCOMPARE(Cleaners::compareVersions(u"6.1-1"_s, u"6.1-1"_s), 0);
    }

    // ---- overview -------------------------------------------------------------------------
    void volumes()
    {
        const QList<Volume> all = Volumes::list();
        QCOMPARE(all.size(), 4);    // / and /home are one Btrfs disk
        QVERIFY(all[0].system && all[0].home);
        QCOMPARE(all[0].mountPoints, (QStringList{u"/"_s, u"/home"_s}));
        QCOMPARE(all[0].free, qint64(8589934592));
        QCOMPARE(Volumes::systemVolumes(all).size(), 1);
        QCOMPARE(AutoClean::level(Volumes::systemVolumes(all), 10, 5), 1);    // 8 % free
        QCOMPARE(AutoClean::level(Volumes::systemVolumes(all), 10, 9), 2);
        QCOMPARE(AutoClean::level(Volumes::systemVolumes(all), 5, 3), 0);
    }

    void homeSizes()
    {
        const HomeScan s = Scanner::scanHome(10);
        QCOMPARE(s.bytes.value(u"documents"_s), kib(200 + 8 + 96));
        QCOMPARE(s.bytes.value(u"pictures"_s), kib(96 + 400));
        QCOMPARE(s.bytes.value(u"videos"_s), kib(1024));
        QCOMPARE(s.bytes.value(u"music"_s), kib(512));
        QCOMPARE(s.bytes.value(u"downloads"_s), kib(2048 + 64 + 8 + 96));
        QCOMPARE(s.bytes.value(u"caches"_s), Fs::usage(H + u"/.cache"_s).bytes);
        QCOMPARE(s.bytes.value(u"trash"_s), Fs::usage(H + u"/.local/share/Trash"_s).bytes);
        QCOMPARE(s.bytes.value(u"flatpak"_s), kib(128 + 32 + 64));
        QCOMPARE(s.total, Fs::usage(H).bytes);
        qint64 sum = 0;
        for (qint64 b : s.bytes) sum += b;
        QCOMPARE(sum, s.total);
        QVERIFY(!s.largeFiles.isEmpty());
        QCOMPARE(s.largeFiles.first().toMap().value(u"name"_s).toString(), u"bigold.bin"_s);
        QCOMPARE(s.largeFolders.first().toMap().value(u"path"_s).toString(), H + u"/Projects"_s);
        // the links outside were not followed
        for (const QVariant &v : s.largeFiles) QVERIFY(v.toMap().value(u"path"_s).toString().startsWith(H));

        const QList<Volume> sys = Volumes::systemVolumes(Volumes::list());
        const QVariantList parts = Scanner::breakdown(sys, s, Scanner::rpmBytes(), Scanner::flatpakSystemBytes(), 0);
        qint64 total = 0;
        for (const QVariant &p : parts) total += p.toMap().value(u"bytes"_s).toLongLong();
        QCOMPARE(total, sys.first().used());
        for (const QVariant &p : parts)
            if (p.toMap().value(u"id"_s) == u"rpm"_s) QCOMPARE(p.toMap().value(u"bytes"_s).toLongLong(), qint64(7516192768));
    }

    // ---- the automatic clean-up (before the categories empty everything) --------------
    void autoRules()
    {
        QVERIFY(AutoClean::due(u"weekly"_s, 0, 1000));
        const qint64 now = QDateTime::currentSecsSinceEpoch();
        QVERIFY(!AutoClean::due(u"weekly"_s, now - 3 * 86400, now));
        QVERIFY(AutoClean::due(u"weekly"_s, now - 7 * 86400, now));
        QVERIFY(AutoClean::due(u"daily"_s, now - 86400, now));
        QVERIFY(!AutoClean::due(u"monthly"_s, now - 20 * 86400, now));
        QVERIFY(AutoClean::shouldWarn(1, 0, 0, now));
        QVERIFY(!AutoClean::shouldWarn(1, 1, now - 3600, now));
        QVERIFY(AutoClean::shouldWarn(2, 1, now - 3600, now));
        QVERIFY(AutoClean::shouldWarn(1, 1, now - 86400, now));
        QVERIFY(!AutoClean::shouldWarn(0, 0, 0, now));

        // the defaults: Trash after 30 days, caches, thumbnails; downloads off
        QCOMPARE(Config::read(u"Auto/Enabled"_s).toBool(), false);
        QCOMPARE(Config::read(u"Auto/TrashDays"_s).toInt(), 30);
        QCOMPARE(Config::read(u"Auto/DownloadsRule"_s).toBool(), false);
        QCOMPARE(Config::read(u"Warn/Percent"_s).toInt(), 10);
        QCOMPARE(Config::read(u"Warn/CriticalPercent"_s).toInt(), 5);

        // nothing on, but low space: only the warning
        AutoReport r = AutoClean::run(now);
        QVERIFY(!r.ran);
        QCOMPARE(r.level, 1);
        QVERIFY(r.warned);
        QFile notes(T + u"/notify.log"_s);
        QVERIFY(notes.open(QIODevice::ReadOnly));
        const QString first = QString::fromUtf8(notes.readAll());
        notes.close();
        QVERIFY2(first.contains(u"Little space left"_s) && first.contains(u"\"urgency\":1"_s), qPrintable(first));
        // not again within the day
        r = AutoClean::run(now + 600);
        QVERIFY(!r.warned);
        QVERIFY(QFile::exists(H + u"/.local/share/Trash/files/old.txt"_s));

        // turned on: the rules run (low space triggers them as well)
        const QString dl = H + u"/Downloads/old-installer.iso"_s;
        Config::write(u"Auto/Enabled"_s, true);
        Config::write(u"State/LastRun"_s, now - 3600);
        r = AutoClean::run(now + 1200);
        QVERIFY(r.ran);
        QVERIFY(r.lowSpace);
        QVERIFY(r.freed > 0);
        // the Trash: older than 30 days gone, newer stays
        QVERIFY(!QFile::exists(H + u"/.local/share/Trash/files/old.txt"_s));
        QVERIFY(!QFile::exists(H + u"/.local/share/Trash/files/folder"_s));
        QVERIFY(!QFile::exists(H + u"/.local/share/Trash/info/old.txt.trashinfo"_s));
        QVERIFY(QFile::exists(H + u"/.local/share/Trash/files/recent.txt"_s));
        // caches not used for 30 days (pip, the old folder), never one in use
        QVERIFY(!QFile::exists(H + u"/.cache/pip"_s));
        QVERIFY(!QFile::exists(H + u"/.cache/deep"_s));
        QVERIFY(QFile::exists(H + u"/.cache/JetBrains"_s));
        QVERIFY(QFile::exists(H + u"/.cache/mesa_shader_cache/x"_s));
        // old thumbnails only
        QVERIFY(!QFile::exists(H + u"/.cache/thumbnails/normal/a.png"_s));
        QVERIFY(QFile::exists(H + u"/.cache/thumbnails/large/b.png"_s));
        // downloads: off by default
        QVERIFY(QFile::exists(dl));
        QVERIFY(QFile::exists(T + u"/outside/precious.txt"_s));

        // downloads on: to the Trash, not deleted
        Config::write(u"Auto/DownloadsRule"_s, true);
        r = AutoClean::applyRules();
        QVERIFY(!QFile::exists(dl));
        QVERIFY(QFile::exists(H + u"/.local/share/Trash/files/old-installer.iso"_s));
        QVERIFY(QFile::exists(H + u"/Downloads/new-file.zip"_s));
        Config::write(u"Auto/DownloadsRule"_s, false);
        Config::write(u"Auto/Enabled"_s, false);

        // almost full: an urgent warning right away
        const QString mounts = T + u"/mounts-full.json"_s;
        QFile f(qEnvironmentVariable("REBREEZE_STORAGE_MOUNTS"));
        QVERIFY(f.open(QIODevice::ReadOnly));
        QByteArray json = f.readAll().replace("8589934592", "3221225472");    // 3 %
        QFile out(mounts);
        QVERIFY(out.open(QIODevice::WriteOnly));
        out.write(json);
        out.close();
        const QByteArray was = qgetenv("REBREEZE_STORAGE_MOUNTS");
        qputenv("REBREEZE_STORAGE_MOUNTS", mounts.toUtf8());
        r = AutoClean::run(now + 1800);
        qputenv("REBREEZE_STORAGE_MOUNTS", was);
        QCOMPARE(r.level, 2);
        QVERIFY(r.warned);
        QVERIFY(notes.open(QIODevice::ReadOnly));
        const QString all = QString::fromUtf8(notes.readAll());
        QVERIFY2(all.contains(u"Almost no space left"_s) && all.contains(u"\"urgency\":2"_s), qPrintable(all));
        // the automatic part never asks for the password
        QVERIFY(!log().contains(u"pkexec"_s));
    }

    // ---- the categories -------------------------------------------------------------------
    void caches()
    {
        const Cleaners::ScanResult s = Cleaners::scan(u"caches"_s, {});
        const QVariantMap mesa = find(s.items, u"mesa_shader_cache"_s);
        QVERIFY(mesa.value(u"kept"_s).toBool());
        QVERIFY(mesa.value(u"reason"_s).toString().contains(u"glxgears"_s));
        QVERIFY(find(s.items, u"thumbnails"_s).isEmpty());
        QVERIFY(find(s.items, u"JetBrains"_s).value(u"checked"_s).toBool());
        // a forged item for the cache in use stays as well
        QVariantList items = checked(s.items);
        QVariantMap forged = mesa;
        forged[u"kept"_s] = false;
        items << forged << QVariantMap{{u"key"_s, u"../../outside"_s}};
        const Cleaners::CleanResult r = Cleaners::clean(u"caches"_s, items, {});
        QVERIFY(r.freed > 0);
        QVERIFY(!QFile::exists(H + u"/.cache/JetBrains"_s));
        QVERIFY(!QFileInfo(H + u"/.cache/evil-link"_s).isSymLink());
        QVERIFY(QFile::exists(H + u"/.cache/mesa_shader_cache/x"_s));
        QVERIFY(QFile::exists(H + u"/.cache/thumbnails"_s));
        QVERIFY(QFile::exists(T + u"/outside/precious.txt"_s));
    }

    void thumbnails()
    {
        const Cleaners::ScanResult s = Cleaners::scan(u"thumbnails"_s, {});
        QVERIFY(keys(s.items).contains(u"large"_s));
        QCOMPARE(checked(s.items).size(), s.items.size());
        Cleaners::clean(u"thumbnails"_s, s.items, {});
        QVERIFY(!QFile::exists(H + u"/.cache/thumbnails/large"_s));
    }

    void jetbrains()
    {
        const Cleaners::ScanResult s = Cleaners::scan(u"jetbrains"_s, {});
        QCOMPARE(keys(s.items).size(), 4);
        QVERIFY(find(s.items, u"IntelliJIdea2024.3"_s).value(u"kept"_s).toBool());
        QVERIFY(find(s.items, u"PyCharm2024.2"_s).value(u"kept"_s).toBool());
        QVERIFY(find(s.items, u"PyCharm2023.2"_s).value(u"kept"_s).toBool());    // in use
        QVERIFY(find(s.items, u"IntelliJIdea2024.1"_s).value(u"checked"_s).toBool());
        QVERIFY(find(s.items, u"consentOptions"_s).isEmpty());
        Cleaners::clean(u"jetbrains"_s, s.items, {});
        QVERIFY(!QFile::exists(H + u"/.local/share/JetBrains/IntelliJIdea2024.1"_s));
        QVERIFY(QFile::exists(H + u"/.local/share/JetBrains/IntelliJIdea2024.3"_s));
        QVERIFY(QFile::exists(H + u"/.local/share/JetBrains/PyCharm2023.2"_s));
    }

    void trash()
    {
        const QString tr = H + u"/.local/share/Trash"_s;
        make(tr + u"/files/older.txt"_s, 8, 0);
        QFile info(tr + u"/info/older.txt.trashinfo"_s);
        QVERIFY(info.open(QIODevice::WriteOnly));
        info.write("[Trash Info]\nPath=/home/test/older.txt\nDeletionDate=" + QDateTime::currentDateTime().addDays(-50).toString(Qt::ISODate).toLatin1() + "\n");
        info.close();
        make(tr + u"/files/orphan.bin"_s, 8, 0);
        const Cleaners::ScanResult some = Cleaners::scan(u"trash"_s, {{u"olderThanDays"_s, 30}});
        QVERIFY(keys(some.items).contains(u"older.txt"_s));
        QVERIFY(!keys(some.items).contains(u"recent.txt"_s));
        QVERIFY(keys(some.items).contains(u"orphan.bin"_s));
        const Cleaners::CleanResult r = Cleaners::clean(u"trash"_s, checked(some.items), {});
        QVERIFY(r.ok);
        QVERIFY(!QFile::exists(tr + u"/files/older.txt"_s));
        QVERIFY(!QFile::exists(tr + u"/info/older.txt.trashinfo"_s));
        QVERIFY(QFile::exists(tr + u"/files/recent.txt"_s));
        const Cleaners::ScanResult all = Cleaners::scan(u"trash"_s, {});
        QVERIFY(keys(all.items).contains(u"recent.txt"_s));
        QCOMPARE(checked(all.items).size(), all.items.size());
    }

    void flatpak()
    {
        clearLog();
        const Cleaners::ScanResult s = Cleaners::scan(u"flatpak"_s, {});
        QStringList k = keys(s.items);
        k.sort();
        QCOMPARE(k, (QStringList{u"data:org.example.Removed"_s, u"rt:system:org.freedesktop.Platform/x86_64/22.08"_s, u"rt:system:org.gnome.Platform/x86_64/45"_s,
                                 u"rt:user:org.kde.Platform/x86_64/6.6"_s, u"rt:user:org.kde.Sdk/x86_64/6.8"_s}));
        QVERIFY(!find(s.items, u"data:org.example.Removed"_s).value(u"checked"_s).toBool());
        QCOMPARE(find(s.items, u"rt:user:org.kde.Platform/x86_64/6.6"_s).value(u"size"_s).toLongLong(), qint64(1100000000));
        Cleaners::clean(u"flatpak"_s, s.items, {});
        const QString l = log();
        QVERIFY2(l.contains(u"flatpak uninstall --noninteractive -y --user runtime/org.kde.Platform/x86_64/6.6 runtime/org.kde.Sdk/x86_64/6.8"_s), qPrintable(l));
        QVERIFY(l.contains(u"--system runtime/org.freedesktop.Platform/x86_64/22.08 runtime/org.gnome.Platform/x86_64/45"_s));
        QVERIFY(!l.contains(u"GL.default"_s));
        QVERIFY(!QFile::exists(H + u"/.var/app/org.example.Removed"_s));
        QVERIFY(QFile::exists(H + u"/.var/app/org.kde.kate"_s));
    }

    void journalAndDnf()
    {
        clearLog();
        Cleaners::ScanResult j = Cleaners::scan(u"journal"_s, {{u"keepWeeks"_s, 6}});
        QCOMPARE(j.items.size(), 1);
        QCOMPARE(j.items.first().toMap().value(u"size"_s).toLongLong(), Fs::parseSize(u"1.5G"_s));
        QVERIFY(Cleaners::clean(u"journal"_s, j.items, {{u"keepWeeks"_s, 6}}).ok);
        Cleaners::ScanResult d = Cleaners::scan(u"dnf"_s, {});
        QCOMPARE(d.items.first().toMap().value(u"size"_s).toLongLong(), kib(256 + 64));
        QVERIFY(Cleaners::clean(u"dnf"_s, d.items, {}).ok);
        const QString l = log();
        QVERIFY2(l.contains(u"pkexec journalctl --vacuum-time=6weeks\n[root] journalctl --vacuum-time=6weeks"_s), qPrintable(l));
        QVERIFY(l.contains(u"pkexec dnf clean all\n[root] dnf clean all"_s));
        QVERIFY(!l.contains(u"REFUSED"_s));
        // only written down: the cache is still there
        QVERIFY(QFile::exists(R + u"/var/cache/libdnf5/fedora/packages/a.rpm"_s));
    }

    void kernels()
    {
        clearLog();
        Cleaners::ScanResult s = Cleaners::scan(u"kernels"_s, {{u"keep"_s, 2}});
        QCOMPARE(s.items.size(), 4);
        QCOMPARE(s.items.first().toMap().value(u"key"_s).toString(), u"6.19.1-100.fc45.x86_64"_s);
        QVERIFY(find(s.items, u"6.19.1-100.fc45.x86_64"_s).value(u"kept"_s).toBool());
        QVERIFY(find(s.items, u"6.18.3-200.fc45.x86_64"_s).value(u"kept"_s).toBool());
        QVERIFY(find(s.items, u"6.18.1-200.fc45.x86_64"_s).value(u"checked"_s).toBool());
        QVERIFY(find(s.items, u"6.17.9-300.fc45.x86_64"_s).value(u"checked"_s).toBool());
        // keep 1: the running one still stays
        s = Cleaners::scan(u"kernels"_s, {{u"keep"_s, 1}});
        QVERIFY(find(s.items, u"6.18.3-200.fc45.x86_64"_s).value(u"kept"_s).toBool());
        QCOMPARE(find(s.items, u"6.18.3-200.fc45.x86_64"_s).value(u"reason"_s).toString(), u"Running now"_s);
        // the running kernel, forged into the list, is never removed
        QVariantList items = s.items;
        for (QVariant &v : items) {
            QVariantMap m = v.toMap();
            m[u"kept"_s] = false;
            v = m;
        }
        Cleaners::CleanResult r = Cleaners::clean(u"kernels"_s, items, {});
        QVERIFY(r.ok);
        const QString l = log();
        QVERIFY2(l.contains(u"pkexec dnf remove -y "_s), qPrintable(l));
        QVERIFY(l.contains(u"kernel-core-6.17.9-300.fc45.x86_64"_s));
        QVERIFY(l.contains(u"kernel-devel-6.17.9-300.fc45.x86_64"_s));
        QVERIFY(l.contains(u"kernel-modules-6.18.1-200.fc45.x86_64"_s));
        QVERIFY(l.contains(u"kernel-core-6.19.1-100.fc45.x86_64"_s));    // forged: newest, not running
        QVERIFY(!l.contains(u"6.18.3-200"_s));
    }

    void containers()
    {
        clearLog();
        const Cleaners::ScanResult s = Cleaners::scan(u"containers"_s, {});
        QVERIFY(find(s.items, u"podman:ctr:a1a1a1a1a1a1a1a1"_s).value(u"kept"_s).toBool());
        QVERIFY(find(s.items, u"podman:ctr:b2b2b2b2b2b2b2b2"_s).value(u"kept"_s).toBool());
        QVERIFY(find(s.items, u"podman:ctr:d4d4d4d4d4d4d4d4"_s).isEmpty());    // running
        QVERIFY(!find(s.items, u"podman:ctr:c3c3c3c3c3c3c3c3"_s).value(u"checked"_s).toBool());
        QVERIFY(find(s.items, u"podman:img:cccccccccccccccc"_s).value(u"checked"_s).toBool());
        QVERIFY(!find(s.items, u"podman:img:dddddddddddddddd"_s).value(u"checked"_s).toBool());
        QVERIFY(find(s.items, u"podman:img:aaaaaaaaaaaaaaaa"_s).isEmpty());    // used
        QVERIFY(find(s.items, u"podman:img:e5e5e5e5e5e5e5e5"_s).isEmpty());    // the toolbox's
        QVERIFY(find(s.items, u"docker:img:2222222222bb"_s).value(u"checked"_s).toBool());
        QVERIFY(find(s.items, u"docker:img:1111111111aa"_s).isEmpty());
        QCOMPARE(find(s.items, u"docker:img:3333333333cc"_s).value(u"size"_s).toLongLong(), qint64(130000000));
        // everything, a toolbox forged in
        QVariantList items;
        for (const QVariant &v : s.items) {
            QVariantMap m = v.toMap();
            if (m.value(u"key"_s) == u"podman:ctr:b2b2b2b2b2b2b2b2"_s) {
                m[u"kept"_s] = false;
                m[u"id"_s] = u"b2b2b2b2b2b2b2b2"_s;
                m[u"tool"_s] = u"podman"_s;
                m[u"kind"_s] = u"container"_s;
            }
            items << m;
        }
        Cleaners::clean(u"containers"_s, items, {});
        const QString l = log();
        QVERIFY2(l.contains(u"podman rm c3c3c3c3c3c3c3c3\n"_s), qPrintable(l));
        QVERIFY(l.contains(u"podman rmi cccccccccccccccc dddddddddddddddd"_s));
        QVERIFY(l.contains(u"docker rm 0123456789ab"_s));
        QVERIFY(l.contains(u"docker rmi 2222222222bb 3333333333cc"_s));
        QVERIFY(!l.contains(u"b2b2"_s) && !l.contains(u"a1a1"_s));
        QVERIFY(!l.contains(u"pkexec"_s));
    }

    void dockerDesktop()
    {
        const Cleaners::ScanResult s = Cleaners::scan(u"dockervm"_s, {});
        QCOMPARE(s.items.size(), 1);
        QCOMPARE(s.items.first().toMap().value(u"size"_s).toLongLong(), kib(64));
        QCOMPARE(s.info.value(u"limit"_s).toLongLong(), qint64(1) << 30);
        QVERIFY(s.items.first().toMap().value(u"kept"_s).toBool());
        QCOMPARE(Cleaners::describe(u"dockervm"_s).value(u"action"_s).toString(), u"info"_s);
    }

    void coredumps()
    {
        clearLog();
        const Cleaners::ScanResult s = Cleaners::scan(u"coredumps"_s, {});
        QCOMPARE(s.items.size(), 2);
        QCOMPARE(find(s.items, u"core.crashy.1000.abc.777.1700000000000000.zst"_s).value(u"name"_s).toString(), u"crashy"_s);
        QVariantList items = s.items;
        items << QVariantMap{{u"key"_s, u"../../../etc/passwd"_s}} << QVariantMap{{u"key"_s, u"core.x/../../y"_s}};
        QVERIFY(Cleaners::clean(u"coredumps"_s, items, {}).ok);
        const QString l = log();
        const QString dir = R + u"/var/lib/systemd/coredump/"_s;
        QVERIFY2(l.contains(u"pkexec rm -f -- "_s + dir + u"core."_s), qPrintable(l));
        QVERIFY(l.contains(u"[root] rm -f -- "_s));
        QVERIFY(!l.contains(u"passwd"_s) && !l.contains(u"/y"_s));
        QVERIFY(QFile::exists(dir + u"core.other.1000.abc.778.1700000001000000.zst"_s));
    }

    void downloads()
    {
        // the automatic rule took the old ones already
        QVERIFY(QFile::exists(H + u"/.local/share/Trash/files/old-folder/a.txt"_s));
        make(H + u"/Downloads/older.pdf"_s, 16, 100);
        const Cleaners::ScanResult s = Cleaners::scan(u"downloads"_s, {{u"olderThanDays"_s, 90}});
        QCOMPARE(keys(s.items).join(u','), u"older.pdf"_s);
        QVERIFY(checked(s.items).isEmpty());
        const Cleaners::ScanResult week = Cleaners::scan(u"downloads"_s, {{u"olderThanDays"_s, 7}});
        QVERIFY(keys(week.items).contains(u"photo-dup.jpg"_s));
        QVERIFY(!keys(week.items).contains(u"new-file.zip"_s));
        Cleaners::clean(u"downloads"_s, s.items, {});
        QVERIFY(!QFile::exists(H + u"/Downloads/older.pdf"_s));
        QVERIFY(QFile::exists(H + u"/.local/share/Trash/files/older.pdf"_s));
        QVERIFY(QFile::exists(H + u"/Downloads/new-file.zip"_s));
    }

    void duplicates()
    {
        Cleaners::ScanResult s = Cleaners::scan(u"duplicates"_s, {});
        QVERIFY(s.info.value(u"notScanned"_s).toBool());
        s = Cleaners::scan(u"duplicates"_s, {{u"run"_s, true}, {u"minKiB"_s, 16}});
        QCOMPARE(s.info.value(u"groups"_s).toInt(), 1);
        QCOMPARE(s.items.size(), 3);
        QVERIFY(find(s.items, H + u"/Pictures/photo.jpg"_s).value(u"kept"_s).toBool());
        QCOMPARE(checked(s.items).size(), 2);
        // never every copy, even when all are given
        QVariantList all;
        for (const QVariant &v : s.items) {
            QVariantMap m = v.toMap();
            m[u"kept"_s] = false;
            all << m;
        }
        Cleaners::CleanResult r = Cleaners::clean(u"duplicates"_s, all, {});
        QVERIFY(!r.ok);
        QCOMPARE(r.count, 0);
        QVERIFY(QFile::exists(H + u"/Pictures/photo.jpg"_s) && QFile::exists(H + u"/Downloads/photo-dup.jpg"_s));
        r = Cleaners::clean(u"duplicates"_s, checked(s.items), {});
        QCOMPARE(r.count, 2);
        QVERIFY(QFile::exists(H + u"/Pictures/photo.jpg"_s));
        QVERIFY(!QFile::exists(H + u"/Documents/copy-of-photo.jpg"_s));
        QVERIFY(QFile::exists(H + u"/.local/share/Trash/files/photo-dup.jpg"_s));
    }

    void largeOld()
    {
        const Cleaners::ScanResult s = Cleaners::scan(u"largeold"_s, {{u"minMiB"_s, 2}, {u"olderThanDays"_s, 180}});
        QCOMPARE(keys(s.items).join(u','), H + u"/Projects/bigold.bin"_s);
        QVERIFY(checked(s.items).isEmpty());
    }

    void snapshots()
    {
        clearLog();
        // snapper refuses this user: only with administrator rights
        QFile denied(R + u"/fake/snapper-denied"_s);
        QVERIFY(denied.open(QIODevice::WriteOnly));
        denied.close();
        Cleaners::ScanResult s = Cleaners::scan(u"snapshots"_s, {});
        QVERIFY(s.needsAuth);
        QVERIFY(s.items.isEmpty());
        s = Cleaners::scan(u"snapshots"_s, {{u"elevated"_s, true}});
        QVERIFY(!s.needsAuth);
        QVERIFY2(log().contains(u"pkexec snapper --jsonout list --all-configs"_s), qPrintable(log()));
        QStringList k = keys(s.items);
        QCOMPARE(k, (QStringList{u"conf:1"_s, u"conf:2"_s, u"conf:3"_s, u"conf:4"_s, u"conf:5"_s, u"conf:6"_s, u"home:1"_s, u"home:2"_s, u"home:3"_s}));
        // made by hand: chosen only by the person
        const QVariantMap plasma = find(s.items, u"conf:1"_s);
        QCOMPARE(plasma.value(u"name"_s).toString(), u"vor plasma"_s);
        QVERIFY(plasma.value(u"manual"_s).toBool() && !plasma.value(u"checked"_s).toBool());
        QVERIFY(!plasma.value(u"reason"_s).toString().isEmpty());
        QVERIFY(!find(s.items, u"home:1"_s).value(u"checked"_s).toBool());
        QVERIFY(!find(s.items, u"conf:2"_s).value(u"checked"_s).toBool());
        for (const QString &t : {u"conf:4"_s, u"conf:5"_s, u"conf:6"_s, u"home:2"_s, u"home:3"_s}) QVERIFY(find(s.items, t).value(u"checked"_s).toBool());
        const QVariantList configs = s.info.value(u"configs"_s).toList();
        QCOMPARE(configs.size(), 2);
        QCOMPARE(configs[0].toMap().value(u"limits"_s).toMap().value(u"hourly"_s).toInt(), 10);
        QCOMPARE(configs[1].toMap().value(u"size"_s).toLongLong(), qint64(2147483648) + qint64(8589934592) + qint64(3221225472));
        QCOMPARE(configs[0].toMap().value(u"timelineCount"_s).toInt(), 3);

        clearLog();
        Cleaners::CleanResult r = Cleaners::clean(u"snapshots"_s, checked(s.items), {});
        QVERIFY(r.ok);
        QCOMPARE(r.count, 5);
        QCOMPARE(r.freed, qint64(5368709120) + qint64(4294967296) + qint64(1073741824) + qint64(8589934592) + qint64(3221225472));
        QString l = log();
        QVERIFY2(l.contains(u"pkexec snapper -c conf delete --sync 4 5 6\n[root] snapper -c conf delete --sync 4 5 6"_s), qPrintable(l));
        QVERIFY(l.contains(u"[root] snapper -c home delete --sync 2 3"_s));
        QVERIFY(!l.contains(u"-c root"_s));

        // timeline limits
        clearLog();
        QVERIFY(Cleaners::setTimelineLimits(u"conf"_s, {{u"hourly"_s, 5}, {u"daily"_s, 7}, {u"weekly"_s, 2}, {u"monthly"_s, 1}, {u"yearly"_s, 0}}).ok);
        QVERIFY(!Cleaners::setTimelineLimits(u"conf; rm -rf /"_s, {{u"hourly"_s, 1}}).ok);
        l = log();
        QVERIFY2(l.contains(u"[root] snapper -c conf set-config TIMELINE_LIMIT_HOURLY=5 TIMELINE_LIMIT_DAILY=7 TIMELINE_LIMIT_WEEKLY=2 TIMELINE_LIMIT_MONTHLY=1 TIMELINE_LIMIT_YEARLY=0"_s),
                 qPrintable(l));
        QVERIFY(!l.contains(u"rm -rf"_s));

        // the password dialog closed: nothing done, and it says so
        QFile cancel(R + u"/fake/pkexec-cancel"_s);
        QVERIFY(cancel.open(QIODevice::WriteOnly));
        cancel.close();
        clearLog();
        r = Cleaners::clean(u"snapshots"_s, checked(s.items), {});
        QVERIFY(!r.ok);
        QCOMPARE(r.count, 0);
        QVERIFY(r.message.contains(u"cancelled"_s));
        QVERIFY(!log().contains(u"[root]"_s));
        QFile::remove(R + u"/fake/pkexec-cancel"_s);
        QFile::remove(R + u"/fake/snapper-denied"_s);
    }

    void cleanupTestCase()
    {
        // nothing outside the test home, and no tool ran without the helper
        QVERIFY(QFile::exists(T + u"/outside/precious.txt"_s));
        QVERIFY(!log().contains(u"REFUSED"_s));
    }
};

int main(int argc, char **argv)
{
    // "storagetest --has-test-hooks": tests/run.sh asks before it starts
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    QCoreApplication app(argc, argv);
    StorageTest test;
    QTEST_SET_MAIN_SOURCE_PATH
    return QTest::qExec(&test, argc, argv);
}
#include "storagetest.moc"
