/*
    A waveform as rounded bars: the whole recording (played part, a
    selection, markers) or, live, the newest peaks flowing in from the
    right.

    Waveform { peaks: Library.peaks(path); duration: player.duration; position: player.position }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QColor>
#include <QQuickPaintedItem>
#include <QVariant>

class Waveform : public QQuickPaintedItem
{
    Q_OBJECT
    // one peak (0 … 255) per 50 ms
    Q_PROPERTY(QByteArray peaks READ peaks WRITE setPeaks NOTIFY changed)
    // newest peaks on the right, a fixed width per peak
    Q_PROPERTY(bool live READ live WRITE setLive NOTIFY changed)
    Q_PROPERTY(qint64 duration READ duration WRITE setDuration NOTIFY changed)
    Q_PROPERTY(qint64 position READ position WRITE setPosition NOTIFY changed)
    // ms; selectionEnd <= selectionStart: none
    Q_PROPERTY(qint64 selectionStart READ selectionStart WRITE setSelectionStart NOTIFY changed)
    Q_PROPERTY(qint64 selectionEnd READ selectionEnd WRITE setSelectionEnd NOTIFY changed)
    // the selection is what goes away (cut) instead of what stays (trim)
    Q_PROPERTY(bool selectionRemoves READ selectionRemoves WRITE setSelectionRemoves NOTIFY changed)
    Q_PROPERTY(QVariantList markers READ markers WRITE setMarkers NOTIFY changed)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY changed)
    Q_PROPERTY(QColor playedColor READ playedColor WRITE setPlayedColor NOTIFY changed)
    Q_PROPERTY(QColor selectionColor READ selectionColor WRITE setSelectionColor NOTIFY changed)
    Q_PROPERTY(QColor markerColor READ markerColor WRITE setMarkerColor NOTIFY changed)
    Q_PROPERTY(qreal barWidth READ barWidth WRITE setBarWidth NOTIFY changed)

public:
    explicit Waveform(QQuickItem *parent = nullptr);

    void paint(QPainter *painter) override;

    QByteArray peaks() const { return m_peaks; }
    void setPeaks(const QByteArray &v);
    bool live() const { return m_live; }
    void setLive(bool v);
    qint64 duration() const { return m_duration; }
    void setDuration(qint64 v);
    qint64 position() const { return m_position; }
    void setPosition(qint64 v);
    qint64 selectionStart() const { return m_selStart; }
    void setSelectionStart(qint64 v);
    qint64 selectionEnd() const { return m_selEnd; }
    void setSelectionEnd(qint64 v);
    bool selectionRemoves() const { return m_selRemoves; }
    void setSelectionRemoves(bool v);
    QVariantList markers() const { return m_markers; }
    void setMarkers(const QVariantList &v);
    QColor color() const { return m_color; }
    void setColor(const QColor &v);
    QColor playedColor() const { return m_played; }
    void setPlayedColor(const QColor &v);
    QColor selectionColor() const { return m_selection; }
    void setSelectionColor(const QColor &v);
    QColor markerColor() const { return m_marker; }
    void setMarkerColor(const QColor &v);
    qreal barWidth() const { return m_barWidth; }
    void setBarWidth(qreal v);

    // the time at an x position, and back
    Q_INVOKABLE qint64 timeAt(qreal x) const;
    Q_INVOKABLE qreal xAt(qint64 ms) const;

Q_SIGNALS:
    void changed();

private:
    QByteArray m_peaks;
    bool m_live = false;
    qint64 m_duration = 0;
    qint64 m_position = 0;
    qint64 m_selStart = 0;
    qint64 m_selEnd = 0;
    bool m_selRemoves = false;
    QVariantList m_markers;
    QColor m_color = Qt::gray;
    QColor m_played = Qt::blue;
    QColor m_selection = QColor(0, 0, 255, 40);
    QColor m_marker = Qt::red;
    qreal m_barWidth = 3;
};
