/*
    One authentication request of polkitd (BeginAuthentication), as the
    dialog sees it: what is asked for, who can authenticate, and the state
    of the conversation with PAM (prompt, busy, error).

    The dialog calls authenticate() with the password; on a wrong one the
    request says failed() and starts a new attempt by itself, until the
    user gives up (cancel()) or polkitd withdraws the request.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QVariantList>
#include <QVariantMap>

#include <functional>

class AuthSession;

struct Identity
{
    QString userName;
    QString displayName;
    // a picture file or a theme icon's name
    QString icon;
    uint uid = 0;
};

class Request : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString actionId MEMBER m_actionId CONSTANT)
    Q_PROPERTY(QString message MEMBER m_message CONSTANT)
    Q_PROPERTY(QString iconName MEMBER m_iconName CONSTANT)
    Q_PROPERTY(QString vendor MEMBER m_vendor CONSTANT)
    Q_PROPERTY(QString description MEMBER m_description CONSTANT)
    // the program that asks (pkexec's program, or the caller's command)
    Q_PROPERTY(QString program MEMBER m_program CONSTANT)
    // what pkexec was asked to run ("" for other actions)
    Q_PROPERTY(QString commandLine READ commandLine CONSTANT)
    // further details of the mechanism: [{ key, value }]
    Q_PROPERTY(QVariantList details READ details CONSTANT)
    // [{ name, userName, displayName, icon }]
    Q_PROPERTY(QVariantList identities READ identities CONSTANT)
    Q_PROPERTY(int identity READ identity WRITE setIdentity NOTIFY identityChanged)
    // the open question of PAM ("Password: "), empty while none is open
    Q_PROPERTY(QString prompt READ prompt NOTIFY stateChanged)
    Q_PROPERTY(bool echo READ echo NOTIFY stateChanged)
    // waiting for the answer of PAM
    Q_PROPERTY(bool busy READ busy NOTIFY stateChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
    Q_PROPERTY(QString info READ info NOTIFY stateChanged)
    // "", "success", "cancelled"
    Q_PROPERTY(QString result READ result NOTIFY finished)

public:
    using SessionFactory = std::function<AuthSession *(QObject *parent)>;

    Request(const QString &cookie, const QString &actionId, const QString &message, const QString &iconName, const QVariantMap &details,
            const QList<Identity> &identities, SessionFactory factory, QObject *parent = nullptr);
    ~Request() override;

    void setAction(const QString &description, const QString &vendor, const QString &vendorUrl, const QString &icon);
    void setProgram(const QString &program) { m_program = program; }

    QString cookie() const { return m_cookie; }
    QVariantList details() const;
    QString commandLine() const;
    QVariantList identities() const;
    int identity() const { return m_identity; }
    void setIdentity(int index);
    QString prompt() const { return m_prompt; }
    bool echo() const { return m_echo; }
    bool busy() const { return m_busy; }
    QString error() const { return m_error; }
    QString info() const { return m_info; }
    QString result() const { return m_result; }

    // starts the first attempt (when the dialog shows)
    Q_INVOKABLE void begin();
    Q_INVOKABLE void authenticate(const QString &answer);
    Q_INVOKABLE void cancel();
    // polkitd withdrew it (CancelAuthentication)
    void withdraw();

Q_SIGNALS:
    void identityChanged();
    void stateChanged();
    // a wrong password: the dialog clears and shakes the field
    void failed();
    void finished();

private:
    void startSession();
    void stopSession();
    void finish(const QString &result);

    QString m_cookie;
    QString m_actionId;
    QString m_message;
    QString m_iconName;
    QString m_vendor;
    QString m_vendorUrl;
    QString m_description;
    QString m_program;
    QVariantMap m_details;
    QList<Identity> m_identities;
    int m_identity = 0;
    SessionFactory m_factory;
    QPointer<AuthSession> m_session;
    QString m_prompt;
    bool m_echo = false;
    bool m_busy = false;
    // an answer was given in this attempt (else a failure is no wrong password)
    bool m_answered = false;
    // an answer given while no attempt was running: for its first prompt
    QString m_pending;
    QString m_error;
    QString m_info;
    QString m_result;
};
