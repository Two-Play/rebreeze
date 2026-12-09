/*
    A program (the shell) running on a pseudo terminal: forkpty() from the
    C library, so no extra package is needed. Reads and writes without
    blocking, tells the program the window size, and reports when it ends.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QObject>
#include <QStringList>

class QSocketNotifier;
class QTimer;

class Pty : public QObject
{
    Q_OBJECT
public:
    explicit Pty(QObject *parent = nullptr);
    ~Pty() override;

    // starts program (a full path or a name in PATH) with args in folder;
    // false when it cannot be found
    bool start(const QString &program, const QStringList &args, const QString &folder, int columns, int rows);
    void write(const QByteArray &data);
    void resize(int columns, int rows);
    bool running() const { return m_pid > 0; }
    int pid() const { return m_pid; }
    // the program in the foreground now (vim, ssh, …), or the shell itself
    int foregroundPid() const;
    // the name of a process (/proc/<pid>/comm)
    static QString processName(int pid);
    // its working folder
    static QString processFolder(int pid);

Q_SIGNALS:
    void received(const QByteArray &data);
    void finished(int exitCode);

private:
    void readSome();
    void flush();
    void reap();

    int m_fd = -1;
    int m_pid = 0;
    QSocketNotifier *m_read = nullptr;
    QSocketNotifier *m_write = nullptr;
    QByteArray m_pending;
    QTimer *m_reaper = nullptr;
};
