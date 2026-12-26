/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "offline.h"

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>

using namespace Qt::StringLiterals;

namespace
{
class OfflineAccessManager : public QNetworkAccessManager
{
public:
    using QNetworkAccessManager::QNetworkAccessManager;

protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *body) override
    {
        const QString scheme = request.url().scheme();
        if (scheme == u"file" || scheme == u"qrc" || scheme == u"data") return QNetworkAccessManager::createRequest(op, request, body);
        QNetworkRequest blocked(request);
        blocked.setUrl(QUrl(u"blocked:/"_s));
        return QNetworkAccessManager::createRequest(op, blocked, body);
    }
};
}

QNetworkAccessManager *OfflineFactory::create(QObject *parent)
{
    return new OfflineAccessManager(parent);
}
