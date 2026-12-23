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
#include "processmodel.h"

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
