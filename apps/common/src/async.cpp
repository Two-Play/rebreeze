/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "async.h"

#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QProcess>
#include <QTimer>

#include <memory>

using namespace Qt::StringLiterals;

namespace Async
{
QProcess *run(QObject *context, const QString &program, const QStringList &args, std::function<void(const ProcessResult &)> done,
              int timeoutMs, const QByteArray &input)
{
    Q_ASSERT(context);
    auto *p = new QProcess(context);
    // finished and errorOccurred may both come: answer once
    auto answer = std::make_shared<std::function<void(const ProcessResult &)>>(std::move(done));
    auto timedOut = std::make_shared<bool>(false);
    QObject::connect(p, &QProcess::finished, context, [p, answer, timedOut](int code, QProcess::ExitStatus status) {
        if (!*answer) return;
        ProcessResult r;
        r.started = true;
        r.timedOut = *timedOut;
        r.exitCode = status == QProcess::NormalExit && !r.timedOut ? code : -1;
        r.out = p->readAllStandardOutput();
        r.err = p->readAllStandardError();
        p->deleteLater();
        const auto done = std::move(*answer);
        *answer = nullptr;
        done(r);
    });
    QObject::connect(p, &QProcess::errorOccurred, context, [p, answer](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart || !*answer) return;
        ProcessResult r;
        r.err = p->errorString().toLocal8Bit();
        p->deleteLater();
        const auto done = std::move(*answer);
        *answer = nullptr;
        done(r);
    });
    if (timeoutMs > 0) {
        auto *limit = new QTimer(p);
        limit->setSingleShot(true);
        QObject::connect(limit, &QTimer::timeout, p, [p, timedOut] {
            *timedOut = true;
            p->kill();
        });
        QObject::connect(p, &QProcess::started, limit, qOverload<>(&QTimer::start));
        limit->setInterval(timeoutMs);
    }
    // the owner goes: so does the program (quietly, before QProcess would warn)
    QObject::connect(context, &QObject::destroyed, p, [p, answer] {
        *answer = nullptr; // no answer to an owner on its way out
        if (p->state() == QProcess::NotRunning) return;
        p->kill();
        p->waitForFinished(1000);
    });
    if (input.isEmpty()) {
        p->setStandardInputFile(QProcess::nullDevice());
    } else {
        QObject::connect(p, &QProcess::started, p, [p, input] {
            p->write(input);
            p->closeWriteChannel();
        });
    }
    p->start(program, args);
    return p;
}

void call(QObject *context, const QDBusConnection &bus, const QDBusMessage &message, std::function<void(const Reply &)> done, int timeoutMs)
{
    Q_ASSERT(context);
    // the watcher is a child of the context: gone with it, and with it the callback
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(message, timeoutMs), context);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, context, [done = std::move(done)](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        Reply r;
        if (w->isError()) {
            r.errorName = w->error().name();
            r.error = w->error().message().isEmpty() ? r.errorName : w->error().message();
        } else {
            r.ok = true;
            r.arguments = w->reply().arguments();
        }
        done(r);
    });
}

QDBusMessage propertyMessage(const QString &service, const QString &path, const QString &interface, const QString &name)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    msg << interface << name;
    return msg;
}
}
