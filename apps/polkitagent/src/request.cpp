/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "request.h"
#include "session.h"

#include <KLocalizedString>

using namespace Qt::StringLiterals;

Request::Request(const QString &cookie, const QString &actionId, const QString &message, const QString &iconName, const QVariantMap &details,
                 const QList<Identity> &identities, SessionFactory factory, QObject *parent)
    : QObject(parent)
    , m_cookie(cookie)
    , m_actionId(actionId)
    , m_message(message)
    , m_iconName(iconName)
    , m_details(details)
    , m_identities(identities)
    , m_factory(std::move(factory))
{
}

Request::~Request()
{
    stopSession();
    m_pending.fill(u'\0');
}

void Request::setAction(const QString &description, const QString &vendor, const QString &vendorUrl, const QString &icon)
{
    m_description = description;
    m_vendor = vendor;
    m_vendorUrl = vendorUrl;
    if (m_iconName.isEmpty()) m_iconName = icon;
}

QString Request::commandLine() const
{
    return m_details.value(u"command_line"_s).toString();
}

QVariantList Request::details() const
{
    // polkit's own entries (caller and subject pid, …) say nothing to the
    // user; the program is shown on its own
    QVariantList out;
    for (auto it = m_details.cbegin(); it != m_details.cend(); ++it) {
        if (it.key().startsWith(u"polkit."_s) || it.key() == u"program"_s) continue;
        QString key = it.key();
        if (key == u"command_line"_s) key = i18n("Command line");
        else if (key == u"user"_s) key = i18n("Run as");
        out.append(QVariantMap{{u"key"_s, key}, {u"value"_s, it.value().toString()}});
    }
    return out;
}

QVariantList Request::identities() const
{
    QVariantList out;
    for (const Identity &id : m_identities) {
        // "Full name (login)" in the choice, so two people of the same name can be told apart
        const QString name = id.displayName.isEmpty() ? id.userName : id.displayName;
        out.append(QVariantMap{{u"name"_s, name},
                               {u"label"_s, id.displayName.isEmpty() || id.displayName == id.userName ? name : u"%1 (%2)"_s.arg(name, id.userName)},
                               {u"userName"_s, id.userName},
                               {u"displayName"_s, id.displayName},
                               {u"icon"_s, id.icon}});
    }
    return out;
}

void Request::setIdentity(int index)
{
    if (index == m_identity || index < 0 || index >= m_identities.size() || !m_result.isEmpty()) return;
    m_identity = index;
    Q_EMIT identityChanged();
    // a new conversation for the other user
    if (m_session) {
        stopSession();
        m_error.clear();
        m_info.clear();
        startSession();
    }
}

void Request::begin()
{
    if (!m_session && m_result.isEmpty()) startSession();
}

void Request::startSession()
{
    stopSession();
    if (m_identities.isEmpty()) {
        m_error = i18n("No user can authenticate for this action.");
        Q_EMIT stateChanged();
        return;
    }
    AuthSession *session = m_factory(this);
    m_session = session;
    m_prompt.clear();
    m_echo = false;
    m_answered = false;
    // until PAM asks
    m_busy = true;
    connect(session, &AuthSession::prompt, this, [this](const QString &text, bool echo) {
        m_prompt = text.isEmpty() ? i18n("Password") : text;
        m_echo = echo;
        if (!m_pending.isEmpty() && !echo) {
            // the user already gave the password
            const QString answer = m_pending;
            m_pending.fill(u'\0');
            m_pending.clear();
            m_answered = true;
            Q_EMIT stateChanged();
            m_session->respond(answer);
            return;
        }
        m_busy = false;
        Q_EMIT stateChanged();
    });
    connect(session, &AuthSession::errorMessage, this, [this](const QString &text) {
        if (text.isEmpty()) return;
        m_error = text;
        Q_EMIT stateChanged();
    });
    connect(session, &AuthSession::infoMessage, this, [this](const QString &text) {
        m_info = text;
        Q_EMIT stateChanged();
    });
    connect(session, &AuthSession::completed, this, [this, session](bool success) {
        if (session != m_session) return;
        if (success) {
            finish(u"success"_s);
            return;
        }
        const bool answered = m_answered;
        m_session = nullptr;
        session->deleteLater();
        m_busy = false;
        m_prompt.clear();
        if (answered) {
            // a wrong password: say so and try again
            if (m_error.isEmpty()) m_error = i18n("The password is not correct. Try again.");
            Q_EMIT stateChanged();
            Q_EMIT failed();
            startSession();
        } else {
            // the helper gave up without asking: no endless retries, the
            // next "Authenticate" starts a new attempt
            if (m_error.isEmpty()) m_error = i18n("The password could not be checked. Try again.");
            Q_EMIT stateChanged();
            Q_EMIT failed();
        }
    });
    Q_EMIT stateChanged();
    session->start(m_identities.at(m_identity).userName, m_cookie);
}

void Request::stopSession()
{
    if (!m_session) return;
    AuthSession *s = m_session;
    m_session = nullptr;
    s->disconnect(this);
    s->cancel();
    s->deleteLater();
}

void Request::authenticate(const QString &answer)
{
    if (!m_result.isEmpty() || (m_busy && m_session)) return;
    m_error.clear();
    if (!m_session || m_prompt.isEmpty()) {
        // no attempt running (the last one failed early): start one and
        // give it this answer
        m_pending = answer;
        if (!m_session) startSession();
        else {
            m_busy = true;
            Q_EMIT stateChanged();
        }
        return;
    }
    m_answered = true;
    m_busy = true;
    Q_EMIT stateChanged();
    m_session->respond(answer);
}

void Request::cancel()
{
    if (!m_result.isEmpty()) return;
    stopSession();
    finish(u"cancelled"_s);
}

void Request::withdraw()
{
    cancel();
}

void Request::finish(const QString &result)
{
    if (!m_result.isEmpty()) return;
    if (m_session) {
        AuthSession *s = m_session;
        m_session = nullptr;
        s->disconnect(this);
        s->deleteLater();
    }
    m_result = result;
    m_busy = false;
    m_pending.fill(u'\0');
    m_pending.clear();
    Q_EMIT stateChanged();
    Q_EMIT finished();
}
