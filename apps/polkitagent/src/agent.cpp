/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "agent.h"
#include "session.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

#include <KLocalizedString>

#include <grp.h>
#include <pwd.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QString kPolkit = u"org.freedesktop.PolicyKit1"_s;
const QString kAuthorityPath = u"/org/freedesktop/PolicyKit1/Authority"_s;
const QString kAuthority = u"org.freedesktop.PolicyKit1.Authority"_s;
const QString kAgentInterface = u"org.freedesktop.PolicyKit1.AuthenticationAgent"_s;
const QString kObjectPath = u"/org/kde/rebreeze/PolkitAgent"_s;
const QString kCancelled = u"org.freedesktop.PolicyKit1.Error.Cancelled"_s;

// polkit's subject: (sa{sv})
struct Subject {
    QString kind;
    QVariantMap details;
};

QDBusArgument &operator<<(QDBusArgument &arg, const Subject &s)
{
    arg.beginStructure();
    arg << s.kind << s.details;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, Subject &s)
{
    arg.beginStructure();
    arg >> s.kind >> s.details;
    arg.endStructure();
    return arg;
}

QString locale()
{
    for (const char *v : {"LC_ALL", "LC_MESSAGES", "LANG"}) {
        const QString l = qEnvironmentVariable(v);
        if (!l.isEmpty()) return l;
    }
    return u"C"_s;
}

// the start time of a process in clock ticks since boot (/proc/<pid>/stat, field 22)
quint64 startTime(qint64 pid)
{
    QFile f(u"/proc/%1/stat"_s.arg(pid));
    if (!f.open(QIODevice::ReadOnly)) return 0;
    const QByteArray stat = f.readAll();
    // the name in brackets may contain spaces: count after the last ")"
    const QList<QByteArray> fields = stat.mid(stat.lastIndexOf(')') + 2).split(' ');
    // field 3 (state) is the first after the name; 22 is 19 later
    return fields.size() > 19 ? fields.at(19).toULongLong() : 0;
}

// what the asking program is: pkexec names it, else the subject's command
QString programOf(const QVariantMap &details)
{
    const QString program = details.value(u"program"_s).toString();
    if (!program.isEmpty()) return program;
    const QString pid = details.value(u"polkit.subject-pid"_s).toString();
    if (pid.isEmpty()) return {};
    const QString exe = QFileInfo(u"/proc/%1/exe"_s.arg(pid)).symLinkTarget();
    if (!exe.isEmpty()) return exe;
    QFile f(u"/proc/%1/cmdline"_s.arg(pid));
    if (f.open(QIODevice::ReadOnly)) return QString::fromLocal8Bit(f.readAll().split('\0').value(0));
    return {};
}

const char *kIntrospection = R"xml(
  <interface name="org.freedesktop.PolicyKit1.AuthenticationAgent">
    <method name="BeginAuthentication">
      <arg type="s" name="action_id" direction="in"/>
      <arg type="s" name="message" direction="in"/>
      <arg type="s" name="icon_name" direction="in"/>
      <arg type="a{ss}" name="details" direction="in"/>
      <arg type="s" name="cookie" direction="in"/>
      <arg type="a(sa{sv})" name="identities" direction="in"/>
    </method>
    <method name="CancelAuthentication">
      <arg type="s" name="cookie" direction="in"/>
    </method>
  </interface>
)xml";
}

Q_DECLARE_METATYPE(Subject)

// ---- Agent ----------------------------------------------------------------

Agent::Agent(QQmlEngine *engine, QObject *parent)
    : QObject(parent)
    , m_engine(engine)
{
    qDBusRegisterMetaType<Subject>();
}

Agent::~Agent()
{
    unregisterFromPolkit();
}

Identity Agent::userIdentity(uint uid)
{
    Identity id;
    id.uid = uid;
    long size = sysconf(_SC_GETPW_R_SIZE_MAX);
    QByteArray buf(size > 0 ? size : 16384, '\0');
    struct passwd pw;
    struct passwd *result = nullptr;
    if (getpwuid_r(uid, &pw, buf.data(), buf.size(), &result) != 0 || !result) return id;
    id.userName = QString::fromLocal8Bit(pw.pw_name);
    // the full name: the first part of the GECOS field
    id.displayName = QString::fromLocal8Bit(pw.pw_gecos).section(u',', 0, 0).trimmed();
    if (id.displayName.isEmpty()) id.displayName = id.userName;
    // the account picture: AccountsService, else ~/.face.icon
    const QString accounts = u"/var/lib/AccountsService/icons/"_s + id.userName;
    const QString face = QString::fromLocal8Bit(pw.pw_dir) + u"/.face.icon"_s;
    if (QFileInfo(accounts).isReadable()) id.icon = QUrl::fromLocalFile(accounts).toString();
    else if (QFileInfo(face).isReadable()) id.icon = QUrl::fromLocalFile(face).toString();
    else id.icon = uid == 0 ? u"system-users"_s : u"user-identity"_s;
    if (uid == 0 && id.displayName == id.userName) id.displayName = i18n("Administrator (root)");
    return id;
}

