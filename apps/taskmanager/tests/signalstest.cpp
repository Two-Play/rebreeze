/*
    Signals from the process list: the stopped state of processes and
    groups, the signal table, what is asked before sending (the task
    manager itself, the desktop's processes, destructive signals), pausing
    and resuming a child process of this test, and the way through polkit
    for other users' processes (a fake helper instead of pkexec, so nothing
    is sent there). Only processes this test starts itself get a signal.

    Run it in a throw-away session (tests/run.sh runs it there).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "installed.h"
#include "processmodel.h"

#include <QDir>
#include <QFile>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include <csignal>
#include <sys/wait.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
QString stateOf(qint64 pid)
{
    QFile f(u"/proc/%1/stat"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray stat = f.readAll();
    const int close = stat.lastIndexOf(')');
    return close < 0 ? QString() : QString(QChar::fromLatin1(stat.at(close + 2)));
}

Proc proc(int pid, const QString &name, uint uid, const QString &unit, char state)
{
    Proc p;
    p.pid = pid;
    p.name = name;
    p.command = name;
    p.uid = uid;
    p.unit = unit;
    p.state = state;
    return p;
}

int roleOf(const ProcessModel &m, const QString &key, int role)
{
    const int row = m.indexOf(key);
    return row < 0 ? -1 : m.data(m.index(row), role).toInt();
}
}

class SignalsTest : public QObject
{
    Q_OBJECT
    QTemporaryDir m_dir;
    QList<QProcess *> m_children;

    // a child process of this test: "sleep", or a copy of it under another name
    QProcess *child(const QString &name = u"sleep"_s)
    {
        QString program = QStandardPaths::findExecutable(u"sleep"_s);
        if (name != u"sleep"_s) {
            const QString copy = m_dir.filePath(name);
            if (!QFile::exists(copy)) QFile::copy(program, copy);
            QFile::setPermissions(copy, QFile::ReadOwner | QFile::ExeOwner);
            program = copy;
        }
        auto *p = new QProcess(this);
        p->start(program, {u"300"_s});
        p->waitForStarted();
        m_children << p;
        return p;
    }

private Q_SLOTS:
    void cleanupTestCase()
    {
        // only our own children; a stopped one first goes on, then ends
        for (QProcess *p : std::as_const(m_children)) {
            if (p->state() == QProcess::NotRunning) continue;
            ::kill(p->processId(), SIGCONT);
            p->kill();
            p->waitForFinished(2000);
        }
    }

    void stoppedState()
    {
        const uint me = getuid();
        ProcessModel m;
        m.update({proc(1001, u"worker"_s, me, u"foo.service"_s, 'T'), proc(1002, u"worker"_s, me, u"foo.service"_s, 'S'),
                  proc(1003, u"worker"_s, me, u"foo.service"_s, 'T'), proc(1004, u"single"_s, me, u""_s, 'T'),
                  proc(1005, u"other"_s, me, u""_s, 'R')});
        // the group shows how many of its processes are paused
        QCOMPARE(roleOf(m, u"unit:foo.service"_s, ProcessModel::StoppedRole), 2);
        QCOMPARE(roleOf(m, u"pid:1004"_s, ProcessModel::StoppedRole), 1);
        QCOMPARE(roleOf(m, u"pid:1005"_s, ProcessModel::StoppedRole), 0);
        // and each process when it is opened
        m.toggleExpanded(u"unit:foo.service"_s);
        QCOMPARE(roleOf(m, u"pid:1001"_s, ProcessModel::StoppedRole), 1);
        QCOMPARE(roleOf(m, u"pid:1002"_s, ProcessModel::StoppedRole), 0);
        QCOMPARE(m.roleNames().value(ProcessModel::StoppedRole), QByteArray("stopped"));
    }

    void signalTable()
    {
        ProcessModel m;
        const QVariantList list = m.signalList();
        QCOMPARE(list.size(), 31);
        QStringList names;
        for (const QVariant &v : list) {
            const QVariantMap s = v.toMap();
            names << s.value(u"name"_s).toString();
            QVERIFY(!s.value(u"description"_s).toString().isEmpty());
            QVERIFY(s.value(u"number"_s).toInt() > 0);
        }
        QVERIFY(names.contains(u"SIGSTOP"_s) && names.contains(u"SIGCONT"_s) && names.contains(u"SIGKILL"_s));
        QCOMPARE(ProcessModel::signalName(SIGKILL), u"SIGKILL"_s);
        QVERIFY(ProcessModel::isDestructive(SIGKILL));
        QVERIFY(ProcessModel::isDestructive(SIGABRT));
        QVERIFY(!ProcessModel::isDestructive(SIGTERM));
        QVERIFY(!ProcessModel::isDestructive(SIGSTOP));
        QVERIFY(!ProcessModel::isDestructive(SIGCONT));
        QVERIFY(ProcessModel::isStopping(SIGSTOP) && ProcessModel::isStopping(SIGTSTP) && !ProcessModel::isStopping(SIGCONT));
    }

    void aliveAndReused()
    {
        ProcessModel m;
        QProcess *c = child();
        const int pid = int(c->processId());
        const QString key = u"pid:"_s + QString::number(pid);
        QCOMPARE(m.aliveCount(key), 1);
        // this program is never asked about
        QCOMPARE(m.aliveCount(u"pid:"_s + QString::number(getpid())), 0);
        // a reading that knows the number with another start time: the process
        // shown has ended and the number was given out again, so nothing is sent
        Proc old = proc(pid, u"sleep"_s, getuid(), u""_s, 'S');
        old.start = 1;
        m.update({old});
        QCOMPARE(m.aliveCount(key), 0);
        QSignalSpy spy(&m, &ProcessModel::signalResult);
        QVERIFY(!m.sendSignal(key, SIGSTOP));
        QVERIFY(spy.wait(2000));
        QVERIFY(stateOf(pid) != u"T"_s); // not stopped
        // a zombie (ended, not collected by its parent) does not count as running
        const pid_t z = fork();
        if (z == 0) _exit(0);
        QVERIFY(z > 0);
        QTRY_COMPARE(stateOf(z), u"Z"_s);
        QCOMPARE(m.aliveCount(u"pid:"_s + QString::number(z)), 0);
        ::waitpid(z, nullptr, 0);
    }
    void neverItself()
    {
        ProcessModel m;
        const QString self = u"pid:%1"_s.arg(getpid());
        QVERIFY(m.signalCheck(self, SIGSTOP).value(u"self"_s).toBool());
        QSignalSpy result(&m, &ProcessModel::signalResult);
        QVERIFY(!m.sendSignal(self, SIGSTOP));
        QTRY_COMPARE(result.size(), 1);
        QCOMPARE(result.at(0).at(2).toBool(), false);
        QVERIFY(result.at(0).at(3).toString().contains(u"itself"_s));
        QCOMPARE(stateOf(getpid()) == u"T"_s, false);
    }

    void desktopProtected()
    {
        // a copy of sleep that calls itself plasmashell
        QProcess *fake = child(u"plasmashell"_s);
        QProcess *plain = child();
        const int pid = int(fake->processId());
        ProcessModel m;
        m.update({proc(pid, u"plasmashell"_s, getuid(), u""_s, 'S'), proc(int(plain->processId()), u"sleep"_s, getuid(), u""_s, 'S')});
        const QVariantMap stop = m.signalCheck(u"pid:%1"_s.arg(pid), SIGSTOP);
        QCOMPARE(stop.value(u"protectedName"_s).toString(), u"plasmashell"_s);
        QVERIFY(stop.value(u"stopping"_s).toBool());
        QVERIFY(!stop.value(u"elevated"_s).toBool());
        QVERIFY(m.signalCheck(u"pid:%1"_s.arg(pid), SIGKILL).value(u"destructive"_s).toBool());
        QVERIFY(m.signalCheck(u"pid:%1"_s.arg(plain->processId()), SIGSTOP).value(u"protectedName"_s).toString().isEmpty());
        // another user's plasmashell is not this desktop
        m.update({proc(pid, u"plasmashell"_s, getuid() + 1, u""_s, 'S')});
        QVERIFY(m.signalCheck(u"pid:%1"_s.arg(pid), SIGSTOP).value(u"protectedName"_s).toString().isEmpty());
    }

    void pauseAndResume()
    {
        QProcess *c = child();
        const int pid = int(c->processId());
        const QString key = u"pid:%1"_s.arg(pid);
        ProcessModel m;
        m.update({proc(pid, u"sleep"_s, getuid(), u""_s, 'S')});
        QSignalSpy result(&m, &ProcessModel::signalResult);

        QVERIFY(m.sendSignal(key, SIGSTOP));
        QTRY_COMPARE(result.size(), 1);
        QVERIFY2(result.at(0).at(2).toBool(), qPrintable(result.at(0).at(3).toString()));
        QTRY_COMPARE(stateOf(pid), u"T"_s);

        QVERIFY(m.sendSignal(key, SIGCONT));
        QTRY_COMPARE(result.size(), 2);
        QVERIFY(result.at(1).at(2).toBool());
        QTRY_VERIFY(stateOf(pid) != u"T"_s);

        // a group: every process in it, the task manager itself left out
        QProcess *c2 = child();
        const int pid2 = int(c2->processId());
        m.update({proc(pid, u"sleep"_s, getuid(), u"t.service"_s, 'S'), proc(pid2, u"sleep"_s, getuid(), u"t.service"_s, 'S'),
                  proc(getpid(), u"signalstest"_s, getuid(), u"t.service"_s, 'R')});
        QVERIFY(m.sendSignal(u"unit:t.service"_s, SIGSTOP));
        QTRY_COMPARE(result.size(), 3);
        QVERIFY(result.at(2).at(2).toBool());
        QTRY_COMPARE(stateOf(pid), u"T"_s);
        QTRY_COMPARE(stateOf(pid2), u"T"_s);
        QVERIFY(stateOf(getpid()) != u"T"_s);
        QVERIFY(m.sendSignal(u"unit:t.service"_s, SIGCONT));
        QTRY_VERIFY(stateOf(pid) != u"T"_s && stateOf(pid2) != u"T"_s);

        // Kill ends it
        QVERIFY(m.sendSignal(key, SIGKILL));
        QVERIFY(c->waitForFinished(3000));
        QCOMPARE(c->exitStatus(), QProcess::CrashExit);
    }

    void desktopNames()
    {
        // T-01: the desktop's own programs are all asked about, as the owner runs them
        ProcessModel m;
        QList<Proc> procs;
        QStringList keys;
        for (const QString &name : {u"kwin_wayland"_s, u"plasmashell"_s, u"systemd"_s, u"plasma_session"_s, u"ksmserver"_s, u"kded6"_s,
                                    u"dbus-broker"_s, u"Xwayland"_s}) {
            QProcess *c = child(name);
            const int pid = int(c->processId());
            procs << proc(pid, name, getuid(), u""_s, 'S');
            keys << u"pid:%1"_s.arg(pid);
        }
        QProcess *plain = child();
        procs << proc(int(plain->processId()), u"sleep"_s, getuid(), u""_s, 'S');
        m.update(procs);
        for (int i = 0; i < keys.size(); ++i) {
            // "End task" (SIGTERM) asks too, not only the pausing signals
            const QVariantMap check = m.signalCheck(keys.at(i), SIGTERM);
            QVERIFY2(!check.value(u"protectedName"_s).toString().isEmpty(), qPrintable(procs.at(i).name));
            QCOMPARE(check.value(u"protectedName"_s).toString(), procs.at(i).name);
            QVERIFY(!check.value(u"self"_s).toBool());
        }
        QVERIFY(m.signalCheck(u"pid:%1"_s.arg(plain->processId()), SIGTERM).value(u"protectedName"_s).toString().isEmpty());
        // nothing was sent by asking
        for (const QString &k : keys) QVERIFY(stateOf(k.mid(4).toLongLong()) != u"T"_s);
    }

    void elevationOnlyFromSystemFolders()
    {
        // T-02: pkexec comes from the system folders only; the helper of the
        // environment counts in a test only (never run for real here)
        QCOMPARE(ProcessModel::systemDirs(), (QStringList{u"/usr/bin"_s, u"/bin"_s}));
        const QString fakeBin = m_dir.filePath(u"fakebin"_s), sysBin = m_dir.filePath(u"sysbin"_s);
        QVERIFY(QDir().mkpath(fakeBin) && QDir().mkpath(sysBin));
        auto script = [](const QString &path) {
            QFile f(path);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write("#!/bin/sh\nexit 0\n");
            f.close();
            QFile::setPermissions(path, QFile::ReadOwner | QFile::ExeOwner);
        };
        script(fakeBin + u"/pkexec"_s);
        const QByteArray oldPath = qgetenv("PATH");
        qputenv("PATH", (fakeBin + u':' + QString::fromLocal8Bit(oldPath)).toLocal8Bit());
        // a pkexec in the user's $PATH is found by the plain search, but never used
        QCOMPARE(QStandardPaths::findExecutable(u"pkexec"_s), fakeBin + u"/pkexec"_s);
        QVERIFY(ProcessModel::elevationHelper(false, u""_s, {sysBin}).isEmpty());
        script(sysBin + u"/pkexec"_s);
        QCOMPARE(ProcessModel::elevationHelper(false, u""_s, {sysBin}), sysBin + u"/pkexec"_s);
        // outside a test the environment's replacement is ignored
        QCOMPARE(ProcessModel::elevationHelper(false, u"/tmp/evil"_s, {sysBin}), sysBin + u"/pkexec"_s);
        // in a test it replaces pkexec, and nothing falls back to the real one
        QCOMPARE(ProcessModel::elevationHelper(true, u"/tmp/helper"_s, {sysBin}), u"/tmp/helper"_s);
        QVERIFY(ProcessModel::elevationHelper(true, u""_s, {sysBin}).isEmpty());
        qputenv("PATH", oldPath);
    }

    void stubbornStaysAlive()
    {
        // T-11: a process that ignores SIGTERM is still running afterwards
        // (the question "still running?" is asked), one that ends is not
        auto *stubborn = new QProcess(this);
        stubborn->start(u"/bin/sh"_s, {u"-c"_s, u"trap '' TERM; exec sleep 300"_s});
        QVERIFY(stubborn->waitForStarted());
        m_children << stubborn;
        QProcess *normal = child();
        const int pid = int(stubborn->processId()), pid2 = int(normal->processId());
        const QString key = u"pid:%1"_s.arg(pid), key2 = u"pid:%1"_s.arg(pid2);
        ProcessModel m;
        m.update({proc(pid, u"sleep"_s, getuid(), u""_s, 'S'), proc(pid2, u"sleep"_s, getuid(), u""_s, 'S')});
        // the shell has become sleep: the signal is ignored from then on
        QTRY_VERIFY([pid] { QFile f(u"/proc/%1/comm"_s.arg(pid)); return f.open(QIODevice::ReadOnly) && f.readAll().trimmed() == "sleep"; }());
        QSignalSpy result(&m, &ProcessModel::signalResult);
        QVERIFY(m.sendSignal(key, SIGTERM));
        QVERIFY(m.sendSignal(key2, SIGTERM));
        QTRY_COMPARE(result.size(), 2);
        QTRY_COMPARE(m.aliveCount(key2), 0);
        QTRY_COMPARE(normal->state(), QProcess::NotRunning);
        QTest::qWait(300);
        QCOMPARE(m.aliveCount(key), 1);
        QVERIFY(m.sendSignal(key, SIGKILL));
        QTRY_COMPARE(stubborn->state(), QProcess::NotRunning);
        QCOMPARE(m.aliveCount(key), 0);
    }

    void searchOpensGroup()
    {
        // T-12: a search that only a child matches opens its group; one the group's
        // own name matches does not
        const uint me = getuid();
        ProcessModel m;
        m.update({proc(2001, u"worker"_s, me, u"foo.service"_s, 'S'), proc(2002, u"helper"_s, me, u"foo.service"_s, 'S'),
                  proc(2003, u"other"_s, me, u"bar.service"_s, 'S'), proc(2004, u"other"_s, me, u"bar.service"_s, 'S')});
        const QString foo = u"unit:foo.service"_s, bar = u"unit:bar.service"_s;
        QCOMPARE(roleOf(m, foo, ProcessModel::ExpandedRole), 0);
        QVERIFY(m.indexOf(u"pid:2002"_s) < 0);
        m.setFilter(u"helper"_s);
        QCOMPARE(roleOf(m, foo, ProcessModel::ExpandedRole), 1);
        QVERIFY(m.indexOf(u"pid:2002"_s) > m.indexOf(foo));
        QVERIFY(m.indexOf(bar) < 0);
        // the pid of a child works too
        m.setFilter(u"2001"_s);
        QCOMPARE(roleOf(m, foo, ProcessModel::ExpandedRole), 1);
        // the group's own name: stays closed
        m.setFilter(u"foo"_s);
        QCOMPARE(roleOf(m, foo, ProcessModel::ExpandedRole), 0);
        QVERIFY(m.indexOf(u"pid:2001"_s) < 0);
        // a click on the arrow cannot close it while the search stays
        m.setFilter(u"helper"_s);
        m.toggleExpanded(foo);
        QCOMPARE(roleOf(m, foo, ProcessModel::ExpandedRole), 1);
        // no search: closed again (the toggle above opened it for real)
        m.setFilter(QString());
        m.toggleExpanded(foo);
        QCOMPARE(roleOf(m, foo, ProcessModel::ExpandedRole), 0);
    }

    void installedLocation()
    {
        // T-07: shortcut and watcher only for an installed program, never from a build folder
        QVERIFY(runsInstalled(u"/usr/bin"_s, u"/home/u"_s));
        QVERIFY(runsInstalled(u"/usr/local/bin"_s, u"/home/u"_s));
        QVERIFY(runsInstalled(u"/home/u/.local/bin"_s, u"/home/u"_s));
        QVERIFY(!runsInstalled(u"/home/u/.cache/rebreeze/taskmanager-build"_s, u"/home/u"_s));
        QVERIFY(!runsInstalled(u"/home/u/.local/bin/sub"_s, u"/home/u"_s));
        QVERIFY(!runsInstalled(u"/home/other/.local/bin"_s, u"/home/u"_s));
        QVERIFY(!runsInstalled(u"/tmp/usr/bin"_s, u"/home/u"_s));
    }

    void otherUsers()
    {
        // a child of this test, but the model believes it is another
        // user's: it goes to the helper, which only writes down its
        // arguments; nothing is sent
        QProcess *c = child();
        const int pid = int(c->processId());
        const QString key = u"pid:%1"_s.arg(pid);
        const QString log = m_dir.filePath(u"helper.log"_s), helper = m_dir.filePath(u"helper.sh"_s);
        QFile h(helper);
        QVERIFY(h.open(QIODevice::WriteOnly));
        h.write("#!/bin/sh\necho \"$@\" >>\"" + log.toUtf8() + "\"\n"
                "[ \"$FAKE_CODE\" = 1 ] && echo 'kill: sending signal failed' >&2\nexit ${FAKE_CODE:-0}\n");
        h.close();
        QFile::setPermissions(helper, QFile::ReadOwner | QFile::ExeOwner);
        qputenv("REBREEZE_TASKMANAGER_ELEVATE", helper.toUtf8());
        qputenv("REBREEZE_TASKMANAGER_TEST", "1"); // the helper is only used in a test

        ProcessModel m;
        m.update({proc(pid, u"sleep"_s, getuid() + 1, u""_s, 'S')});
        QVERIFY(m.signalCheck(key, SIGSTOP).value(u"elevated"_s).toBool());
        QSignalSpy result(&m, &ProcessModel::signalResult);

        QVERIFY(m.sendSignal(key, SIGSTOP));
        QTRY_COMPARE(result.size(), 1);
        QVERIFY(result.at(0).at(2).toBool());
        QFile l(log);
        QVERIFY(l.open(QIODevice::ReadOnly));
        const QString args = QString::fromUtf8(l.readAll()).trimmed();
        QVERIFY2(args.endsWith(u"kill -19 -- %1"_s.arg(pid)), qPrintable(args));
        QVERIFY(args.startsWith(u"/"_s)); // kill with its full path
        // the helper is fake: the process still runs
        QVERIFY(stateOf(pid) != u"T"_s);

        // the password dialog closed
        qputenv("FAKE_CODE", "126");
        QVERIFY(m.sendSignal(key, SIGSTOP));
        QTRY_COMPARE(result.size(), 2);
        QVERIFY(!result.at(1).at(2).toBool());
        QVERIFY(result.at(1).at(3).toString().contains(u"cancelled"_s));
        // kill itself failed: its message is shown
        qputenv("FAKE_CODE", "1");
        QVERIFY(m.sendSignal(key, SIGTERM));
        QTRY_COMPARE(result.size(), 3);
        QVERIFY(!result.at(2).at(2).toBool());
        QVERIFY(result.at(2).at(3).toString().contains(u"sending signal failed"_s));
        // a helper that cannot be started
        qputenv("REBREEZE_TASKMANAGER_ELEVATE", m_dir.filePath(u"missing"_s).toUtf8());
        QVERIFY(m.sendSignal(key, SIGTERM));
        QTRY_COMPARE(result.size(), 4);
        QVERIFY(!result.at(3).at(2).toBool());
        QVERIFY(result.at(3).at(3).toString().contains(u"pkexec"_s));
        qunsetenv("REBREEZE_TASKMANAGER_ELEVATE");
        qunsetenv("FAKE_CODE");

        // tests never ask for a real password
        qputenv("REBREEZE_TASKMANAGER_TEST", "1");
        QVERIFY(!m.sendSignal(key, SIGTERM));
        QTRY_COMPARE(result.size(), 5);
        QVERIFY(!result.at(4).at(2).toBool());
        qunsetenv("REBREEZE_TASKMANAGER_TEST");
    }
};

QTEST_MAIN(SignalsTest)
#include "signalstest.moc"
