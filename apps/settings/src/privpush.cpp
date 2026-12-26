/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "privpush.h"
#include "registry.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDesktopServices>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QUrl>
#include <QUuid>

#include <KLocalizedString>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(PrivPush)

namespace
{
const QString distributorService = u"org.unifiedpush.Distributor.kde"_s;
const QString distributorPath = u"/org/unifiedpush/Distributor"_s;
const QString distributorIface = u"org.unifiedpush.Distributor1"_s;
const QString connectorPath = u"/org/unifiedpush/Connector"_s;
// the name the push service calls back for the self test
const QString testService = u"org.kde.rebreeze.settings.PushSelfTest"_s;
}

// what the push service calls on an app (UnifiedPush D-Bus connector, v1)
class PrivPushConnector : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.unifiedpush.Connector1")
public:
    explicit PrivPushConnector(PrivPush *owner)
        : QDBusAbstractAdaptor(owner)
        , m_owner(owner)
    {
    }
public Q_SLOTS:
    Q_NOREPLY void Message(const QString &token, const QByteArray &message, const QString &messageIdentifier)
    {
        Q_UNUSED(messageIdentifier);
        m_owner->onMessage(token, message);
    }
    Q_NOREPLY void NewEndpoint(const QString &token, const QString &endpoint)
    {
        m_owner->onNewEndpoint(token, endpoint);
    }
    Q_NOREPLY void Unregistered(const QString &token)
    {
        m_owner->onUnregistered(token);
    }

private:
    PrivPush *m_owner;
};

PrivPush::PrivPush(QObject *parent)
    : QObject(parent)
{
    new PrivPushConnector(this);
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        setState(5, m_state == 1 ? i18n("The push service did not answer.") : i18n("The message did not arrive in time."));
        finishTest();
    });
    m_pollTimer.setInterval(2000);
    connect(&m_pollTimer, &QTimer::timeout, this, &PrivPush::poll);
}

PrivPush::~PrivPush()
{
    finishTest();
}

void PrivPush::setState(int state, const QString &error)
{
    m_state = state;
    m_error = error;
    Q_EMIT testChanged();
}

// ---- Self test -----------------------------------------------------------

void PrivPush::startTest()
{
    if (m_state >= 1 && m_state <= 3) {
        return;
    }
    auto bus = QDBusConnection::sessionBus();
    if (!bus.interface()->isServiceRegistered(distributorService)) {
        setState(5, i18n("The push service does not run."));
        return;
    }
    if (!m_exported) {
        // the push service calls back on this name and path
        if (!bus.registerService(testService) || !bus.registerObject(connectorPath, this, QDBusConnection::ExportAdaptors)) {
            setState(5, i18n("Could not get ready to receive the test message."));
            return;
        }
        m_exported = true;
    }
    m_token = QUuid::createUuid().toString(QUuid::WithoutBraces);
    m_payload = u"ReBreeze push test "_s + QUuid::createUuid().toString(QUuid::WithoutBraces);
    setState(1);
    m_timeout.start(30000);

    QDBusMessage msg = QDBusMessage::createMethodCall(distributorService, distributorPath, distributorIface, u"Register"_s);
    msg.setArguments({testService, m_token, i18n("Test of the settings")});
    const QDBusMessage reply = bus.call(msg, QDBus::Block, 10000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().value(0).toString() != u"REGISTRATION_SUCCEEDED"_s) {
        const QString reason = reply.type() == QDBusMessage::ErrorMessage ? reply.errorMessage() : reply.arguments().value(1).toString();
        setState(5, reason.isEmpty() ? i18n("The push service refused the test.") : reason);
        finishTest();
    }
    // the endpoint arrives through NewEndpoint
}

// an address that is safe to hand to curl: http(s) only, with a host, and
// not starting with "-" (which curl would take for an option)
static bool webUrl(const QString &text, bool httpsOnly = false)
{
    const QUrl url(text, QUrl::StrictMode);
    const QString scheme = url.scheme();
    return !text.startsWith(u'-') && url.isValid() && !url.host().isEmpty()
        && (scheme == u"https"_s || (!httpsOnly && scheme == u"http"_s));
}

