/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "session.h"

#include <QFileInfo>
#include <QLocalSocket>
#include <QProcess>
#include <QTimer>

using namespace Qt::StringLiterals;

namespace
{
// overwrites a secret before the memory is given back
void wipe(QByteArray &data)
{
    data.fill('\0');
    data.clear();
}
}

// ---- HelperSession ------------------------------------------------------

HelperSession::~HelperSession()
{
    cancel();
}

QString HelperSession::helperPath()
{
    // Fedora, Arch, openSUSE: /usr/lib/polkit-1; Debian: /usr/libexec
    for (const QString &p : {u"/usr/lib/polkit-1/polkit-agent-helper-1"_s, u"/usr/libexec/polkit-agent-helper-1"_s,
                             u"/usr/lib/policykit-1/polkit-agent-helper-1"_s}) {
        if (QFileInfo(p).isExecutable()) return p;
    }
    return {};
}

QString HelperSession::socketPath()
{
    return u"/run/polkit/agent-helper.socket"_s;
}

QString HelperSession::unescape(const QByteArray &text)
{
    QByteArray out;
    out.reserve(text.size());
    for (qsizetype i = 0; i < text.size(); ++i) {
        const char c = text.at(i);
        if (c != '\\' || i + 1 >= text.size()) {
            out += c;
            continue;
        }
        const char n = text.at(++i);
        switch (n) {
        case 'n': out += '\n'; break;
        case 't': out += '\t'; break;
        case 'r': out += '\r'; break;
        case 'b': out += '\b'; break;
        case 'f': out += '\f'; break;
        case 'v': out += '\v'; break;
        default:
            if (n >= '0' && n <= '7') {
                int v = n - '0';
                for (int k = 0; k < 2 && i + 1 < text.size() && text.at(i + 1) >= '0' && text.at(i + 1) <= '7'; ++k)
                    v = v * 8 + (text.at(++i) - '0');
                out += char(v);
            } else {
                out += n; // \\ and \" and anything else
            }
        }
    }
    return QString::fromUtf8(out);
}

void HelperSession::start(const QString &user, const QString &cookie)
{
    m_done = false;
    m_buffer.clear();
    if (QFileInfo::exists(socketPath())) {
        // polkit 126+: systemd starts the helper for this connection; it
        // reads the user name first, then the cookie
        m_socket = new QLocalSocket(this);
        m_device = m_socket;
        connect(m_socket, &QLocalSocket::readyRead, this, &HelperSession::readLines);
        connect(m_socket, &QLocalSocket::disconnected, this, [this] {
            readLines();
            if (!m_done) finish(false);
        });
        connect(m_socket, &QLocalSocket::errorOccurred, this, [this](QLocalSocket::LocalSocketError e) {
            if (e == QLocalSocket::PeerClosedError) return; // handled by disconnected
            qWarning("polkit agent helper socket: %s", qPrintable(m_socket ? m_socket->errorString() : QString()));
            if (!m_done) finish(false);
        });
        // the first lines once connected
        connect(m_socket, &QLocalSocket::connected, this, [this, user, cookie] {
            QByteArray first = user.toUtf8() + '\n' + cookie.toUtf8() + '\n';
            write(first);
            wipe(first);
        });
        m_socket->connectToServer(socketPath());
        return;
    }
    const QString helper = helperPath();
    if (helper.isEmpty()) {
        qWarning("polkit-agent-helper-1 not found");
        Q_EMIT errorMessage(QString());
        QTimer::singleShot(0, this, [this] { finish(false); });
        return;
    }
    m_process = new QProcess(this);
    m_device = m_process;
    m_process->setProcessChannelMode(QProcess::SeparateChannels);
    m_process->setReadChannel(QProcess::StandardOutput);
    connect(m_process, &QProcess::readyReadStandardOutput, this, &HelperSession::readLines);
    connect(m_process, &QProcess::readyReadStandardError, this, [this] {
        if (m_process) qWarning("polkit-agent-helper-1: %s", m_process->readAllStandardError().trimmed().constData());
    });
    connect(m_process, &QProcess::finished, this, [this] {
        readLines();
        if (!m_done) finish(false);
    });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart && !m_done) {
            qWarning("polkit-agent-helper-1 could not be started");
            finish(false);
        }
    });
    m_process->start(helper, {user});
    QByteArray first = cookie.toUtf8() + '\n';
    write(first);
    wipe(first);
}

