/*
    The two things of the push notification page that need the network:
    the self test of the KDE module (register with the push service as an
    app, send a message to ourselves through the push server and wait for
    it) and the Nextcloud sign-in for NextPush (login flow v2: the browser
    asks for the sign-in, an app password comes back).

    The app does not link Qt Network, so HTTP goes through curl; the push
    service is spoken to over D-Bus with the UnifiedPush interface.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QTimer>

class QProcess;

class PrivPush : public QObject
{
    Q_OBJECT
    // 0 idle, 1 registering, 2 sending, 3 waiting for it, 4 worked, 5 failed
    Q_PROPERTY(int testState READ testState NOTIFY testChanged)
    Q_PROPERTY(QString testError READ testError NOTIFY testChanged)
    // a Nextcloud sign-in is waiting for the browser
    Q_PROPERTY(bool signingIn READ signingIn NOTIFY signInChanged)
    Q_PROPERTY(QString signInError READ signInError NOTIFY signInChanged)
public:
    explicit PrivPush(QObject *parent = nullptr);
    ~PrivPush() override;

    int testState() const { return m_state; }
    QString testError() const { return m_error; }
    bool signingIn() const { return m_signingIn; }
    QString signInError() const { return m_signInError; }

    Q_INVOKABLE void startTest();
    Q_INVOKABLE void nextcloudSignIn(const QString &serverUrl);
    Q_INVOKABLE void cancelSignIn();

    // called by the push service (org.unifiedpush.Connector1)
    void onNewEndpoint(const QString &token, const QString &endpoint);
    void onMessage(const QString &token, const QByteArray &message);
    void onUnregistered(const QString &token);

Q_SIGNALS:
    void testChanged();
    void signInChanged();
    void nextcloudAuthenticated(const QString &loginName, const QString &appPassword);

private:
    void setState(int state, const QString &error = {});
    void finishTest();
    void poll();

    int m_state = 0;
    QString m_error;
    QString m_token;
    QString m_payload;
    bool m_exported = false;
    QTimer m_timeout;

    bool m_signingIn = false;
    QString m_signInError;
    QString m_pollEndpoint;
    QString m_pollToken;
    QTimer m_pollTimer;
    int m_polls = 0;
    QProcess *m_pollProcess = nullptr;
};
