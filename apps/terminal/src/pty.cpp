/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "pty.h"
#include "shell.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcessEnvironment>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>

#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <pty.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

Pty::Pty(QObject *parent)
    : QObject(parent)
{
}

Pty::~Pty()
{
    if (m_fd >= 0) ::close(m_fd);
    if (m_pid > 0) {
        // the shell and what runs in it get a hang-up, like when a terminal
        // window is closed; whatever ignores it is ended a moment later
        const pid_t pid = m_pid;
        ::kill(-pid, SIGHUP);
        ::kill(pid, SIGHUP);
        int status;
        if (::waitpid(pid, &status, WNOHANG) == 0) {
            QTimer::singleShot(2000, QCoreApplication::instance(), [pid] {
                int s;
                if (::waitpid(pid, &s, WNOHANG) == 0) {
                    ::kill(-pid, SIGKILL);
                    ::kill(pid, SIGKILL);
                    ::waitpid(pid, &s, 0);
                }
            });
        }
    }
}

bool Pty::start(const QString &program, const QStringList &args, const QString &folder, int columns, int rows)
{
    if (m_pid > 0) return false;
    const QString path = program.contains(u'/') ? program : QStandardPaths::findExecutable(program);
    if (path.isEmpty() || !QFileInfo(path).isExecutable()) return false;

    // everything the child needs is prepared before fork(): after it only
    // calls that are safe in a forked child of a threaded program
    QList<QByteArray> argStore{QFile::encodeName(QFileInfo(path).fileName())};
    for (const QString &a : args) argStore << a.toLocal8Bit();
    std::vector<char *> argv;
    for (QByteArray &a : argStore) argv.push_back(a.data());
    argv.push_back(nullptr);

    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    for (const QString &name : {u"COLUMNS"_s, u"LINES"_s, u"TERMCAP"_s, u"DESKTOP_STARTUP_ID"_s, u"XDG_ACTIVATION_TOKEN"_s}) env.remove(name);
    // the test switches of this program do not belong in a user's shell
    for (const QString &name : env.keys()) {
        if (name.startsWith(u"REBREEZE_"_s)) env.remove(name);
    }
    // the shell that is started, not the one the program itself was started from
    if (Shell::isShell(path)) env.insert(u"SHELL"_s, path);
    env.insert(u"TERM"_s, u"xterm-256color"_s);
    env.insert(u"COLORTERM"_s, u"truecolor"_s);
    env.insert(u"TERM_PROGRAM"_s, u"rebreeze-terminal"_s);
    QList<QByteArray> envStore;
    for (const QString &e : env.toStringList()) envStore << e.toLocal8Bit();
    std::vector<char *> envp;
    for (QByteArray &e : envStore) envp.push_back(e.data());
    envp.push_back(nullptr);

    const QByteArray exe = QFile::encodeName(path);
    const QByteArray dir = QFile::encodeName(folder.isEmpty() || !QFileInfo(folder).isDir() ? QDir::homePath() : folder);

    struct winsize ws {};
    ws.ws_col = static_cast<unsigned short>(columns);
    ws.ws_row = static_cast<unsigned short>(rows);
    int fd = -1;
    const pid_t pid = ::forkpty(&fd, nullptr, nullptr, &ws);
    if (pid < 0) return false;
    if (pid == 0) {
        // the child: plain signals, no inherited files, then the program
        sigset_t all;
        sigemptyset(&all);
        sigprocmask(SIG_SETMASK, &all, nullptr);
        for (int s : {SIGPIPE, SIGINT, SIGQUIT, SIGTERM, SIGCHLD, SIGHUP, SIGTSTP, SIGTTIN, SIGTTOU}) signal(s, SIG_DFL);
        ::close_range(3, ~0U, 0);
        if (::chdir(dir.constData()) != 0) {
            [[maybe_unused]] int r = ::chdir("/");
        }
        ::execve(exe.constData(), argv.data(), envp.data());
        _exit(127);
    }

    m_pid = pid;
    m_fd = fd;
    ::fcntl(m_fd, F_SETFL, ::fcntl(m_fd, F_GETFL) | O_NONBLOCK);
    ::fcntl(m_fd, F_SETFD, FD_CLOEXEC);
    m_read = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
    connect(m_read, &QSocketNotifier::activated, this, &Pty::readSome);
    m_write = new QSocketNotifier(m_fd, QSocketNotifier::Write, this);
    m_write->setEnabled(false);
    connect(m_write, &QSocketNotifier::activated, this, &Pty::flush);
    return true;
}

void Pty::readSome()
{
    char buf[65536];
    QByteArray data;
    // a few reads at once, so a flood of output is drawn in larger steps
    for (int i = 0; i < 16; ++i) {
        const ssize_t n = ::read(m_fd, buf, sizeof buf);
        if (n > 0) {
            data.append(buf, n);
            continue;
        }
        if (n < 0 && (errno == EAGAIN || errno == EINTR)) break;
        // EIO or end: the program has ended (or closed the terminal)
        if (!data.isEmpty()) Q_EMIT received(data);
        data.clear();
        m_read->setEnabled(false);
        m_write->setEnabled(false);
        reap();
        return;
    }
    if (!data.isEmpty()) Q_EMIT received(data);
}

void Pty::write(const QByteArray &data)
{
    if (m_fd < 0 || m_pid <= 0) return;
    m_pending += data;
    flush();
}

void Pty::flush()
{
    while (!m_pending.isEmpty()) {
        const ssize_t n = ::write(m_fd, m_pending.constData(), size_t(m_pending.size()));
        if (n > 0) {
            m_pending.remove(0, n);
            continue;
        }
        if (n < 0 && errno == EINTR) continue;
        break;
    }
    m_write->setEnabled(!m_pending.isEmpty());
}

void Pty::resize(int columns, int rows)
{
    if (m_fd < 0) return;
    struct winsize ws {};
    ws.ws_col = static_cast<unsigned short>(columns);
    ws.ws_row = static_cast<unsigned short>(rows);
    ::ioctl(m_fd, TIOCSWINSZ, &ws);
}

void Pty::reap()
{
    if (m_pid <= 0) return;
    int status = 0;
    const pid_t r = ::waitpid(m_pid, &status, WNOHANG);
    if (r == 0) {
        // closed the terminal but still running: ask again shortly
        if (!m_reaper) {
            m_reaper = new QTimer(this);
            m_reaper->setInterval(100);
            connect(m_reaper, &QTimer::timeout, this, &Pty::reap);
        }
        m_reaper->start();
        return;
    }
    if (m_reaper) m_reaper->stop();
    m_pid = 0;
    int code = 0;
    if (r > 0) {
        if (WIFEXITED(status)) code = WEXITSTATUS(status);
        else if (WIFSIGNALED(status)) code = 128 + WTERMSIG(status);
    }
    Q_EMIT finished(code);
}

int Pty::foregroundPid() const
{
    if (m_fd < 0) return 0;
    const pid_t pg = ::tcgetpgrp(m_fd);
    return pg > 0 ? int(pg) : m_pid;
}

QString Pty::processName(int pid)
{
    if (pid <= 0) return {};
    QFile f(u"/proc/%1/comm"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromLocal8Bit(f.readAll()).trimmed();
}

QString Pty::processFolder(int pid)
{
    if (pid <= 0) return {};
    return QFileInfo(u"/proc/%1/cwd"_s.arg(pid)).symLinkTarget();
}
