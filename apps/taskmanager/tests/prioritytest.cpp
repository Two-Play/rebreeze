/*
    Priority and details of processes: nice, CPU scheduling policy and I/O
    priority set on child processes of this test (checked in /proc, with
    sched_getscheduler and ioprio_get), a whole group at once, raising the
    priority and other users' processes through polkit (a fake helper
    instead of pkexec: nothing is changed there), and the details read from
    /proc, with "not available" for what may not be read.

    Only processes this test starts itself are changed. Run it in a
    throw-away session (tests/run.sh runs it there).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "procdetails.h"
#include "processmodel.h"

#include <QDir>
#include <QFile>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include <csignal>
#include <sched.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
QList<QByteArray> stat(qint64 pid)
{
    QFile f(u"/proc/%1/stat"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray s = f.readAll();
    // numbered as in proc(5): 3 = state, 19 = nice
    return QList<QByteArray>{QByteArray(), QByteArray(), QByteArray()} + s.mid(s.lastIndexOf(')') + 2).trimmed().split(' ');
}
int niceOf(qint64 pid)
{
    return stat(pid).value(19).toInt();
}
int ioClassOf(qint64 pid)
{
    const long v = syscall(SYS_ioprio_get, 1, int(pid));
    return v < 0 ? -1 : int(v >> 13);
}

Proc proc(int pid, uint uid, const QString &unit)
{
    Proc p;
    p.pid = pid;
    p.name = u"sleep"_s;
    p.uid = uid;
    p.unit = unit;
    p.state = 'S';
    return p;
}

QVariantMap rowOf(const QVariantMap &details, const QString &id)
{
    for (const QVariant &s : details.value(u"sections"_s).toList()) {
        for (const QVariant &r : s.toMap().value(u"rows"_s).toList()) {
            if (r.toMap().value(u"id"_s).toString() == id) return r.toMap();
        }
    }
    return {};
}
}

class PriorityTest : public QObject
{
    Q_OBJECT
    QTemporaryDir m_dir;
    QList<QProcess *> m_children;
    QString m_log;

    qint64 child()
    {
        auto *p = new QProcess(this);
        p->start(QStandardPaths::findExecutable(u"sleep"_s), {u"300"_s});
        p->waitForStarted();
        m_children << p;
        return p->processId();
    }
    // a helper in place of pkexec that only writes down its arguments
    void fakeHelper(int code)
    {
        const QString helper = m_dir.filePath(u"helper.sh"_s);
        m_log = m_dir.filePath(u"helper.log"_s);
        QFile::remove(m_log);
        QFile::remove(helper); // (read-only from the last time)
        QFile h(helper);
        QVERIFY(h.open(QIODevice::WriteOnly | QIODevice::Truncate));
        h.write("#!/bin/sh\nfor a; do printf '%s|' \"$a\"; done >>\"" + m_log.toUtf8() + "\"\necho >>\"" + m_log.toUtf8() + "\"\nexit "
                + QByteArray::number(code) + "\n");
        h.close();
        QFile::setPermissions(helper, QFile::ReadOwner | QFile::ExeOwner);
        qputenv("REBREEZE_TASKMANAGER_ELEVATE", helper.toUtf8());
        qputenv("REBREEZE_TASKMANAGER_TEST", "1"); // the helper is only used in a test
    }
    QString helperLog() const
    {
        QFile l(m_log);
        return l.open(QIODevice::ReadOnly) ? QString::fromUtf8(l.readAll()).trimmed() : QString();
    }

private Q_SLOTS:
    void cleanup()
    {
        qunsetenv("REBREEZE_TASKMANAGER_ELEVATE");
        qunsetenv("REBREEZE_TASKMANAGER_TEST");
    }
    void cleanupTestCase()
    {
        for (QProcess *p : std::as_const(m_children)) {
            if (p->state() == QProcess::NotRunning) continue;
            p->kill();
            p->waitForFinished(2000);
        }
    }

    void texts()
    {
        QCOMPARE(ProcDetails::priorityText(0, SCHED_OTHER), u"Normal"_s);
        QCOMPARE(ProcDetails::priorityText(10, SCHED_OTHER), u"Low"_s);
        QCOMPARE(ProcDetails::priorityText(-5, SCHED_OTHER), u"High"_s);
        QCOMPARE(ProcDetails::priorityText(0, SCHED_IDLE), u"Idle"_s);
        QCOMPARE(ProcDetails::priorityText(5, SCHED_BATCH), u"Below normal (batch)"_s);
        QCOMPARE(ProcDetails::ioLevelOf(0), 4);
        QCOMPARE(ProcDetails::ioLevelOf(19), 7);
    }

    void lowerOwn()
    {
        const qint64 pid = child();
        const QString key = u"pid:%1"_s.arg(pid);
        ProcessModel m;
        m.update({proc(int(pid), getuid(), u""_s)});
        QSignalSpy result(&m, &ProcessModel::priorityResult);

        QVERIFY(m.setNice(key, 10));
        QTRY_COMPARE(result.size(), 1);
        QVERIFY2(result.at(0).at(1).toBool(), qPrintable(result.at(0).at(2).toString()));
        QCOMPARE(niceOf(pid), 10);
        QCOMPARE(m.priorityOf(key).value(u"nice"_s).toInt(), 10);

        QVERIFY(m.setPolicy(key, SCHED_IDLE));
        QTRY_COMPARE(result.size(), 2);
        QVERIFY2(result.at(1).at(1).toBool(), qPrintable(result.at(1).at(2).toString()));
        QCOMPARE(sched_getscheduler(pid_t(pid)), SCHED_IDLE);
        QCOMPARE(m.priorityOf(key).value(u"policy"_s).toInt(), SCHED_IDLE);

        QVERIFY(m.setIoPriority(key, ProcDetails::IoIdle, 0));
        QTRY_COMPARE(result.size(), 3);
        QVERIFY2(result.at(2).at(1).toBool(), qPrintable(result.at(2).at(2).toString()));
        QCOMPARE(ioClassOf(pid), int(ProcDetails::IoIdle));
        QCOMPARE(m.priorityOf(key).value(u"ioClass"_s).toInt(), int(ProcDetails::IoIdle));

        QVERIFY(m.setIoPriority(key, ProcDetails::IoBestEffort, 6));
        QTRY_COMPARE(result.size(), 4);
        QCOMPARE(ioClassOf(pid), int(ProcDetails::IoBestEffort));
        QCOMPARE(m.priorityOf(key).value(u"ioLevel"_s).toInt(), 6);

        // the list shows it after the next scan
        Proc p = proc(int(pid), getuid(), u""_s);
        p.nice = 10;
        p.policy = SCHED_IDLE;
        m.update({p});
        QCOMPARE(m.data(m.index(m.indexOf(key)), ProcessModel::PriorityRole).toString(), u"Idle"_s);
        QCOMPARE(m.data(m.index(m.indexOf(key)), ProcessModel::NiceRole).toInt(), 10);
    }

    void wholeGroup()
    {
        const qint64 a = child(), b = child();
        ProcessModel m;
        m.update({proc(int(a), getuid(), u"t.service"_s), proc(int(b), getuid(), u"t.service"_s)});
        QSignalSpy result(&m, &ProcessModel::priorityResult);
        QVERIFY(m.setNice(u"unit:t.service"_s, 7));
        QTRY_COMPARE(result.size(), 1);
        QVERIFY(result.at(0).at(1).toBool());
        QCOMPARE(niceOf(a), 7);
        QCOMPARE(niceOf(b), 7);
        QCOMPARE(m.priorityOf(u"unit:t.service"_s).value(u"nice"_s).toInt(), 7);
        // one differs: mixed
        QVERIFY(m.setNice(u"pid:%1"_s.arg(b), 9));
        QTRY_COMPARE(result.size(), 2);
        QCOMPARE(m.priorityOf(u"unit:t.service"_s).value(u"nice"_s).toInt(), int(ProcessModel::kMixed));
        Proc pa = proc(int(a), getuid(), u"t.service"_s), pb = proc(int(b), getuid(), u"t.service"_s);
        pa.nice = 7;
        pb.nice = 9;
        m.update({pa, pb});
        QCOMPARE(m.data(m.index(m.indexOf(u"unit:t.service"_s)), ProcessModel::NiceRole).toInt(), int(ProcessModel::kMixed));
        QCOMPARE(m.data(m.index(m.indexOf(u"unit:t.service"_s)), ProcessModel::PriorityRole).toString(), u"Mixed"_s);
    }

    void raiseNeedsRights()
    {
        struct rlimit limit;
        getrlimit(RLIMIT_NICE, &limit);
        if (limit.rlim_cur > 20) QSKIP("this session may raise the priority without rights (RLIMIT_NICE)");
        const qint64 pid = child();
        setpriority(PRIO_PROCESS, id_t(pid), 10);
        ProcessModel m;
        m.update({proc(int(pid), getuid(), u""_s)});
        fakeHelper(0);
        QSignalSpy result(&m, &ProcessModel::priorityResult);
        QVERIFY(m.setNice(u"pid:%1"_s.arg(pid), -5));
        QTRY_COMPARE(result.size(), 1);
        QVERIFY(result.at(0).at(1).toBool());
        const QString log = helperLog();
        QVERIFY2(log.contains(u"/renice|-n|-5|-p|%1|"_s.arg(pid)), qPrintable(log));
        // the helper is fake: nothing changed
        QCOMPARE(niceOf(pid), 10);

        // the password dialog closed
        fakeHelper(126);
        QVERIFY(m.setNice(u"pid:%1"_s.arg(pid), -5));
        QTRY_COMPARE(result.size(), 2);
        QVERIFY(!result.at(1).at(1).toBool());
        QVERIFY(result.at(1).at(2).toString().contains(u"cancelled"_s));
    }

    void otherUsers()
    {
        // the model believes the child is another user's: no direct change
        const qint64 pid = child();
        const QString key = u"pid:%1"_s.arg(pid);
        ProcessModel m;
        m.update({proc(int(pid), getuid() + 1, u""_s)});
        fakeHelper(0);
        QSignalSpy result(&m, &ProcessModel::priorityResult);
        QVERIFY(m.setIoPriority(key, ProcDetails::IoBestEffort, 2));
        QTRY_COMPARE(result.size(), 1);
        QVERIFY(helperLog().contains(u"/ionice|-c|2|-n|2|-p|%1|"_s.arg(pid)));
        QVERIFY(m.setPolicy(key, SCHED_BATCH));
        QTRY_COMPARE(result.size(), 2);
        QVERIFY2(helperLog().contains(u"|sh|--batch|%1|"_s.arg(pid)), qPrintable(helperLog()));
        QCOMPARE(sched_getscheduler(pid_t(pid)), SCHED_OTHER);

        // tests never ask for a real password
        qunsetenv("REBREEZE_TASKMANAGER_ELEVATE");
        qputenv("REBREEZE_TASKMANAGER_TEST", "1");
        QVERIFY(!m.setNice(key, 3));
        QTRY_COMPARE(result.size(), 3);
        QVERIFY(!result.at(2).at(1).toBool());
        QVERIFY(result.at(2).at(2).toString().contains(u"test"_s));
    }

    void detailsOwn()
    {
        const qint64 pid = child();
        ProcessModel m;
        const QVariantMap d = m.details(int(pid));
        QCOMPARE(d.value(u"ppid"_s).toInt(), int(getpid()));
        QVERIFY(d.value(u"exe"_s).toString().endsWith(u"/sleep"_s));
        QCOMPARE(d.value(u"command"_s).toString(), QStandardPaths::findExecutable(u"sleep"_s) + u" 300"_s);
        QVERIFY(!d.value(u"cwd"_s).toString().isEmpty());
        for (const QString &id : {u"pid"_s, u"ppid"_s, u"user"_s, u"command"_s, u"exe"_s, u"cwd"_s, u"start"_s, u"runtime"_s, u"state"_s,
                                  u"threads"_s, u"nice"_s, u"priority"_s, u"policy"_s, u"io"_s, u"cputime"_s, u"rss"_s, u"swap"_s,
                                  u"read"_s, u"write"_s, u"files"_s, u"sockets"_s, u"cgroup"_s}) {
            const QVariantMap r = rowOf(d, id);
            QVERIFY2(r.value(u"available"_s).toBool(), qPrintable(id));
        }
        // stdin, stdout and stderr, plus whatever the test runner let the child inherit
        const int open = int(QDir(u"/proc/%1/fd"_s.arg(pid)).entryList(QDir::AllEntries | QDir::System | QDir::Hidden | QDir::NoDotAndDotDot).size());
        QVERIFY(open >= 3);
        QCOMPARE(rowOf(d, u"files"_s).value(u"value"_s).toString(), QString::number(open));
        QCOMPARE(rowOf(d, u"sockets"_s).value(u"value"_s).toString(), u"0"_s);
        QVERIFY(rowOf(d, u"parent"_s).isEmpty());
        QVERIFY(m.environment(int(pid)).contains(u"PATH="_s));
        // a paused process says so
        ::kill(pid_t(pid), SIGSTOP);
        QTRY_COMPARE(stat(pid).value(3), QByteArray("T"));
        QCOMPARE(rowOf(m.details(int(pid)), u"state"_s).value(u"value"_s).toString(), u"Stopped (paused)"_s);
        ::kill(pid_t(pid), SIGCONT);
    }

    void detailsNotAvailable()
    {
        // pid 1 belongs to root: only read, nothing changed
        if (getuid() == 0) QSKIP("runs as root");
        ProcessModel m;
        const QVariantMap d = m.details(1);
        QVERIFY(!d.value(u"gone"_s).toBool());
        for (const QString &id : {u"exe"_s, u"cwd"_s, u"read"_s, u"write"_s, u"files"_s, u"sockets"_s}) {
            const QVariantMap r = rowOf(d, id);
            QVERIFY2(!r.isEmpty() && !r.value(u"available"_s).toBool() && r.value(u"value"_s).toString().isEmpty(), qPrintable(id));
        }
        // what everybody may read is there
        QVERIFY(rowOf(d, u"state"_s).value(u"available"_s).toBool());
        QCOMPARE(rowOf(d, u"user"_s).value(u"value"_s).toString(), u"root"_s);
        QVERIFY(m.environment(1).isEmpty());
        // a process that is gone
        QVERIFY(m.details(999999999).value(u"gone"_s).toBool());
    }
};

QTEST_MAIN(PriorityTest)
#include "prioritytest.moc"
