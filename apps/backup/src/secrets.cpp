// SPDX-License-Identifier: GPL-2.0-or-later
#include "secrets.h"
#include "common.h"
#include "testhooks.h"

#include <QProcess>

using namespace Qt::StringLiterals;

namespace Secrets
{
static QString tool()
{
    // the tests: only their fake store, never the user's password store
    if (Backup::testMode()) return TEST_ENV("REBREEZE_BACKUP_SECRET_TOOL");
    return Backup::findProgram(u"secret-tool"_s);
}

static QStringList attributes(const QString &id)
{
    return {u"service"_s, u"rebreeze-backup"_s, u"repository"_s, id};
}

bool available()
{
    return !tool().isEmpty();
}

bool store(const QString &id, const QString &password, QString *error)
{
    if (!available()) {
        if (error) *error = u"secret-tool is not installed"_s;
        return false;
    }
    QProcess p;
    p.start(tool(), QStringList{u"store"_s, u"--label=ReBreeze backup"_s} + attributes(id));
    if (!p.waitForStarted(5000)) return false;
    p.write(password.toUtf8());
    p.closeWriteChannel();
    // the password store may ask to be unlocked first
    p.waitForFinished(120000);
    const bool ok = p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0;
    if (!ok && error) *error = QString::fromUtf8(p.readAllStandardError()).trimmed();
    return ok;
}

bool has(const QString &id)
{
    if (!available() || id.isEmpty()) return false;
    QProcess p;
    p.start(tool(), QStringList{u"lookup"_s} + attributes(id));
    p.waitForFinished(120000);
    return p.exitCode() == 0 && !p.readAllStandardOutput().isEmpty();
}

bool clear(const QString &id)
{
    if (!available()) return false;
    QProcess p;
    p.start(tool(), QStringList{u"clear"_s} + attributes(id));
    p.waitForFinished(30000);
    return p.exitCode() == 0;
}

QString lookupCommand(const QString &id)
{
    // restic splits this like a shell; the id has no spaces
    QString t = tool();
    if (t.contains(u' ')) t = u'"' + t + u'"';
    return t + u" lookup service rebreeze-backup repository "_s + id;
}
}
