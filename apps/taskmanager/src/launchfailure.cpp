/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "launchfailure.h"

#include "async.h"

#include <KLocalizedString>

#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace LaunchFailure
{
namespace
{
constexpr int kExited = 1; // CLD_EXITED
// systemd's own exit statuses (systemd.exec(5), "Process Exit Codes")
constexpr int kChdir = 200;
constexpr int kExec = 203;

// "\x2d" → "-" (systemd-escape)
QString unescapeUnit(const QString &s)
{
    QByteArray out;
    const QByteArray in = s.toUtf8();
    for (qsizetype i = 0; i < in.size(); ++i) {
        if (in.at(i) == '\\' && i + 3 < in.size() && in.at(i + 1) == 'x') {
            bool ok = false;
            const int c = in.mid(i + 2, 2).toInt(&ok, 16);
            if (ok) {
                out += char(c);
                i += 3;
                continue;
            }
        }
        out += in.at(i);
    }
    return QString::fromUtf8(out);
}
}

Reason classify(const Exit &exit)
{
    if (exit.result.isEmpty() || exit.result == u"success"_s) return Reason::None;
    // crashes: DrKonqi shows those
    if (exit.result == u"signal"_s || exit.result == u"core-dump"_s || exit.result == u"watchdog"_s) return Reason::None;
    if (exit.code != 0 && exit.code != kExited) return Reason::None; // killed or dumped
    // an app that ran for a while and then failed was started fine
    if (exit.startUs != 0 && exit.exitUs > exit.startUs && exit.exitUs - exit.startUs > kStartWindowUs) return Reason::None;

    if (exit.code == kExited) {
        switch (exit.status) {
        case 0:
            break; // the main program was fine, something around it failed
        case kExec:
        case 127:
            return Reason::NotFound;
        case 126:
            return Reason::NotExecutable;
        case kChdir:
            return Reason::NoWorkingFolder;
        default:
            // 200…242: systemd could not prepare the process
            if (exit.status >= 200 && exit.status < 256 && exit.status != 255) return Reason::SystemError;
            return Reason::QuitRightAway;
        }
    }
    if (exit.result == u"exec"_s || exit.result == u"resources"_s) return Reason::SystemError;
    if (exit.result == u"exit-code"_s && exit.code == 0) return Reason::SystemError;
    return Reason::None; // timeout, start-limit-hit, oom-kill, …
}

QString unitFromPath(const QString &path)
{
    const QString prefix = u"/org/freedesktop/systemd1/unit/"_s;
    if (!path.startsWith(prefix)) return {};
    // sd_bus_path_encode: every byte outside [A-Za-z0-9] is _xx
    const QByteArray in = path.mid(prefix.size()).toLatin1();
    QByteArray out;
    for (qsizetype i = 0; i < in.size(); ++i) {
        if (in.at(i) == '_' && i + 2 < in.size()) {
            bool ok = false;
            const int c = in.mid(i + 1, 2).toInt(&ok, 16);
            if (ok) {
                out += char(c);
                i += 2;
                continue;
            }
        }
        out += in.at(i);
    }
    return QString::fromUtf8(out);
}

QString desktopIdFromUnit(const QString &unit)
{
    // app[-<launcher>]-<id>@<random>.service, KIO leaves out the launcher
    if (!unit.startsWith(u"app-"_s) || !unit.endsWith(u".service"_s)) return {};
    const QString name = unit.mid(4, unit.size() - 4 - 8);
    const qsizetype at = name.lastIndexOf(u'@');
    if (at <= 0) return {}; // KIO always adds an instance
    if (name.mid(at + 1) == u"autostart"_s) return {}; // not started by the user
    QString id = unescapeUnit(name.left(at));
    // flatpak apps: app-flatpak-<id>@…
    if (id.startsWith(u"flatpak-"_s)) id = id.mid(8);
    return id;
}

QString message(Reason reason, int status)
{
    switch (reason) {
    case Reason::None:
        return {};
    case Reason::NotFound:
        return i18n("The program was not found or could not be run.");
    case Reason::NotExecutable:
        return i18n("The program file is not executable.");
    case Reason::NoWorkingFolder:
        return i18n("The folder it should start in does not exist.");
    case Reason::QuitRightAway:
        return i18n("It quit right after starting (error code %1).", status);
    case Reason::SystemError:
        return i18n("The system could not start it (error code %1).", status);
    }
    return {};
}

Hint hintFromJournal(const QString &journal)
{
    // bwrap: Can't find source path /run/user/1000/doc/by-app/com.spotify.Client: No such file or directory
    // (or "Transport endpoint is not connected" when the portal died)
    static const QRegularExpression portal(u"bwrap: .*/run/user/\\d+/doc\\b"_s);
    if (portal.match(journal).hasMatch()) return Hint::DocumentPortal;
    return Hint::None;
}

QString hintMessage(Hint hint)
{
    switch (hint) {
    case Hint::None:
        return {};
    case Hint::DocumentPortal:
        return i18n("The document portal for Flatpak apps is not working. Restarting it usually helps.");
    }
    return {};
}

QStringList journalArgs(const QString &unit, const Exit &exit)
{
    QStringList args{u"--user"_s, u"--no-pager"_s, u"--quiet"_s, u"--unit"_s, unit};
    QString id = desktopIdFromUnit(unit);
    if (!id.isEmpty()) {
        id.replace(u'-', u"\\x2d"_s);
        args << u"--unit"_s << u"app-flatpak-%1-*.scope"_s.arg(id);
    }
    if (exit.startRealUs != 0) {
        const quint64 start = exit.startRealUs / 1'000'000;
        const quint64 end = std::max(exit.exitRealUs, exit.startRealUs) / 1'000'000;
        args << u"--since"_s << u"@%1"_s.arg(start - 1) << u"--until"_s << u"@%1"_s.arg(end + 3);
    } else {
        args << u"--lines"_s << u"20"_s;
    }
    return args;
}

void loadJournal(QObject *context, const QString &unit, const Exit &exit, std::function<void(const QString &)> done, int timeoutMs)
{
    Async::run(
        context, u"journalctl"_s, journalArgs(unit, exit),
        [done = std::move(done)](const Async::ProcessResult &r) {
            // as before: what it wrote counts, also after a time-out
            done(QString::fromLocal8Bit(r.out).trimmed());
        },
        timeoutMs);
}
}
