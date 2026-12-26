/*
    The storage tool's ground floor: where things are, how other programs
    are run, how something runs with administrator rights, and how files
    are measured and removed without ever leaving the place they belong to.

    Tests (only in a test build, cmake -DREBREEZE_TEST_HOOKS=ON, see
    testhooks.h; an installed program ignores all of these)
    -----
    REBREEZE_STORAGE_TEST=1        test mode: programs are only found in
                                   REBREEZE_STORAGE_FAKEBIN (fakes that only
                                   write down what would be run), never
                                   anywhere else on PATH
    REBREEZE_STORAGE_ROOT=dir      system files (/proc, /var/cache, /var/log,
                                   /var/lib) are read below this folder
    REBREEZE_STORAGE_ELEVATE=prog  instead of pkexec (in test mode it must
                                   lie in the fake folder as well)

    Outside test mode, what runs as root (pkexec and the program it runs)
    comes from the system's folders only (/usr/bin, /usr/sbin, /bin,
    /sbin), never through PATH.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>
#include <QStringList>

namespace Paths
{
bool testMode();
// a system path ("/var/cache/libdnf5") as it is read: below the test root
QString sys(const QString &path);
QString home();
QString cache();       // ~/.cache
QString data();        // ~/.local/share
QString config();      // ~/.config
QString trash();       // ~/.local/share/Trash
QString downloads();
QString documents();
QString pictures();
QString videos();
QString music();
}

namespace Run
{
struct Result {
    bool started = false;
    int code = -1;
    QString out;
    QString err;
    bool ok() const { return started && code == 0; }
};
// the full path of a program; empty if it is not there (in test mode only
// the fake folder counts)
QString find(const QString &program);
// runs it and waits (worker threads only); input goes to its stdin
Result exec(const QString &program, const QStringList &arguments, int timeoutMs = 60000, const QByteArray &input = {});
}

namespace Elevate
{
enum class Status { Ok, Cancelled, NotAuthorized, Failed, CannotStart, Missing, Blocked };
struct Result {
    Status status = Status::Failed;
    QString output;
    QString command;    // what ran, for the log and the tests
    bool ok() const { return status == Status::Ok; }
};
// runs the program with administrator rights: pkexec (polkit asks for the
// password), the program with its full path. Waits (worker threads only).
Result run(const QString &program, const QStringList &arguments, int timeoutMs = 30 * 60000);
// a sentence for the user about a failed result ("%1": what was done)
QString describe(const Result &result, const QString &what);
}

namespace Fs
{
struct Usage {
    qint64 bytes = 0;      // space on the disk (blocks), hard links once
    qint64 files = 0;
    qint64 newest = 0;     // newest change in it, seconds since 1970
};
// the space a file or folder takes; never follows symbolic links, never
// goes into another mounted file system
Usage usage(const QString &path);

// the mount points of the system (from /proc/self/mounts)
QStringList mountPoints();
bool isMountPoint(const QString &path);

// whether path lies inside root (both made absolute and clean; the folder
// path lives in, with its links resolved, must lie inside root as well)
bool isInside(const QString &path, const QString &root);

struct Removed {
    bool ok = true;
    qint64 bytes = 0;
    qint64 files = 0;
    QString error;
};
// removes a file or folder that lies inside root (never root itself):
// symbolic links are removed, never followed; nothing on another mounted
// file system is touched (such a folder stays, and ok is false)
Removed removeTree(const QString &path, const QString &root);
// moves it to the Trash (recoverable)
Removed moveToTrash(const QString &path, const QString &root);

// "1.5G", "512M", "1.2 GB", "123 kB": bytes (journalctl, flatpak, docker)
qint64 parseSize(const QString &text);
}
