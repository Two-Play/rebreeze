/*
    Which shell is the default: passwd entry, then $SHELL, then /bin/sh.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "shell.h"

#include <QTest>

class ShellTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void passwdFirst()
    {
        QCOMPARE(Shell::pick(QStringLiteral("/bin/bash"), QStringLiteral("/bin/sh")), QStringLiteral("/bin/bash"));
    }
    void thenShellVariable()
    {
        QCOMPARE(Shell::pick(QString(), QStringLiteral("/bin/bash")), QStringLiteral("/bin/bash"));
        // a passwd shell that does not exist (or is no program) is passed over
        QCOMPARE(Shell::pick(QStringLiteral("/nonexistent/zsh"), QStringLiteral("/bin/bash")), QStringLiteral("/bin/bash"));
        QCOMPARE(Shell::pick(QStringLiteral("/etc"), QStringLiteral("/bin/bash")), QStringLiteral("/bin/bash"));
    }
    void shellsByName()
    {
        // X-12 and X-09: the common shells count as shells, any other program does not
        for (const char *p : {"/bin/bash", "/usr/bin/zsh", "fish", "sh", "/bin/dash", "/usr/bin/nu"}) QVERIFY2(Shell::isShell(QString::fromLatin1(p)), p);
        for (const char *p : {"htop", "/usr/bin/vim", "ssh", "/usr/bin/bashful", "", "/usr/bin/sleep"}) QVERIFY2(!Shell::isShell(QString::fromLatin1(p)), p);
    }
    void thenBinSh()
    {
        QCOMPARE(Shell::pick(QString(), QString()), QStringLiteral("/bin/sh"));
        QCOMPARE(Shell::pick(QStringLiteral("/nonexistent/a"), QStringLiteral("relative/b")), QStringLiteral("/bin/sh"));
    }
};

QTEST_GUILESS_MAIN(ShellTest)
#include "shelltest.moc"
