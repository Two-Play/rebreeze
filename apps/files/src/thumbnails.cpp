/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "thumbnails.h"

#include <KConfigGroup>
#include <KFileItem>
#include <KIO/PreviewJob>
#include <KSharedConfig>

#include <QCoreApplication>
#include <QPixmap>

using namespace Qt::StringLiterals;

// what a file without preview gets: one transparent pixel (FileIcon then
// keeps showing the icon); an error would be printed by every Image
static QImage noPreview()
{
    QImage img(1, 1, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    return img;
}

QQuickTextureFactory *ThumbResponse::textureFactory() const
{
    return QQuickTextureFactory::textureFactoryForImage(m_image);
}

void ThumbResponse::finish(const QImage &image, const QString &error)
{
    m_image = image;
    m_error = error;
    Q_EMIT finished();
}

Thumbnailer *Thumbnailer::self()
{
    static Thumbnailer *t = new Thumbnailer;
    return t;
}

Thumbnailer::Thumbnailer()
{
    m_timer.setSingleShot(true);
    m_timer.setInterval(25);
    connect(&m_timer, &QTimer::timeout, this, &Thumbnailer::flush);
    // the previews chosen in Dolphin's settings, else KIO's defaults
    const KConfigGroup g = KSharedConfig::openConfig(u"dolphinrc"_s)->group(u"PreviewSettings"_s);
    m_plugins = g.readEntry("Plugins", KIO::PreviewJob::defaultPlugins());
}

void Thumbnailer::request(const QUrl &url, int size, ThumbResponse *response)
{
    m_queue.append({url, size, response});
    if (!m_timer.isActive()) m_timer.start();
}

void Thumbnailer::flush()
{
    // one job per size, at most 64 items each
    QHash<int, QList<Pending>> bySize;
    for (const Pending &p : std::as_const(m_queue)) {
        if (p.response) bySize[p.size].append(p);
    }
    m_queue.clear();
    for (auto it = bySize.begin(); it != bySize.end(); ++it) {
        const int size = it.key();
        QList<Pending> all = it.value();
        while (!all.isEmpty()) {
            const QList<Pending> batch = all.mid(0, 64);
            all.remove(0, std::min<qsizetype>(64, all.size()));
            KFileItemList items;
            auto waiting = std::make_shared<QMultiHash<QUrl, QPointer<ThumbResponse>>>();
            for (const Pending &p : batch) {
                if (!waiting->contains(p.url)) items.append(KFileItem(p.url));
                waiting->insert(p.url, p.response);
            }
            KIO::PreviewJob *job = KIO::filePreview(items, QSize(size, size), &m_plugins);
            job->setScaleType(KIO::PreviewJob::ScaledAndCached);
            connect(job, &KIO::PreviewJob::gotPreview, this, [waiting](const KFileItem &item, const QPixmap &pix) {
                const QImage img = pix.toImage();
                for (const auto &r : waiting->values(item.url())) {
                    if (r) r->finish(img, {});
                }
                waiting->remove(item.url());
            });
            connect(job, &KIO::PreviewJob::failed, this, [waiting](const KFileItem &item) {
                for (const auto &r : waiting->values(item.url())) {
                    if (r) r->finish(noPreview(), {});
                }
                waiting->remove(item.url());
            });
            connect(job, &KJob::result, this, [waiting] {
                for (const auto &r : std::as_const(*waiting)) {
                    if (r) r->finish(noPreview(), {});
                }
                waiting->clear();
            });
        }
    }
}

QQuickImageResponse *ThumbProvider::requestImageResponse(const QString &id, const QSize &requestedSize)
{
    auto *response = new ThumbResponse;
    // <percent-encoded url>@<modification time>, the time only refreshes the cache
    const QString enc = id.section(u'@', 0, -2).isEmpty() ? id : id.section(u'@', 0, -2);
    const QUrl url(QUrl::fromPercentEncoding(enc.toUtf8()));
    if (!url.isValid() || url.isEmpty()) {
        QMetaObject::invokeMethod(response, [response] { response->finish(noPreview(), {}); }, Qt::QueuedConnection);
        return response;
    }
    int size = std::max(requestedSize.width(), requestedSize.height());
    // a few fixed sizes, so the cache in ~/.cache/thumbnails is used
    size = size <= 128 ? 128 : size <= 256 ? 256 : 512;
    QPointer<ThumbResponse> guard(response);
    QMetaObject::invokeMethod(Thumbnailer::self(), [url, size, guard] {
        if (guard) Thumbnailer::self()->request(url, size, guard);
    }, Qt::QueuedConnection);
    return response;
}