QList<Identity> Agent::identitiesFor(const QList<QPair<QString, QVariantMap>> &polkitIdentities, int *preferred)
{
    QList<Identity> out;
    QList<uint> seen;
    auto add = [&](uint uid) {
        if (seen.contains(uid)) return;
        Identity id = userIdentity(uid);
        if (id.userName.isEmpty()) return;
        seen.append(uid);
        out.append(id);
    };
    for (const auto &[kind, details] : polkitIdentities) {
        if (kind == u"unix-user"_s) {
            add(details.value(u"uid"_s).toUInt());
        } else if (kind == u"unix-group"_s) {
            const uint gid = details.value(u"gid"_s).toUInt();
            long size = sysconf(_SC_GETGR_R_SIZE_MAX);
            QByteArray buf(size > 0 ? size : 16384, '\0');
            struct group gr;
            struct group *result = nullptr;
            int rc;
            // large groups need a larger buffer
            while ((rc = getgrgid_r(gid, &gr, buf.data(), buf.size(), &result)) == ERANGE && buf.size() < (1 << 22))
                buf.resize(buf.size() * 2);
            if (rc != 0 || !result) continue;
            for (char **m = gr.gr_mem; m && *m; ++m) {
                struct passwd *pw = getpwnam(*m);
                if (pw) add(pw->pw_uid);
            }
        }
    }
    if (preferred) {
        *preferred = 0;
        for (int i = 0; i < out.size(); ++i)
            if (out.at(i).uid == getuid()) *preferred = i;
    }
    return out;
}

bool Agent::registerWithPolkit()
{
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        qWarning("rebreeze-polkit-agent: no system bus");
        return false;
    }
    if (!m_object) m_object = new PolkitObject(this);
    // again after polkitd came back: the object is still exported
    bus.unregisterObject(kObjectPath);
    if (!bus.registerVirtualObject(kObjectPath, m_object)) {
        qWarning("rebreeze-polkit-agent: could not export %s", qPrintable(kObjectPath));
        return false;
    }
    // the subject: this login session, or this process (polkitd finds its session)
    Subject subject;
    const QString session = qEnvironmentVariable("XDG_SESSION_ID");
    if (!session.isEmpty()) {
        subject.kind = u"unix-session"_s;
        subject.details.insert(u"session-id"_s, session);
    } else {
        subject.kind = u"unix-process"_s;
        subject.details.insert(u"pid"_s, uint(getpid()));
        subject.details.insert(u"start-time"_s, QVariant::fromValue<quint64>(startTime(getpid())));
        subject.details.insert(u"uid"_s, int(getuid()));
    }
    QDBusMessage call = QDBusMessage::createMethodCall(kPolkit, kAuthorityPath, kAuthority, u"RegisterAuthenticationAgent"_s);
    call << QVariant::fromValue(subject) << locale() << kObjectPath;
    const QDBusMessage reply = bus.call(call, QDBus::Block, 10000);
    if (reply.type() == QDBusMessage::ErrorMessage) {
        qWarning("rebreeze-polkit-agent: polkitd refused the agent: %s (%s)", qPrintable(reply.errorMessage()), qPrintable(reply.errorName()));
        bus.unregisterObject(kObjectPath);
        return false;
    }
    m_registered = true;
    m_subjectKind = subject.kind;
    m_subjectDetails = subject.details;
    return true;
}

void Agent::registerWhenPossible()
{
    if (m_retrying) return;
    ++m_attempts;
    if (registerWithPolkit()) return;
    m_retrying = true;
    // pause before attempt n+1: m_retryStart, doubled each time, at most 30 s
    const int pause = qMin(m_retryStart << qMin(m_attempts - 1, 10), qMax(m_retryStart, 30000));
    qWarning("rebreeze-polkit-agent: registration failed, trying again in %d ms", pause);
    QTimer::singleShot(pause, this, [this] {
        m_retrying = false;
        // polkitd may have appeared (and the watcher registered) meanwhile
        if (!m_registered) registerWhenPossible();
    });
}