// plain http only to the own machine
static bool localHost(const QString &host)
{
    return host == u"localhost"_s || host == u"127.0.0.1"_s || host == u"::1"_s;
}

void PrivPush::onNewEndpoint(const QString &token, const QString &endpoint)
{
    if (token != m_token || m_state != 1) {
        return;
    }
    if (!webUrl(endpoint)) {
        setState(5, i18n("The push service gave no usable web address."));
        finishTest();
        return;
    }
    setState(2);
    m_timeout.start(30000);
    // send a message to ourselves through the push server
    auto *curl = new QProcess(this);
    connect(curl, &QProcess::errorOccurred, this, [this, curl](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) {
            return;
        }
        curl->deleteLater();
        if (m_state == 2) {
            setState(5, i18n("The push server cannot be reached."));
            finishTest();
        }
    });
    connect(curl, &QProcess::finished, this, [this, curl](int code) {
        const int http = QString::fromUtf8(curl->readAllStandardOutput()).trimmed().toInt();
        curl->deleteLater();
        if (m_state != 2) {
            return;
        }
        if (code != 0 || http < 200 || http >= 300) {
            setState(5, http > 0 ? i18n("The push server refused the message (HTTP %1).", http) : i18n("The push server cannot be reached."));
            finishTest();
            return;
        }
        setState(3);
    });
    curl->start(u"curl"_s, {u"-s"_s, u"-o"_s, u"/dev/null"_s, u"-w"_s, u"%{http_code}"_s, u"-m"_s, u"20"_s,
                            u"--proto"_s, u"=http,https"_s,
                            u"-X"_s, u"POST"_s, u"--data-binary"_s, u"@-"_s, u"--"_s, endpoint});
    curl->write(m_payload.toUtf8());
    curl->closeWriteChannel();
}

void PrivPush::onMessage(const QString &token, const QByteArray &message)
{
    if (token != m_token || (m_state != 2 && m_state != 3)) {
        return;
    }
    if (QString::fromUtf8(message) == m_payload) {
        setState(4);
    } else {
        setState(5, i18n("A different message arrived."));
    }
    finishTest();
}

void PrivPush::onUnregistered(const QString &token)
{
    if (token == m_token && m_state >= 1 && m_state <= 3) {
        setState(5, i18n("The push service ended the test."));
        m_token.clear();
        finishTest();
    }
}

void PrivPush::finishTest()
{
    m_timeout.stop();
    auto bus = QDBusConnection::sessionBus();
    // the test app must not stay in the list of registered apps
    if (!m_token.isEmpty()) {
        QDBusMessage msg = QDBusMessage::createMethodCall(distributorService, distributorPath, distributorIface, u"Unregister"_s);
        msg.setArguments({m_token});
        bus.call(msg, QDBus::NoBlock);
        m_token.clear();
    }
    if (m_exported) {
        bus.unregisterObject(connectorPath);
        bus.unregisterService(testService);
        m_exported = false;
    }
}

// ---- Nextcloud sign-in (login flow v2) ---------------------------------------