void HelperSession::write(const QByteArray &data)
{
    if (!m_device) return;
    m_device->write(data);
    if (m_socket) m_socket->flush();
}

void HelperSession::respond(const QString &answer)
{
    QByteArray line = answer.toUtf8();
    line += '\n';
    write(line);
    wipe(line);
}

void HelperSession::readLines()
{
    if (!m_device) return;
    m_buffer += m_device->readAll();
    qsizetype nl;
    while (!m_done && (nl = m_buffer.indexOf('\n')) >= 0) {
        const QByteArray line = m_buffer.left(nl);
        m_buffer.remove(0, nl + 1);
        handleLine(line);
    }
}

void HelperSession::handleLine(const QByteArray &line)
{
    auto rest = [&line](const char *key) { return unescape(line.mid(qstrlen(key)).trimmed()); };
    if (line.startsWith("PAM_PROMPT_ECHO_OFF")) {
        Q_EMIT prompt(rest("PAM_PROMPT_ECHO_OFF"), false);
    } else if (line.startsWith("PAM_PROMPT_ECHO_ON")) {
        Q_EMIT prompt(rest("PAM_PROMPT_ECHO_ON"), true);
    } else if (line.startsWith("PAM_ERROR_MSG")) {
        Q_EMIT errorMessage(rest("PAM_ERROR_MSG"));
    } else if (line.startsWith("PAM_TEXT_INFO")) {
        Q_EMIT infoMessage(rest("PAM_TEXT_INFO"));
    } else if (line.startsWith("SUCCESS")) {
        finish(true);
    } else if (line.startsWith("FAILURE")) {
        finish(false);
    } else {
        qWarning("polkit-agent-helper-1: unknown line \"%s\"", line.constData());
    }
}

void HelperSession::finish(bool success)
{
    if (m_done) return;
    m_done = true;
    if (m_process) {
        m_process->disconnect(this);
        m_process->closeWriteChannel();
        // it ends by itself after SUCCESS/FAILURE; a hung one is stopped
        QProcess *p = m_process;
        if (p->state() != QProcess::NotRunning && !p->waitForFinished(500)) p->kill();
        p->deleteLater();
    }
    if (m_socket) {
        m_socket->disconnect(this);
        m_socket->abort();
        m_socket->deleteLater();
    }
    m_device = nullptr;
    Q_EMIT completed(success);
}

void HelperSession::cancel()
{
    m_done = true;
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(500);
        m_process->deleteLater();
    }
    if (m_socket) {
        m_socket->disconnect(this);
        m_socket->abort();
        m_socket->deleteLater();
    }
    m_device = nullptr;
}

// ---- FakeSession --------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
FakeSession::FakeSession(QObject *parent)
    : AuthSession(parent)
    , m_check(new QTimer(this))
{
    // long enough to see the busy state in the test
    m_check->setInterval(1000);
    m_check->setSingleShot(true);
    connect(m_check, &QTimer::timeout, this, [this] {
        if (m_cancelled) return;
        const bool ok = m_answer == password;
        m_answer.fill(u'\0');
        m_answer.clear();
        Q_EMIT completed(ok);
    });
}

void FakeSession::start(const QString &, const QString &)
{
    m_cancelled = false;
    QTimer::singleShot(30, this, [this] {
        if (!m_cancelled) Q_EMIT prompt(u"Password: "_s, false);
    });
}

void FakeSession::respond(const QString &answer)
{
    m_answer = answer;
    m_check->start();
}

void FakeSession::cancel()
{
    m_cancelled = true;
    m_check->stop();
}
#endif
