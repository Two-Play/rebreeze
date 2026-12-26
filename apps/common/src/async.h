/*
    Work that takes a while, without freezing the window: a program, a
    D-Bus call or a plain function, with the result delivered later to a
    callback in the caller's thread.

    Every helper takes a context object (usually `this`): the callback runs
    only while it exists. If it is destroyed first, the callback is
    dropped (a program still running is killed, see run()).

        Async::run(this, u"flatpak"_s, {u"ps"_s}, [this](const Async::ProcessResult &r) {
            if (r.ok()) parse(r.out);
        }, 3000);

        Async::call(this, QDBusConnection::systemBus(), msg, [this](const Async::Reply &r) {
            if (r.ok) use(r.value<QStringList>()); else report(r.error);
        }, 5000);

        Async::onWorker(this, [path] { return QImage(path); }, [this](const QImage &img) { show(img); });

    Call them from the thread the context object lives in (normally the
    main thread). The function given to onWorker() runs in another thread:
    it must not touch the context object or anything else of the caller,
    only what it was given by value.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "rebreezeui_export.h"

#include <QByteArray>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QtConcurrent/QtConcurrentRun>

#include <functional>

class QProcess;

namespace Async
{
// what a program did
struct ProcessResult {
    int exitCode = -1; // -1 when it did not start, crashed or was stopped
    QByteArray out; // standard output
    QByteArray err; // standard error (when it did not start: why)
    bool started = false; // false: missing or not executable
    bool timedOut = false; // stopped after the time limit
    bool ok() const { return started && !timedOut && exitCode == 0; }
};

// starts a program; done() gets its result once it ended, ran into the
// time limit (it is killed then) or could not start. timeoutMs <= 0: no
// limit. input, if not empty, is written to its standard input, which is
// closed afterwards (without input it reads from /dev/null). The program
// is killed when the context object is destroyed before it ended. The
// returned process may be terminated early (done() still comes); it
// deletes itself.
REBREEZEUI_EXPORT QProcess *run(QObject *context, const QString &program, const QStringList &args,
              std::function<void(const ProcessResult &)> done, int timeoutMs = 30000, const QByteArray &input = {});

// the answer of a D-Bus call
struct Reply {
    bool ok = false;
    QString error; // the error text (its name if it has none); "" when ok
    QString errorName; // org.freedesktop.DBus.Error.NoReply on a timeout
    QVariantList arguments;
    // an argument converted to its type; value<QVariant>() unwraps the
    // variant of a property ("Get")
    template<typename T>
    T value(int i = 0) const
    {
        return qdbus_cast<T>(arguments.value(i));
    }
};

// sends a method call; done() gets the answer, an error or, after
// timeoutMs (-1: D-Bus's default of 25 s), the NoReply error
REBREEZEUI_EXPORT void call(QObject *context, const QDBusConnection &bus, const QDBusMessage &message, std::function<void(const Reply &)> done,
          int timeoutMs = -1);

// org.freedesktop.DBus.Properties.Get as a message for call()
REBREEZEUI_EXPORT QDBusMessage propertyMessage(const QString &service, const QString &path, const QString &interface, const QString &name);

// runs work() in the thread pool and gives its result to done() in the
// context object's thread (done() takes no argument when work() returns
// nothing). work() runs to its end even if the context object is gone
// meanwhile; only done() is dropped.
template<typename Work, typename Done>
void onWorker(QObject *context, Work &&work, Done &&done)
{
    (void)QtConcurrent::run(std::forward<Work>(work)).then(context, std::forward<Done>(done));
}
}
