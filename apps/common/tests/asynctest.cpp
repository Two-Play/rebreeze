/*
    Async (async.h): programs, D-Bus calls and worker functions whose
    result comes later. The D-Bus part talks to a private peer-to-peer
    server inside the test (no session or system bus).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "async.h"

#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusServer>
#include <QElapsedTimer>
#include <QPointer>
#include <QProcess>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QThread>
#include <QTimer>

#include <atomic>
#include <memory>
#include <optional>

using namespace Qt::StringLiterals;

namespace
{
const QString kPath = u"/test"_s;
const QString kIface = u"org.rebreeze.AsyncTest"_s;

// the other end of the private bus
class Service : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.rebreeze.AsyncTest")
    Q_PROPERTY(QString name READ name)
public:
    QString name() const { return u"tester"_s; }
public Q_SLOTS:
    QStringList twice(const QString &s) { return {s, s}; }
    void fail() { sendErrorReply(u"org.rebreeze.Error.Broken"_s, u"It broke."_s); }
    // answers after ms, or never (ms < 0)
    QString slow(int ms)
    {
        setDelayedReply(true);
        if (ms >= 0) {
            const QDBusMessage reply = message().createReply(u"late"_s);
            const QDBusConnection bus = connection();
            QTimer::singleShot(ms, this, [bus, reply] { QDBusConnection(bus).send(reply); });
        }
        return {};
    }
};
}

class AsyncTest : public QObject
{
    Q_OBJECT

    QDBusServer *m_server = nullptr;
    Service m_service;
    QDBusConnection m_client{u""_s};

    QDBusMessage message(const QString &method, const QVariantList &args = {})
    {
        QDBusMessage m = QDBusMessage::createMethodCall(QString(), kPath, kIface, method);
        m.setArguments(args);
        return m;
    }

private Q_SLOTS:
    void initTestCase()
    {
        m_server = new QDBusServer(this);
        QVERIFY(m_server->isConnected());
        m_server->setAnonymousAuthenticationAllowed(true);
        connect(m_server, &QDBusServer::newConnection, this, [this](const QDBusConnection &c) {
            // kept, or the connection closes
            m_serverSide = c;
            m_serverSide->registerObject(kPath, &m_service, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllProperties);
        });
        m_client = QDBusConnection::connectToPeer(m_server->address(), u"client"_s);
        QVERIFY(m_client.isConnected());
        QTRY_VERIFY(m_serverSide.has_value());
    }

    // ---- programs ----

    void runSuccess()
    {
        QObject owner;
        std::optional<Async::ProcessResult> got;
        Async::run(&owner, u"sh"_s, {u"-c"_s, u"echo out; echo err >&2"_s}, [&got](const Async::ProcessResult &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(got->ok());
        QCOMPARE(got->exitCode, 0);
        QCOMPARE(got->out, "out\n"_ba);
        QCOMPARE(got->err, "err\n"_ba);
        QVERIFY(!got->timedOut);
    }

    void runDoesNotBlock()
    {
        QObject owner;
        bool done = false;
        QElapsedTimer t;
        t.start();
        Async::run(&owner, u"sleep"_s, {u"0.3"_s}, [&done](const Async::ProcessResult &) { done = true; });
        QVERIFY(t.elapsed() < 200);
        QVERIFY(!done);
        QTRY_VERIFY(done);
    }

    void runWithInput()
    {
        QObject owner;
        std::optional<Async::ProcessResult> got;
        Async::run(&owner, u"cat"_s, {}, [&got](const Async::ProcessResult &r) { got = r; }, 5000, "fed in"_ba);
        QTRY_VERIFY(got.has_value());
        QVERIFY(got->ok());
        QCOMPARE(got->out, "fed in"_ba);
    }

    void runFailure()
    {
        QObject owner;
        std::optional<Async::ProcessResult> got;
        Async::run(&owner, u"sh"_s, {u"-c"_s, u"exit 3"_s}, [&got](const Async::ProcessResult &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(!got->ok());
        QVERIFY(got->started);
        QCOMPARE(got->exitCode, 3);

        got.reset();
        Async::run(&owner, u"/nonexistent/rebreeze-no-such-program"_s, {}, [&got](const Async::ProcessResult &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(!got->started);
        QVERIFY(!got->ok());
        QVERIFY(!got->err.isEmpty());
    }

    void runTimeout()
    {
        QObject owner;
        std::optional<Async::ProcessResult> got;
        QElapsedTimer t;
        t.start();
        Async::run(&owner, u"sleep"_s, {u"10"_s}, [&got](const Async::ProcessResult &r) { got = r; }, 200);
        QTRY_VERIFY(got.has_value());
        QVERIFY(t.elapsed() < 5000);
        QVERIFY(got->timedOut);
        QVERIFY(!got->ok());
        QCOMPARE(got->exitCode, -1);
    }

    void runOwnerGone()
    {
        auto *owner = new QObject;
        bool called = false;
        QPointer<QProcess> p = Async::run(owner, u"sleep"_s, {u"10"_s}, [&called](const Async::ProcessResult &) { called = true; });
        QTRY_COMPARE(p->state(), QProcess::Running);
        delete owner;
        QVERIFY(p.isNull()); // killed and gone with its owner
        QTest::qWait(300);
        QVERIFY(!called);
    }

    // ---- D-Bus ----

    void callSuccess()
    {
        QObject owner;
        std::optional<Async::Reply> got;
        Async::call(&owner, m_client, message(u"twice"_s, {u"a"_s}), [&got](const Async::Reply &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(got->ok);
        QVERIFY(got->error.isEmpty());
        QCOMPARE(got->value<QStringList>(), QStringList({u"a"_s, u"a"_s}));

        got.reset();
        QDBusMessage prop = Async::propertyMessage(QString(), kPath, kIface, u"name"_s);
        Async::call(&owner, m_client, prop, [&got](const Async::Reply &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(got->ok);
        QCOMPARE(got->value<QVariant>(), QVariant(u"tester"_s));
    }

    void callFailure()
    {
        QObject owner;
        std::optional<Async::Reply> got;
        Async::call(&owner, m_client, message(u"fail"_s), [&got](const Async::Reply &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(!got->ok);
        QCOMPARE(got->error, u"It broke."_s);
        QCOMPARE(got->errorName, u"org.rebreeze.Error.Broken"_s);

        got.reset();
        Async::call(&owner, m_client, message(u"noSuchMethod"_s), [&got](const Async::Reply &r) { got = r; });
        QTRY_VERIFY(got.has_value());
        QVERIFY(!got->ok);
        QVERIFY(!got->error.isEmpty());
    }

    void callTimeout()
    {
        QObject owner;
        std::optional<Async::Reply> got;
        QElapsedTimer t;
        t.start();
        Async::call(&owner, m_client, message(u"slow"_s, {-1}), [&got](const Async::Reply &r) { got = r; }, 300);
        QVERIFY(t.elapsed() < 200); // the window is not held up
        QTRY_VERIFY(got.has_value());
        QVERIFY(!got->ok);
        QCOMPARE(got->errorName, u"org.freedesktop.DBus.Error.NoReply"_s);
        QVERIFY(t.elapsed() < 5000);
    }

    void callOwnerGone()
    {
        auto *owner = new QObject;
        bool called = false;
        Async::call(owner, m_client, message(u"slow"_s, {200}), [&called](const Async::Reply &) { called = true; });
        delete owner;
        QTest::qWait(500);
        QVERIFY(!called);
    }

    // ---- worker ----

    void workerResult()
    {
        QObject owner;
        std::optional<int> got;
        QThread *mine = QThread::currentThread();
        QThread *ranIn = nullptr, *doneIn = nullptr;
        Async::onWorker(&owner, [&ranIn] {
            ranIn = QThread::currentThread();
            return 6 * 7;
        }, [&](int v) {
            doneIn = QThread::currentThread();
            got = v;
        });
        QTRY_VERIFY(got.has_value());
        QCOMPARE(*got, 42);
        QVERIFY(ranIn != mine);
        QCOMPARE(doneIn, mine);

        bool voidDone = false;
        Async::onWorker(&owner, [] {}, [&voidDone] { voidDone = true; });
        QTRY_VERIFY(voidDone);
    }

    void workerOwnerGone()
    {
        auto *owner = new QObject;
        auto ran = std::make_shared<std::atomic_bool>(false);
        bool called = false;
        Async::onWorker(owner, [ran] {
            QThread::msleep(200);
            *ran = true;
            return 1;
        }, [&called](int) { called = true; });
        delete owner;
        QTRY_VERIFY(*ran);
        QTest::qWait(200);
        QVERIFY(!called);
    }

private:
    std::optional<QDBusConnection> m_serverSide;
};

int runAsyncTests(int argc, char **argv)
{
    AsyncTest test;
    return QTest::qExec(&test, argc, argv);
}

#include "asynctest.moc"
