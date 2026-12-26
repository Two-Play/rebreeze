/*
    No network for a QML engine: rich text, Markdown and Image load remote
    pictures by themselves, which an app that shows the user's own notes or
    files must not do. Only local and built-in addresses (file, qrc, data)
    get through; everything else fails like an unknown address.

        QQmlApplicationEngine qml;
        OfflineFactory offline;                       // must outlive the engine
        qml.setNetworkAccessManagerFactory(&offline);

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "rebreezeui_export.h"

#include <QQmlNetworkAccessManagerFactory>

class REBREEZEUI_EXPORT OfflineFactory : public QQmlNetworkAccessManagerFactory
{
public:
    QNetworkAccessManager *create(QObject *parent) override;
};
