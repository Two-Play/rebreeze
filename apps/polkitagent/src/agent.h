/*
    The polkit authentication agent of the session.

    Registers itself with polkitd on the system bus
    (org.freedesktop.PolicyKit1.Authority.RegisterAuthenticationAgent, for
    the login session XDG_SESSION_ID) and serves
    org.freedesktop.PolicyKit1.AuthenticationAgent at /org/kde/rebreeze/PolkitAgent:

      BeginAuthentication(action_id, message, icon_name, details, cookie,
                          identities)   shows the dialog; answered when the
                                        user authenticated (empty reply) or
                                        gave up (error ...Error.Cancelled)
      CancelAuthentication(cookie)      polkitd withdraws a request

    The password itself goes to polkit's helper (session.h), which reports
    success to polkitd on its own.

    Requests are shown one after another, each in its own dialog window
    (qml/AuthDialog.qml). In the tests (TestAgent) the same dialogs are
    fed with made-up requests and FakeSession, without any system bus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "request.h"

#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QHash>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QQuickWindow>

class QQmlEngine;

class Agent : public QObject
{
    Q_OBJECT
    // the dialog on screen (tests)
    Q_PROPERTY(QQuickWindow *window READ window NOTIFY windowChanged)

public:
    explicit Agent(QQmlEngine *engine, QObject *parent = nullptr);
    ~Agent() override;

    // with polkitd for the session; false (and a message) if that failed
    bool registerWithPolkit();
    // registers now; if that fails (polkitd not up yet at the login) tries
    // again after a growing pause (2 s, 4 s … at most 30 s) until it works
    void registerWhenPossible();
    // tests: how often registration was tried, and the first pause
    int registerAttempts() const { return m_attempts; }
    void setRetryStart(int ms) { m_retryStart = ms; }
    bool isRegistered() const { return m_registered; }
    void unregisterFromPolkit();
    // registers again whenever polkitd (re)starts: it forgets its agents then
    void watchPolkit();

    // shows the request (after the ones before it); done is called once
    // with its result ("success" or "cancelled")
    void enqueue(Request *request, std::function<void(Request *)> done);
    // polkitd withdrew the request with this cookie
    void cancel(const QString &cookie);
    // keep finished requests (tests read their result)
    void setKeepFinished(bool keep) { m_keepFinished = keep; }

    QQuickWindow *window() const { return m_window; }

    // who may authenticate: users, and the members of groups; the user
    // of this session is chosen first
    static QList<Identity> identitiesFor(const QList<QPair<QString, QVariantMap>> &polkitIdentities, int *preferred);
    static Identity userIdentity(uint uid);

Q_SIGNALS:
    void windowChanged();

private:
    struct Pending {
        QPointer<Request> request;
        std::function<void(Request *)> done;
    };
    void showNext();

    QQmlEngine *m_engine;
    QList<Pending> m_queue;
    Pending m_current;
    QPointer<QQuickWindow> m_window;
    class PolkitObject *m_object = nullptr;
    bool m_registered = false;
    int m_attempts = 0;
    int m_retryStart = 2000;
    bool m_retrying = false;
    // what the agent was registered for (to unregister it again)
    QString m_subjectKind;
    QVariantMap m_subjectDetails;
    bool m_keepFinished = false;
};

// org.freedesktop.PolicyKit1.AuthenticationAgent on the system bus
class PolkitObject : public QDBusVirtualObject
{
    Q_OBJECT
public:
    explicit PolkitObject(Agent *agent);
    QString introspect(const QString &path) const override;
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override;

private:
    void begin(const QDBusMessage &message, const QDBusConnection &connection);
    Agent *m_agent;
    // the action's description, vendor and icon, from polkitd
    void describe(Request *request, const QDBusConnection &connection);
};

#ifdef REBREEZE_TEST_HOOKS
// the made-up requests of the tests (REBREEZE_POLKIT_TEST)
class TestAgent : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QQuickWindow *window READ window NOTIFY windowChanged)
    Q_PROPERTY(QString password READ password CONSTANT)
public:
    Q_INVOKABLE int attempts() const { return m_agent->registerAttempts(); }
    // starts the retry loop with the system bus pointing nowhere (it must keep trying)
    Q_INVOKABLE void startRetry(int firstPauseMs);
    explicit TestAgent(Agent *agent, QObject *parent = nullptr);
    QQuickWindow *window() const { return m_agent->window(); }
    QString password() const;

    // { actionId, message, iconName, vendor, program, details: {…},
    //   identities: [{ userName, displayName, icon }], identity }
    Q_INVOKABLE Request *begin(const QVariantMap &request);
    Q_INVOKABLE bool grab(QQuickWindow *window, const QString &path);
    // polkitd withdrawing a request
    Q_INVOKABLE void withdraw(Request *request);

Q_SIGNALS:
    void windowChanged();

private:
    Agent *m_agent;
    int m_count = 0;
};
#endif
