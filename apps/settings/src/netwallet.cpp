/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "netwallet.h"
#include "registry.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(NetWallet)

namespace
{
const QString service = u"org.kde.kwalletd6"_s;
const QString path = u"/modules/kwalletd6"_s;
const QString iface = u"org.kde.KWallet"_s;

QDBusMessage call(const QString &method, const QVariantList &args)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(service, path, iface, method);
    msg.setArguments(args);
    return QDBusConnection::sessionBus().call(msg, QDBus::Block, 10000);
}
}

NetWallet::NetWallet(QObject *parent)
    : QObject(parent)
{
}

void NetWallet::withWallet(const QString &appId, const std::function<void(int)> &then)
{
    const QDBusMessage name = call(u"networkWallet"_s, {});
    if (name.type() != QDBusMessage::ReplyMessage || name.arguments().isEmpty()) {
        Q_EMIT done(false, name.errorMessage());
        return;
    }
    QDBusMessage open = QDBusMessage::createMethodCall(service, path, iface, u"open"_s);
    open.setArguments({name.arguments().first().toString(), qlonglong(0), appId});
    // the wallet may ask for its password first: no short time limit
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(open, 300000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, then](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        const int handle = reply.arguments().isEmpty() ? -1 : reply.arguments().first().toInt();
        if (reply.type() != QDBusMessage::ReplyMessage || handle < 0) {
            Q_EMIT done(false, reply.errorMessage());
            return;
        }
        then(handle);
    });
}

void NetWallet::setPassword(const QString &folder, const QString &key, const QString &password)
{
    withWallet(folder, [this, folder, key, password](int handle) {
        const QDBusMessage r = call(u"writePassword"_s, {handle, folder, key, password, folder});
        const bool ok = r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() && r.arguments().first().toInt() == 0;
        Q_EMIT done(ok, r.errorMessage());
    });
}

void NetWallet::removePassword(const QString &folder, const QString &key)
{
    withWallet(folder, [this, folder, key](int handle) {
        const QDBusMessage r = call(u"removeEntry"_s, {handle, folder, key, folder});
        Q_EMIT done(r.type() == QDBusMessage::ReplyMessage, r.errorMessage());
    });
}
