/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "waveform.h"
#include "meter.h"

#include <QPainter>
#include <QPainterPath>

#include <algorithm>
#include <cmath>

Waveform::Waveform(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAntialiasing(true);
    connect(this, &Waveform::changed, this, [this] { update(); });
}

#define SETTER(name, member, type)                                                                                                                   \
    void Waveform::name(type v)                                                                                                                      \
    {                                                                                                                                                \
        if (member == v) return;                                                                                                                     \
        member = v;                                                                                                                                  \
        Q_EMIT changed();                                                                                                                            \
    }
SETTER(setPeaks, m_peaks, const QByteArray &)
SETTER(setLive, m_live, bool)
SETTER(setDuration, m_duration, qint64)
SETTER(setPosition, m_position, qint64)
SETTER(setSelectionStart, m_selStart, qint64)
SETTER(setSelectionEnd, m_selEnd, qint64)
SETTER(setSelectionRemoves, m_selRemoves, bool)
SETTER(setMarkers, m_markers, const QVariantList &)
SETTER(setColor, m_color, const QColor &)
SETTER(setPlayedColor, m_played, const QColor &)
SETTER(setSelectionColor, m_selection, const QColor &)
SETTER(setMarkerColor, m_marker, const QColor &)
SETTER(setBarWidth, m_barWidth, qreal)
#undef SETTER

qint64 Waveform::timeAt(qreal x) const
{
    if (width() <= 0 || m_duration <= 0) return 0;
    return std::clamp<qint64>(qint64(x / width() * m_duration), 0, m_duration);
}

qreal Waveform::xAt(qint64 ms) const
{
    if (m_duration <= 0) return 0;
    return std::clamp(qreal(ms) / m_duration, 0.0, 1.0) * width();
}

void Waveform::paint(QPainter *p)
{
    const qreal w = width();
    const qreal h = height();
    if (w <= 0 || h <= 0) return;
    const qreal gap = std::max(1.0, m_barWidth * 0.66);
    const qreal step = m_barWidth + gap;
    const int count = std::max(1, int((w + gap) / step));
    const qreal mid = h / 2;
    const qreal minBar = std::max(2.0, m_barWidth * 0.66);
    p->setPen(Qt::NoPen);

    const bool selection = !m_live && m_selEnd > m_selStart && m_duration > 0;
    if (selection) {
        const qreal a = xAt(m_selStart);
        const qreal b = xAt(m_selEnd);
        p->setBrush(m_selection);
        if (m_selRemoves) {
            p->drawRoundedRect(QRectF(a, 0, b - a, h), 4, 4);
        } else {
            // trimming: what goes away is shaded, outside the selection
            p->drawRect(QRectF(0, 0, a, h));
            p->drawRect(QRectF(b, 0, w - b, h));
        }
    }

    // the peak of each bar
    QList<int> values(count, 0);
    const int n = m_peaks.size();
    const auto *data = reinterpret_cast<const uchar *>(m_peaks.constData());
    if (m_live) {
        // one peak per bar, newest on the right
        for (int i = 0; i < count; ++i) {
            const int src = n - count + i;
            values[i] = src >= 0 && src < n ? data[src] : 0;
        }
    } else if (n > 0) {
        // the recording's length may differ a little from the peaks'
        const qreal total = m_duration > 0 ? std::max<qreal>(n, m_duration / qreal(Meter::kBinMs)) : n;
        for (int i = 0; i < count; ++i) {
            const int a = int(i * total / count);
            const int b = std::max(a + 1, int((i + 1) * total / count));
            int v = 0;
            for (int j = a; j < b && j < n; ++j) v = std::max(v, int(data[j]));
            values[i] = v;
        }
    }

    const qreal playedX = !m_live && m_duration > 0 ? xAt(m_position) : -1;
    for (int i = 0; i < count; ++i) {
        const qreal x = i * step;
        const qreal bh = std::max(minBar, values[i] / 255.0 * (h - 2));
        const QRectF r(x, mid - bh / 2, m_barWidth, bh);
        QColor c = x + m_barWidth / 2 <= playedX ? m_played : m_color;
        if (m_live) c = m_played;
        if (selection) {
            const qint64 t = timeAt(x + m_barWidth / 2);
            const bool inside = t >= m_selStart && t <= m_selEnd;
            if (inside == m_selRemoves) c.setAlphaF(c.alphaF() * 0.35);
        }
        p->setBrush(c);
        p->drawRoundedRect(r, m_barWidth / 2, m_barWidth / 2);
    }

    // markers: a thin line with a dot on top
    if (!m_live && m_duration > 0) {
        p->setBrush(m_marker);
        for (const QVariant &m : std::as_const(m_markers)) {
            const qreal x = xAt(m.toLongLong());
            p->drawRect(QRectF(x - 0.75, 4, 1.5, h - 4));
            p->drawEllipse(QPointF(x, 4), 3.5, 3.5);
        }
    }
}
