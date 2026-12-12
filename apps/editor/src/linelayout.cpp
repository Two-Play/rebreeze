/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "linelayout.h"

#include <QTextBlock>
#include <QTextDocument>
#include <QTextLayout>

LineLayout::LineLayout(QTextDocument *document)
    : QAbstractTextDocumentLayout(document)
{
}

QSizeF LineLayout::documentSize() const
{
    return QSizeF(m_maxWidth, document()->lineCount());
}

QRectF LineLayout::frameBoundingRect(QTextFrame *) const
{
    return QRectF(0, 0, std::max(m_width, m_maxWidth), qreal(INT_MAX));
}

QRectF LineLayout::blockBoundingRect(const QTextBlock &block) const
{
    if (!block.isValid()) return {};
    ensureLayout(block);
    return QRectF(0, 0, std::max(m_width, m_maxWidth), block.lineCount() * m_lineHeight);
}

void LineLayout::ensureLayout(const QTextBlock &block) const
{
    if (block.isValid() && block.layout()->lineCount() == 0) const_cast<LineLayout *>(this)->layoutBlock(block);
}

void LineLayout::setTextWidth(qreal width)
{
    m_width = width;
    m_maxWidth = 0;
    relayout();
}

void LineLayout::setLineHeight(qreal height)
{
    if (height > 0) m_lineHeight = height;
}

void LineLayout::relayout()
{
    for (QTextBlock b = document()->firstBlock(); b.isValid(); b = b.next()) {
        b.clearLayout();
        b.setLineCount(b.isVisible() ? 1 : 0);
    }
    m_maxWidth = 0;
    Q_EMIT documentSizeChanged(documentSize());
    Q_EMIT update();
}

void LineLayout::layoutBlock(const QTextBlock &block)
{
    QTextLayout *tl = block.layout();
    tl->setTextOption(document()->defaultTextOption());
    tl->setFont(document()->defaultFont());
    const qreal available = m_width > 0 ? m_width : qreal(INT_MAX);
    qreal widest = 0;
    int n = 0;
    tl->beginLayout();
    for (;;) {
        QTextLine line = tl->createLine();
        if (!line.isValid()) break;
        line.setLeadingIncluded(true);
        line.setLineWidth(available);
        // every line equally high, also with taller fallback glyphs
        line.setPosition(QPointF(0, n * m_lineHeight));
        widest = std::max(widest, line.naturalTextWidth());
        ++n;
    }
    tl->endLayout();
    const int before = document()->lineCount();
    const_cast<QTextBlock &>(block).setLineCount(block.isVisible() ? tl->lineCount() : 0);
    bool sizeChanged = before != document()->lineCount();
    if (widest > m_maxWidth) {
        m_maxWidth = widest;
        sizeChanged = true;
    }
    if (sizeChanged) Q_EMIT documentSizeChanged(documentSize());
}

void LineLayout::documentChanged(int from, int charsRemoved, int charsAdded)
{
    QTextDocument *doc = document();
    const int newBlockCount = doc->blockCount();
    const QTextBlock first = doc->findBlock(from);
    const QTextBlock last = doc->findBlock(std::max(0, from + charsRemoved + charsAdded - 1));
    bool visibilityChanged = false;

    if (first == last && newBlockCount == m_blockCount) {
        // a change within one line
        if (first.isValid()) {
            const int lines = first.lineCount();
            first.layout()->clearLayout();
            layoutBlock(first);
            if (first.lineCount() == lines) {
                Q_EMIT updateBlock(first);
                return;
            }
        }
    } else {
        QTextBlock b = first;
        while (b.isValid()) {
            b.clearLayout();
            if (b.isVisible() ? b.lineCount() == 0 : b.lineCount() > 0) {
                visibilityChanged = true;
                b.setLineCount(b.isVisible() ? 1 : 0);
            }
            if (b == last) break;
            b = b.next();
        }
    }
    if (newBlockCount != m_blockCount || visibilityChanged) {
        m_blockCount = newBlockCount;
        Q_EMIT documentSizeChanged(documentSize());
    }
    Q_EMIT update(QRectF(0., 0., 1000000000., 1000000000.));
}