void PrivPush::nextcloudSignIn(const QString &serverUrl)
{
    cancelSignIn();
    QString base = serverUrl.trimmed();
    while (base.endsWith(u'/')) {
        base.chop(1);
    }
    const QUrl url(base);
    if (!url.isValid() || (url.scheme() != u"https"_s && url.scheme() != u"http"_s)) {
        m_signInError = i18n("This is not a web address.");
        Q_EMIT signInChanged();
        return;
    }
    if (url.scheme() == u"http"_s && !localHost(url.host())) {
        m_signInError = i18n("The sign-in needs a secure address (https).");
        Q_EMIT signInChanged();
        return;
    }
    m_signingIn = true;
    m_signInError.clear();
    Q_EMIT signInChanged();

    auto *curl = new QProcess(this);
    connect(curl, &QProcess::errorOccurred, this, [this, curl](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) {
            return;
        }
        curl->deleteLater();
        if (m_signingIn) {
            m_signingIn = false;
            m_signInError = i18n("The program curl could not be started.");
            Q_EMIT signInChanged();
        }
    });
    const QString host = url.host();
    connect(curl, &QProcess::finished, this, [this, curl, host]() {
        const QJsonObject reply = QJsonDocument::fromJson(curl->readAllStandardOutput()).object();
        curl->deleteLater();
        const QJsonObject pollInfo = reply.value(u"poll"_s).toObject();
        const QString login = reply.value(u"login"_s).toString();
        if (!m_signingIn) {
            return;
        }
        if (login.isEmpty() || pollInfo.value(u"token"_s).toString().isEmpty()) {
            m_signingIn = false;
            m_signInError = i18n("This server does not offer a Nextcloud sign-in.");
            Q_EMIT signInChanged();
            return;
        }
        // the server may only send us to itself
        const QString endpoint = pollInfo.value(u"endpoint"_s).toString();
        if (!webUrl(login) || !webUrl(endpoint) || QUrl(login).host() != host || QUrl(endpoint).host() != host) {
            m_signingIn = false;
            m_signInError = i18n("The server answered with an address of another server.");
            Q_EMIT signInChanged();
            return;
        }
        m_pollToken = pollInfo.value(u"token"_s).toString();
        m_pollEndpoint = endpoint;
        m_polls = 0;
        // the user signs in and allows the access in the browser
        QDesktopServices::openUrl(QUrl(login));
        m_pollTimer.start();
    });
    curl->start(u"curl"_s, {u"-s"_s, u"-m"_s, u"20"_s, u"-X"_s, u"POST"_s, u"-A"_s, u"ReBreeze Settings (push notifications)"_s,
                            u"--proto"_s, u"=http,https"_s, u"--"_s, base + u"/index.php/login/v2"_s});
}

void PrivPush::poll()
{
    // up to 20 minutes, like the time Nextcloud keeps the request
    if (!m_signingIn || ++m_polls > 600) {
        cancelSignIn();
        return;
    }
    if (m_pollProcess) {
        return;
    }
    m_pollProcess = new QProcess(this);
    connect(m_pollProcess, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) {
            return;
        }
        m_pollProcess->deleteLater();
        m_pollProcess = nullptr;
        m_pollTimer.stop();
        m_signingIn = false;
        m_signInError = i18n("The program curl could not be started.");
        Q_EMIT signInChanged();
    });
    connect(m_pollProcess, &QProcess::finished, this, [this]() {
        const QJsonObject reply = QJsonDocument::fromJson(m_pollProcess->readAllStandardOutput()).object();
        m_pollProcess->deleteLater();
        m_pollProcess = nullptr;
        // 404 (no JSON) until the user has allowed the access
        const QString name = reply.value(u"loginName"_s).toString();
        const QString password = reply.value(u"appPassword"_s).toString();
        if (m_signingIn && !name.isEmpty() && !password.isEmpty()) {
            m_pollTimer.stop();
            m_signingIn = false;
            Q_EMIT signInChanged();
            Q_EMIT nextcloudAuthenticated(name, password);
        }
    });
    // the token goes through stdin, not the visible command line
    m_pollProcess->start(u"curl"_s, {u"-s"_s, u"-m"_s, u"15"_s, u"--proto"_s, u"=http,https"_s,
                           u"-X"_s, u"POST"_s, u"--data-binary"_s, u"@-"_s, u"--"_s, m_pollEndpoint});
    if (!m_pollProcess) {   // it did not start (the error handler cleared it)
        return;
    }
    m_pollProcess->write("token=" + QUrl::toPercentEncoding(m_pollToken));
    m_pollProcess->closeWriteChannel();
}

void PrivPush::cancelSignIn()
{
    m_pollTimer.stop();
    const bool was = m_signingIn;
    m_signingIn = false;
    m_pollToken.clear();
    if (was) {
        Q_EMIT signInChanged();
    }
}

#include "privpush.moc"
