/*
    The layout of a plain text document, line by line, as plain text editors
    need it: each paragraph is a line (or several, wrapped at textWidth), all
    of the same height, and a paragraph is laid out only when it is asked for
    (when it comes into view). Hidden paragraphs (folded) take no lines.

    Like Qt's QPlainTextDocumentLayout, whose width can only be set by
    QPlainTextEdit.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QAbstractTextDocumentLayout>

class LineLayout : public QAbstractTextDocumentLayout
{
    Q_OBJECT
public:
    explicit LineLayout(QTextDocument *document);

    void draw(QPainter *, const PaintContext &) override { }
    int hitTest(const QPointF &, Qt::HitTestAccuracy) const override { return -1; }
    int pageCount() const override { return 1; }
    // width: the longest line laid out so far; height: in lines
    QSizeF documentSize() const override;
    QRectF frameBoundingRect(QTextFrame *) const override;
    QRectF blockBoundingRect(const QTextBlock &block) const override;

    // 0: no wrapping
    void setTextWidth(qreal width);
    qreal textWidth() const { return m_width; }
    void setLineHeight(qreal height);
    qreal lineHeight() const { return m_lineHeight; }
    // lays out a paragraph if it is not yet
    void ensureLayout(const QTextBlock &block) const;
    // every paragraph laid out anew (font, tabs or wrapping changed)
    void relayout();

protected:
    void documentChanged(int from, int charsRemoved, int charsAdded) override;

private:
    void layoutBlock(const QTextBlock &block);

    qreal m_width = 0;
    qreal m_lineHeight = 16;
    qreal m_maxWidth = 0;
    int m_blockCount = 1;
};
