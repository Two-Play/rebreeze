/*
    Passwords in KDE's wallet the way QtKeychain keeps them (network
    wallet, folder = service, entry = key), so programs that read them
    with QtKeychain find them: the users of KRdp (service "KRDP", key =
    user name), which the remote desktop page adds and removes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <functional>

class NetWallet : public QObject
{
    Q_OBJECT
public:
    explicit NetWallet(QObject *parent = nullptr);

    // asynchronous (opening the wallet may ask for its password);
    // done(ok, message) afterwards
    Q_INVOKABLE void setPassword(const QString &service, const QString &key, const QString &password);
    Q_INVOKABLE void removePassword(const QString &service, const QString &key);

Q_SIGNALS:
    void done(bool ok, const QString &message);

private:
    // opens the network wallet and runs then(handle) with it
    void withWallet(const QString &appId, const std::function<void(int)> &then);
};
