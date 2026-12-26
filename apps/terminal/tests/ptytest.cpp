/*
    The program on the pseudo terminal: the environment it gets (the test
    switches of this program stay out, SHELL is the shell that is started)
    and how it ends.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "../src/pty.h"

#include <QSignalSpy>
#include <QTest>

using namespace Qt::StringLiterals;

class PtyTest : public QObject
{
    Q_OBJECT

    // runs the program on a pseudo terminal until it ends: its output and exit code
    static bool run(const QString &program, const QStringList &args, QByteArray *output, int *code)
    {
        Pty pty;
        QByteArray out;
        QObject::connect(&pty, &Pty::received, &pty, [&out](const QByteArray &d) { out += d; });
        QSignalSpy finished(&pty, &Pty::finished);
        if (!pty.start(program, args, QString(), 80, 24)) return false;
        if (!finished.wait(5000) && finished.isEmpty()) return false;
        *output = out;
        *code = finished.at(0).at(0).toInt();
        return true;
    }

private Q_SLOTS:
    void shellGetsItsOwnName()
    {
        // X-09: SHELL names the shell that runs (not the one this program started from),
        // and nothing of REBREEZE_* reaches it
        qputenv("SHELL", "/usr/bin/some-other-shell");
        qputenv("REBREEZE_TERMINAL_TEST", "/tmp/secret-test-switch");
        qputenv("REBREEZE_TERMINAL_SHOTS", "/tmp/shots");
        QByteArray out;
        int code = -1;
        QVERIFY(run(u"/bin/sh"_s, {u"-c"_s, u"echo \"S=$SHELL T=${REBREEZE_TERMINAL_TEST-none} P=${REBREEZE_TERMINAL_SHOTS-none}\"; exit 3"_s}, &out, &code));
        QVERIFY2(out.contains("S=/bin/sh T=none P=none"), out.constData());
        QCOMPARE(code, 3);
        // a program that is no shell keeps the environment's SHELL, and gets no REBREEZE_* either
        QVERIFY(run(u"/usr/bin/env"_s, {}, &out, &code));
        QVERIFY2(out.contains("SHELL=/usr/bin/some-other-shell"), out.constData());
        QVERIFY2(!out.contains("REBREEZE_"), out.constData());
        QVERIFY2(out.contains("TERM=xterm-256color"), out.constData());
        QCOMPARE(code, 0);
        qunsetenv("REBREEZE_TERMINAL_TEST");
        qunsetenv("REBREEZE_TERMINAL_SHOTS");
    }
    void endStates()
    {
        // X-06: the codes the page decides on: 127 (cannot run), a signal (> 128 for the page), others
        QByteArray out;
        int code = -1;
        QVERIFY(run(u"/bin/sh"_s, {u"-c"_s, u"exit 127"_s}, &out, &code));
        QCOMPARE(code, 127);
        QVERIFY(run(u"/bin/sh"_s, {u"-c"_s, u"exit 1"_s}, &out, &code));
        QCOMPARE(code, 1);
        QVERIFY(run(u"/bin/sh"_s, {u"-c"_s, u"kill -9 $$"_s}, &out, &code));
        QVERIFY2(code > 128, qPrintable(QString::number(code)));
        // a program that does not exist does not start at all
        Pty pty;
        QVERIFY(!pty.start(u"/nonexistent/program"_s, {}, QString(), 80, 24));
    }
};

QTEST_GUILESS_MAIN(PtyTest)
#include "ptytest.moc"
