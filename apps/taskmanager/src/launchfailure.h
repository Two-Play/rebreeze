/*
    Why an app from the start menu did not start, from what systemd knows
    about its unit. Plasma starts apps as transient user services
    (app-<desktop id>@<random>.service); systemd accepts the job at once,
    so a missing program or an app that quits right away only ends up in
    the journal. These helpers turn the unit's end state into a reason
    that can be shown to the user. The pure functions touch neither systemd
    nor the session, so they can be tested; loadJournal() only starts
    journalctl (through Async).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

#include <functional>

namespace LaunchFailure
{
// the unit's end, as org.freedesktop.systemd1.Service reports it
struct Exit {
    QString result; // Result: success, exit-code, signal, core-dump, exec, resources, …
    int code = 0; // ExecMainCode: 1 exited, 2 killed, 3 dumped (siginfo CLD_*)
    int status = 0; // ExecMainStatus: exit status or signal number
    quint64 startUs = 0; // ExecMainStartTimestampMonotonic
    quint64 exitUs = 0; // ExecMainExitTimestampMonotonic
    quint64 startRealUs = 0; // ExecMainStartTimestamp (wall clock, for the journal)
    quint64 exitRealUs = 0; // ExecMainExitTimestamp
};

enum class Reason {
    None, // not a failed start (ran fine, crashed – DrKonqi's job – or ran long)
    NotFound, // program missing (203/EXEC, 127)
    NotExecutable, // 126
    NoWorkingFolder, // 200/CHDIR: the Path= of the .desktop file is missing
    QuitRightAway, // any other exit status shortly after the start
    SystemError, // systemd could not set up the process (other 2xx, resources)
};

// only failures this soon after the start count as "could not be started"
constexpr quint64 kStartWindowUs = 5'000'000;

Reason classify(const Exit &exit);

// unit name from its D-Bus object path:
// /org/freedesktop/systemd1/unit/app_2dfoo_40x_2eservice → app-foo@x.service
QString unitFromPath(const QString &path);

// desktop id of an app unit started from the menu, or "" when it is no such
// unit: app-org.kde.dolphin@<random>.service → org.kde.dolphin.
// Autostart entries (…@autostart.service) and scopes are left out.
QString desktopIdFromUnit(const QString &unit);

// "The program was not found." etc. (i18n)
QString message(Reason reason, int status);

// a known cause in the journal lines of the start, with a fix
enum class Hint {
    None,
    // Flatpak: the document portal (/run/user/<uid>/doc) is gone or stuck,
    // bwrap cannot set up the sandbox. Restarting xdg-document-portal helps.
    DocumentPortal,
};
Hint hintFromJournal(const QString &journal);
QString hintMessage(Hint hint);

// journalctl arguments for the lines of this start: the unit itself and,
// for Flatpak apps, the sandbox scope flatpak moves itself into
// (app-flatpak-<id>-<n>.scope), where the bwrap errors end up
QStringList journalArgs(const QString &unit, const Exit &exit);

// reads those lines with journalctl without blocking: done() gets the text
// (trimmed, "" when there is none or journalctl failed) in the caller's
// thread, unless the context object is gone by then. The program is
// stopped after timeoutMs.
void loadJournal(QObject *context, const QString &unit, const Exit &exit, std::function<void(const QString &)> done, int timeoutMs = 5000);
}