void Agent::watchPolkit()
{
    auto *watcher = new QDBusServiceWatcher(kPolkit, QDBusConnection::systemBus(), QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &oldOwner, const QString &newOwner) {
        Q_UNUSED(oldOwner)
        // gone: its agents are forgotten; back: register again
        m_registered = false;
        if (newOwner.isEmpty()) return;
        if (!registerWithPolkit()) qWarning("rebreeze-polkit-agent: could not register again after polkitd came back");
    });
}

void Agent::unregisterFromPolkit()
{
    if (!m_registered) return;
    m_registered = false;
    Subject subject{m_subjectKind, m_subjectDetails};
    auto bus = QDBusConnection::systemBus();
    QDBusMessage call = QDBusMessage::createMethodCall(kPolkit, kAuthorityPath, kAuthority, u"UnregisterAuthenticationAgent"_s);
    call << QVariant::fromValue(subject) << kObjectPath;
    bus.call(call, QDBus::Block, 3000);
    bus.unregisterObject(kObjectPath);
}

void Agent::enqueue(Request *request, std::function<void(Request *)> done)
{
    request->setParent(this);
    m_queue.append({request, std::move(done)});
    if (!m_current.request) showNext();
}

void Agent::cancel(const QString &cookie)
{
    for (int i = 0; i < m_queue.size(); ++i) {
        if (m_queue.at(i).request && m_queue.at(i).request->cookie() == cookie) {
            Pending p = m_queue.takeAt(i);
            p.request->withdraw();
            if (p.done) p.done(p.request);
            if (!m_keepFinished) p.request->deleteLater();
            return;
        }
    }
    if (m_current.request && m_current.request->cookie() == cookie) m_current.request->withdraw(); // finished() does the rest
}

void Agent::showNext()
{
    while (!m_queue.isEmpty() && !m_queue.first().request) m_queue.removeFirst();
    if (m_queue.isEmpty()) {
        m_current = {};
        return;
    }
    m_current = m_queue.takeFirst();
    Request *request = m_current.request;
    QQmlEngine::setObjectOwnership(request, QQmlEngine::CppOwnership);

    connect(request, &Request::finished, this, [this, request] {
        Pending p = m_current;
        m_current = {};
        if (m_window) {
            QQuickWindow *w = m_window;
            m_window = nullptr;
            w->hide();
            w->deleteLater();
            Q_EMIT windowChanged();
        }
        if (p.done) p.done(request);
        if (!m_keepFinished) request->deleteLater();
        // the next one a moment later: a new window, not the old one again
        QTimer::singleShot(150, this, &Agent::showNext);
    }, Qt::QueuedConnection);

    QQmlComponent component(m_engine, QUrl(u"qrc:/qml/AuthDialog.qml"_s));
    QObject *object = component.createWithInitialProperties({{u"request"_s, QVariant::fromValue<QObject *>(request)}});
    m_window = qobject_cast<QQuickWindow *>(object);
    if (!m_window) {
        qWarning("rebreeze-polkit-agent: the dialog could not be created: %s", qPrintable(component.errorString()));
        delete object;
        request->cancel();
        return;
    }
    QQmlEngine::setObjectOwnership(m_window, QQmlEngine::CppOwnership);
    Q_EMIT windowChanged();
    request->begin();
}

// ---- PolkitObject -----------------------------------------------------------

PolkitObject::PolkitObject(Agent *agent)
    : QDBusVirtualObject(agent)
    , m_agent(agent)
{
}

QString PolkitObject::introspect(const QString &) const
{
    return QString::fromLatin1(kIntrospection);
}

bool PolkitObject::handleMessage(const QDBusMessage &message, const QDBusConnection &connection)
{
    if (message.interface() != kAgentInterface && !message.interface().isEmpty()) return false;
    // only polkitd may ask (no one else should make the dialog appear)
    const QString polkit = connection.interface()->serviceOwner(kPolkit).value();
    if (polkit.isEmpty() || message.service() != polkit) {
        connection.send(message.createErrorReply(QDBusError::AccessDenied, u"Only polkitd may call the authentication agent"_s));
        return true;
    }
    if (message.member() == u"BeginAuthentication"_s && message.signature() == u"sssa{ss}sa(sa{sv})"_s) {
        begin(message, connection);
        return true;
    }
    if (message.member() == u"CancelAuthentication"_s && message.signature() == u"s"_s) {
        m_agent->cancel(message.arguments().at(0).toString());
        connection.send(message.createReply());
        return true;
    }
    return false;
}

