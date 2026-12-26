// SPDX-License-Identifier: GPL-2.0-or-later
#include "common.h"
#include "testhooks.h"

#include <QDir>
#include <QStandardPaths>
#include <QSysInfo>

using namespace Qt::StringLiterals;

namespace Backup
{
namespace
{
qint64 s_offset = 0;      // test clock: seconds added to its start
bool s_started = false;
QDateTime s_start;
}

bool testMode()
{
    // only a test build knows the switch (testhooks.h)
    static const bool test = !TEST_ENV("REBREEZE_BACKUP_TEST").isEmpty();
    return test;
}

QDateTime now()
{
    if (!testMode()) return QDateTime::currentDateTime();
    if (!s_started) {
        s_started = true;
        s_start = QDateTime::fromString(TEST_ENV("REBREEZE_BACKUP_NOW"), Qt::ISODate);
        if (!s_start.isValid()) s_start = QDateTime(QDate(2026, 12, 7), QTime(9, 0));
    }
    return s_start.addSecs(s_offset);
}

void setNow(const QDateTime &t)
{
    now();
    s_offset = s_start.secsTo(t);
}

void advance(qint64 seconds)
{
    now();
    s_offset += seconds;
}

static QString made(QStandardPaths::StandardLocation where)
{
    const QString dir = QStandardPaths::writableLocation(where) + u"/rebreeze-backup"_s;
    QDir().mkpath(dir);
    return dir;
}

QString stateDir()
{
    return made(QStandardPaths::GenericStateLocation);
}

QString cacheDir()
{
    return made(QStandardPaths::GenericCacheLocation);
}

QString prettyPath(const QString &path)
{
    const QString home = QDir::homePath();
    if (path == home) return u"~"_s;
    if (path.startsWith(home + u'/')) return u"~"_s + path.mid(home.size());
    return path;
}

QString expandPath(const QString &path)
{
    QString p = path.trimmed();
    if (p == u"~") return QDir::homePath();
    if (p.startsWith(u"~/"_s)) return QDir::homePath() + p.mid(1);
    if (p.startsWith(u"$HOME/"_s)) return QDir::homePath() + p.mid(5);
    return p;
}

QString findProgram(const QString &name)
{
#ifdef REBREEZE_TEST_HOOKS
    // the tests' stand-ins (REBREEZE_BACKUP_RESTIC, …): a test build only
    const QByteArray var = "REBREEZE_BACKUP_" + name.toUpper().replace(u'-', u'_').toLatin1();
    const QString over = qEnvironmentVariable(var.constData());
    if (!over.isEmpty()) return over;
#endif
    // ~/.local/bin is often not in a systemd user unit's PATH
    QString found = QStandardPaths::findExecutable(name);
    if (found.isEmpty()) found = QStandardPaths::findExecutable(name, {QDir::homePath() + u"/.local/bin"_s, QDir::homePath() + u"/bin"_s});
    return found;
}

QString hostName()
{
    const QString test = TEST_ENV("REBREEZE_BACKUP_HOST");
    if (!test.isEmpty()) return test;
    return QSysInfo::machineHostName();
}
}
