/*
    One attempt to authenticate a user for a polkit request.

    HelperSession talks to polkit's own helper, which runs PAM as root and,
    on success, tells polkitd itself (AuthenticationAgentResponse2). Two
    ways to reach it, as libpolkit-agent-1 does (polkit 126 and later):

      socket   /run/polkit/agent-helper.socket exists (systemd socket
               polkit-agent-helper.socket): connect, write the user name
               and the cookie, one line each; the helper is started by
               systemd for this connection (--socket-activated)
      setuid   otherwise /usr/lib/polkit-1/polkit-agent-helper-1 <user>
               (setuid root), the cookie on its standard input

    Both then speak the same line protocol: the helper writes

      PAM_PROMPT_ECHO_OFF <prompt>   a secret is asked for (password)
      PAM_PROMPT_ECHO_ON  <prompt>   a visible answer is asked for
      PAM_ERROR_MSG <text>           an error to show
      PAM_TEXT_INFO <text>           a hint to show (fingerprint reader …)
      SUCCESS / FAILURE              the end

    (texts escaped like g_strescape), and gets the answer to a prompt as
    one line.

    FakeSession stands in for it in the tests (REBREEZE_POLKIT_TEST, test build only): no
    helper, no polkitd; "test-password" is the right password.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QObject>
#include <QPointer>
#include <QString>

class QIODevice;
class QLocalSocket;
class QProcess;
class QTimer;

class AuthSession : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    // starts the conversation for this user and the cookie of polkitd
    virtual void start(const QString &user, const QString &cookie) = 0;
    // the answer to the last prompt
    virtual void respond(const QString &answer) = 0;
    // stops it (no more signals afterwards)
    virtual void cancel() = 0;

Q_SIGNALS:
    void prompt(const QString &text, bool echo);
    void errorMessage(const QString &text);
    void infoMessage(const QString &text);
    // the end: success, or failure (wrong password, helper not found …)
    void completed(bool success);
};

class HelperSession : public AuthSession
{
    Q_OBJECT
public:
    using AuthSession::AuthSession;
    ~HelperSession() override;
    void start(const QString &user, const QString &cookie) override;
    void respond(const QString &answer) override;
    void cancel() override;

    // where polkit's helper is on this system ("" if nowhere)
    static QString helperPath();
    static QString socketPath();
    // undoes g_strescape (\n, \t, \\, \", octal \ooo)
    static QString unescape(const QByteArray &text);

private:
    void readLines();
    void handleLine(const QByteArray &line);
    void finish(bool success);
    void write(const QByteArray &data);

    QPointer<QProcess> m_process;
    QPointer<QLocalSocket> m_socket;
    QIODevice *m_device = nullptr;
    QByteArray m_buffer;
    bool m_done = false;
};

#ifdef REBREEZE_TEST_HOOKS
class FakeSession : public AuthSession
{
    Q_OBJECT
public:
    explicit FakeSession(QObject *parent = nullptr);
    void start(const QString &user, const QString &cookie) override;
    void respond(const QString &answer) override;
    void cancel() override;

    static inline const QString password = QStringLiteral("test-password");

private:
    QTimer *m_check;
    QString m_answer;
    bool m_cancelled = false;
};
#endif