void PolkitObject::begin(const QDBusMessage &message, const QDBusConnection &connection)
{
    const QVariantList args = message.arguments();
    const QString actionId = args.at(0).toString();
    const QString text = args.at(1).toString();
    const QString icon = args.at(2).toString();
    QMap<QString, QString> rawDetails;
    qvariant_cast<QDBusArgument>(args.at(3)) >> rawDetails;
    const QString cookie = args.at(4).toString();
    QList<QPair<QString, QVariantMap>> polkitIdentities;
    {
        const QDBusArgument arg = qvariant_cast<QDBusArgument>(args.at(5));
        arg.beginArray();
        while (!arg.atEnd()) {
            Subject s;
            arg >> s;
            polkitIdentities.append({s.kind, s.details});
        }
        arg.endArray();
    }
    QVariantMap details;
    for (auto it = rawDetails.cbegin(); it != rawDetails.cend(); ++it) details.insert(it.key(), it.value());

    int preferred = 0;
    const QList<Identity> identities = Agent::identitiesFor(polkitIdentities, &preferred);
    auto *request = new Request(cookie, actionId, text, icon, details, identities, [](QObject *parent) -> AuthSession * {
        return new HelperSession(parent);
    });
    request->setIdentity(preferred);
    request->setProgram(programOf(details));
    describe(request, connection);

    message.setDelayedReply(true);
    QDBusConnection bus = connection;
    m_agent->enqueue(request, [message, bus](Request *r) {
        if (r->result() == u"success"_s) bus.send(message.createReply());
        else bus.send(message.createErrorReply(kCancelled, u"The user cancelled the authentication"_s));
    });
}

void PolkitObject::describe(Request *request, const QDBusConnection &connection)
{
    // a(ssssssuuua{ss}): action id, description, message, vendor, vendor
    // url, icon, implicit any/inactive/active, annotations
    QDBusMessage call = QDBusMessage::createMethodCall(kPolkit, kAuthorityPath, kAuthority, u"EnumerateActions"_s);
    call << locale();
    const QDBusMessage reply = connection.call(call, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) return;
    const QDBusArgument arg = qvariant_cast<QDBusArgument>(reply.arguments().at(0));
    arg.beginArray();
    while (!arg.atEnd()) {
        QString id, description, msg, vendor, vendorUrl, icon;
        uint any, inactive, active;
        QMap<QString, QString> annotations;
        arg.beginStructure();
        arg >> id >> description >> msg >> vendor >> vendorUrl >> icon >> any >> inactive >> active >> annotations;
        arg.endStructure();
        if (id == request->property("actionId").toString()) {
            request->setAction(description, vendor, vendorUrl, icon);
            break;
        }
    }
}

// ---- TestAgent --------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
TestAgent::TestAgent(Agent *agent, QObject *parent)
    : QObject(parent)
    , m_agent(agent)
{
    connect(agent, &Agent::windowChanged, this, &TestAgent::windowChanged);
}

QString TestAgent::password() const
{
    return FakeSession::password;
}

Request *TestAgent::begin(const QVariantMap &r)
{
    QList<Identity> identities;
    for (const QVariant &v : r.value(u"identities"_s).toList()) {
        const QVariantMap m = v.toMap();
        Identity id;
        id.userName = m.value(u"userName"_s).toString();
        id.displayName = m.value(u"displayName"_s, id.userName).toString();
        id.icon = m.value(u"icon"_s, u"user-identity"_s).toString();
        id.uid = 1000 + identities.size() * 7;
        identities.append(id);
    }
    auto *request = new Request(u"test-cookie-%1"_s.arg(++m_count), r.value(u"actionId"_s).toString(), r.value(u"message"_s).toString(),
                                r.value(u"iconName"_s).toString(), r.value(u"details"_s).toMap(), identities,
                                [](QObject *parent) -> AuthSession * { return new FakeSession(parent); });
    request->setAction(r.value(u"description"_s).toString(), r.value(u"vendor"_s).toString(), r.value(u"vendorUrl"_s).toString(), QString());
    request->setProgram(r.value(u"program"_s).toString());
    request->setIdentity(r.value(u"identity"_s, 0).toInt());
    QQmlEngine::setObjectOwnership(request, QQmlEngine::CppOwnership);
    m_agent->enqueue(request, {});
    return request;
}

void TestAgent::startRetry(int firstPauseMs)
{
    m_agent->setRetryStart(firstPauseMs);
    m_agent->registerWhenPossible();
}

bool TestAgent::grab(QQuickWindow *window, const QString &path)
{
    return window && window->grabWindow().save(path);
}

void TestAgent::withdraw(Request *request)
{
    if (request) m_agent->cancel(request->cookie());
}
#endif
