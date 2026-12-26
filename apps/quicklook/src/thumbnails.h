/*
    image://thumb/<url>@<mtime>: previews of pictures, videos, documents
    through KIO's thumbnailers (the same ones and the same cache as
    Dolphin). Requests that come in together are made in one job.
    The same as in the file manager (apps/files), but with every
    thumbnailer that is installed: the quick preview shows what it can.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QPointer>
#include <QQuickAsyncImageProvider>
#include <QTimer>
#include <QUrl>

class ThumbResponse : public QQuickImageResponse
{
    Q_OBJECT
public:
    QQuickTextureFactory *textureFactory() const override;
    QString errorString() const override { return m_error; }
    void finish(const QImage &image, const QString &error);

private:
    QImage m_image;
    QString m_error;
};

class Thumbnailer : public QObject
{
    Q_OBJECT
public:
    static Thumbnailer *self();
    // main thread only
    void request(const QUrl &url, int size, ThumbResponse *response);

private:
    void flush();
    struct Pending {
        QUrl url;
        int size;
        QPointer<ThumbResponse> response;
    };
    QList<Pending> m_queue;
    QTimer m_timer;
    QStringList m_plugins;
    Thumbnailer();
};

class ThumbProvider : public QQuickAsyncImageProvider
{
public:
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;
};
