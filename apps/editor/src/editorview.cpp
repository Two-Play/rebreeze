/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "editorview.h"
#include "linelayout.h"

#include <QAbstractTextDocumentLayout>
#include <QClipboard>
#include <QCollator>
#include <QCursor>
#include <QDateTime>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QInputMethod>
#include <QPainter>
#include <QPainterPath>
#include <QStyleHints>
#include <QTextBlock>
#include <QTextDocument>
#include <QTextLayout>

#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

namespace
{
// below this many characters a wrapped document is laid out at once, so
// the scroll bar knows its true length
constexpr int kFullLayoutChars = 400000;
// at most this many matches are shown or marked
constexpr int kMaxMatches = 200000;
// how far the partner of a bracket is looked for
constexpr int kBracketBlocks = 4000;

bool isWordChar(QChar c)
{
    return c.isLetterOrNumber() || c == u'_';
}

QString leadingWhitespace(const QString &s)
{
    int i = 0;
    while (i < s.size() && (s[i] == u' ' || s[i] == u'\t')) ++i;
    return s.left(i);
}
}

EditorView::EditorView(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setFlag(ItemAcceptsInputMethod, true);
    setFlag(ItemIsFocusScope, false);
    setActiveFocusOnTab(true);
    setAcceptedMouseButtons(Qt::LeftButton | Qt::RightButton | Qt::MiddleButton);
    setAcceptHoverEvents(true);
    setCursor(Qt::IBeamCursor);
    setAntialiasing(true);

    m_blink.setInterval(std::max(250, QGuiApplication::styleHints()->cursorFlashTime() / 2));
    connect(&m_blink, &QTimer::timeout, this, [this] {
        m_caretOn = !m_caretOn;
        update();
    });
    m_autoScroll.setInterval(40);
    connect(&m_autoScroll, &QTimer::timeout, this, &EditorView::autoScrollStep);
    connect(this, &EditorView::colorsChanged, this, [this] { update(); });
    connect(this, &EditorView::optionsChanged, this, [this] { update(); });
    applyFont();
}

EditorView::~EditorView() = default;

QTextDocument *EditorView::doc() const
{
    return m_document ? m_document->textDocument() : nullptr;
}

void EditorView::setDocument(Document *d)
{
    if (m_document == d) return;
    if (m_document) {
        disconnect(m_document, nullptr, this, nullptr);
        if (auto *td = m_document->textDocument()) {
            disconnect(td, nullptr, this, nullptr);
            if (td->documentLayout()) disconnect(td->documentLayout(), nullptr, this, nullptr);
        }
    }
    m_document = d;
    m_findHits.clear();
    m_marks.clear();
    m_textCacheValid = false;
    m_columnMode = false;
    if (QTextDocument *td = doc()) {
        m_cursor = QTextCursor(td);
        connect(td, &QTextDocument::contentsChange, this, &EditorView::onContentsChange);
        connect(td, &QTextDocument::undoAvailable, this, &EditorView::undoStateChanged);
        connect(td, &QTextDocument::redoAvailable, this, &EditorView::undoStateChanged);
        connect(td, &QTextDocument::blockCountChanged, this, [this] {
            Q_EMIT contentSizeChanged();
        });
        auto *layout = td->documentLayout();
        connect(layout, &QAbstractTextDocumentLayout::update, this, [this] { update(); });
        connect(layout, &QAbstractTextDocumentLayout::updateBlock, this, [this] { update(); });
        connect(layout, &QAbstractTextDocumentLayout::documentSizeChanged, this, [this] { updateContentSize(); });
        connect(d, &Document::aboutToReload, this, [this] { m_reloadLine = m_cursor.blockNumber(); });
        connect(d, &Document::reloaded, this, [this] {
            // a new text: keep the line of the cursor, drop what pointed into the old one
            const int line = m_reloadLine;
            m_findHits.clear();
            m_marks.clear();
            m_columnMode = false;
            m_textCacheValid = false;
            m_maxChars = 0;
            for (QTextBlock b = doc()->firstBlock(); b.isValid(); b = b.next()) m_maxChars = std::max(m_maxChars, b.length());
            const QTextBlock b = doc()->findBlockByNumber(std::min(line, doc()->blockCount() - 1));
            m_cursor = QTextCursor(doc());
            m_cursor.setPosition(b.isValid() ? b.position() : 0);
            relayout();
            cursorMoved();
            Q_EMIT findChanged();
        });
        m_maxChars = 0;
        for (QTextBlock b = td->firstBlock(); b.isValid(); b = b.next()) m_maxChars = std::max(m_maxChars, b.length());
        applyFont();
    } else {
        m_cursor = QTextCursor();
    }
    m_contentX = m_contentY = 0;
    Q_EMIT documentChanged();
    Q_EMIT scrolled();
    Q_EMIT findChanged();
    cursorMoved();
    update();
}

// ---- look ---------------------------------------------------------------------

QFont EditorView::font() const
{
    QFont f(m_fontFamily);
    f.setStyleHint(QFont::Monospace);
    f.setFixedPitch(true);
    f.setPointSizeF(std::max(4.0, m_fontSize * m_zoom / 100.0));
    f.setKerning(false);
    return f;
}

void EditorView::applyFont()
{
    const QFont f = font();
    const QFontMetricsF fm(f);
    m_charWidth = fm.horizontalAdvance(u' ');
    if (m_charWidth <= 0) m_charWidth = fm.averageCharWidth();
    // the height of a laid-out line, as the plain text layout makes it
    QTextLayout probe(u"Xg"_s, f);
    probe.beginLayout();
    QTextLine line = probe.createLine();
    line.setLeadingIncluded(true);
    probe.endLayout();
    m_lineHeight = line.isValid() && line.height() > 0 ? line.height() : fm.lineSpacing();
    m_ascent = fm.ascent();
    if (QTextDocument *td = doc()) {
        td->setDocumentMargin(0);
        td->setDefaultFont(f);
    }
    applyTextOption();
}

void EditorView::applyTextOption()
{
    if (QTextDocument *td = doc()) {
        QTextOption opt = td->defaultTextOption();
        opt.setTabStopDistance(m_tabWidth * m_charWidth);
        opt.setWrapMode(m_wordWrap ? QTextOption::WrapAtWordBoundaryOrAnywhere : QTextOption::NoWrap);
        opt.setFlags({});
        td->setDefaultTextOption(opt);
    }
    relayout();
}

void EditorView::relayout()
{
    QTextDocument *td = doc();
    if (!td) return;
    if (auto *layout = qobject_cast<LineLayout *>(td->documentLayout())) {
        layout->setLineHeight(m_lineHeight);
        layout->setTextWidth(m_wordWrap ? std::max<qreal>(m_charWidth * 8, textAreaWidth() - m_charWidth) : 0);
        // short wrapped texts: every line laid out now, the scroll bar is exact
        if (m_wordWrap && td->characterCount() < kFullLayoutChars) {
            for (QTextBlock b = td->firstBlock(); b.isValid(); b = b.next())
                if (b.isVisible()) layout->ensureLayout(b);
        }
    }
    updateContentSize();
    Q_EMIT layoutChanged();
    update();
}

void EditorView::setFontFamily(const QString &f)
{
    if (m_fontFamily == f || f.isEmpty()) return;
    m_fontFamily = f;
    applyFont();
}

void EditorView::setFontSize(qreal s)
{
    if (qFuzzyCompare(m_fontSize, s) || s <= 0) return;
    m_fontSize = s;
    applyFont();
}

void EditorView::setZoom(int z)
{
    z = std::clamp(z, 30, 400);
    if (m_zoom == z) return;
    // keep the top line in place
    const qreal line = m_lineHeight > 0 ? m_contentY / m_lineHeight : 0;
    m_zoom = z;
    applyFont();
    setContentY(line * m_lineHeight);
}

void EditorView::setTabWidth(int w)
{
    w = std::clamp(w, 1, 16);
    if (m_tabWidth == w) return;
    m_tabWidth = w;
    applyTextOption();
    Q_EMIT cursorChanged();
}

void EditorView::setWordWrap(bool w)
{
    if (m_wordWrap == w) return;
    m_wordWrap = w;
    m_contentX = 0;
    applyTextOption();
    ensureCursorVisible();
}

void EditorView::setShowWhitespace(bool s)
{
    if (m_showWhitespace == s) return;
    m_showWhitespace = s;
    Q_EMIT optionsChanged();
}

void EditorView::setShowLineEndings(bool s)
{
    if (m_showLineEndings == s) return;
    m_showLineEndings = s;
    Q_EMIT optionsChanged();
}

void EditorView::setShowLineNumbers(bool s)
{
    if (m_showLineNumbers == s) return;
    m_showLineNumbers = s;
    relayout();
}

void EditorView::setFolding(bool f)
{
    if (m_folding == f) return;
    if (!f) unfoldAll();
    m_folding = f;
    relayout();
}

void EditorView::setOverwrite(bool o)
{
    if (m_overwrite == o) return;
    m_overwrite = o;
    Q_EMIT cursorChanged();
    update();
}

// ---- geometry -----------------------------------------------------------------

qreal EditorView::gutterWidth() const
{
    qreal w = 0;
    if (m_showLineNumbers) {
        const int lines = doc() ? doc()->blockCount() : 1;
        const int digits = std::max(3, int(QString::number(lines).size()));
        w += digits * m_charWidth + m_charWidth * 1.5;
    }
    if (m_folding) w += m_lineHeight * 0.9;
    return w > 0 ? std::ceil(w + m_charWidth * 0.5) : 0;
}

qreal EditorView::textLeft() const
{
    return gutterWidth() + std::round(m_charWidth * 0.6);
}

qreal EditorView::textAreaWidth() const
{
    return std::max<qreal>(0, width() - textLeft());
}

qreal EditorView::contentHeight() const
{
    if (!doc()) return 0;
    // the last line may scroll up to the top third of the view
    return doc()->lineCount() * m_lineHeight + std::max<qreal>(0, height() * 0.66 - m_lineHeight);
}

qreal EditorView::contentWidth() const
{
    if (m_wordWrap || !doc()) return textAreaWidth();
    auto *layout = doc()->documentLayout();
    const qreal laidOut = layout ? layout->documentSize().width() : 0;
    return std::max(laidOut, m_maxChars * m_charWidth) + m_charWidth * 4;
}

void EditorView::updateContentSize()
{
    setContentY(m_contentY);
    setContentX(m_contentX);
    Q_EMIT contentSizeChanged();
    update();
}

void EditorView::setContentY(qreal y)
{
    y = std::clamp(y, 0.0, std::max(0.0, contentHeight() - height()));
    if (qFuzzyCompare(y + 1, m_contentY + 1)) return;
    m_contentY = y;
    Q_EMIT scrolled();
    update();
}

void EditorView::setContentX(qreal x)
{
    x = m_wordWrap ? 0 : std::clamp(x, 0.0, std::max(0.0, contentWidth() - textAreaWidth()));
    if (qFuzzyCompare(x + 1, m_contentX + 1)) return;
    m_contentX = x;
    Q_EMIT scrolled();
    update();
}

void EditorView::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickPaintedItem::geometryChange(newGeometry, oldGeometry);
    if (newGeometry.width() != oldGeometry.width() && m_wordWrap) relayout();
    else updateContentSize();
}

void EditorView::ensureLayout(const QTextBlock &block) const
{
    if (block.isValid() && block.isVisible() && doc())
        if (auto *layout = qobject_cast<LineLayout *>(doc()->documentLayout())) layout->ensureLayout(block);
}

qreal EditorView::blockTop(const QTextBlock &block) const
{
    return block.firstLineNumber() * m_lineHeight;
}

// the caret's rectangle in content coordinates (x from the text's left edge)
QRectF EditorView::rectForPosition(int position) const
{
    if (!doc()) return {};
    QTextBlock block = doc()->findBlock(position);
    if (!block.isValid()) block = doc()->lastBlock();
    ensureLayout(block);
    QTextLayout *layout = block.layout();
    const int rel = std::clamp(position - block.position(), 0, block.length() - 1);
    QTextLine line = layout->lineForTextPosition(rel);
    if (!line.isValid()) line = layout->lineAt(std::max(0, layout->lineCount() - 1));
    if (!line.isValid()) return QRectF(0, blockTop(block), 1, m_lineHeight);
    const qreal x = line.cursorToX(rel);
    return QRectF(x, blockTop(block) + line.lineNumber() * m_lineHeight, 1, m_lineHeight);
}

QRectF EditorView::cursorRectangle() const
{
    const QRectF r = rectForPosition(m_cursor.position());
    return r.translated(textLeft() - m_contentX, -m_contentY);
}

int EditorView::hitTest(QPointF p, bool *pastEnd) const
{
    if (!doc()) return 0;
    const qreal y = p.y() + m_contentY;
    const int visualLine = std::max(0, int(std::floor(y / m_lineHeight)));
    if (pastEnd) *pastEnd = false;
    if (visualLine >= doc()->lineCount()) {
        if (pastEnd) *pastEnd = true;
        QTextBlock last = doc()->lastBlock();
        while (last.isValid() && !last.isVisible()) last = last.previous();
        if (!last.isValid()) return doc()->characterCount() - 1;
        ensureLayout(last);
        QTextLine line = last.layout()->lineAt(last.layout()->lineCount() - 1);
        return last.position() + (line.isValid() ? line.xToCursor(p.x() - textLeft() + m_contentX) : last.length() - 1);
    }
    QTextBlock block = doc()->findBlockByLineNumber(visualLine);
    if (!block.isValid()) return doc()->characterCount() - 1;
    ensureLayout(block);
    const int lineInBlock = std::clamp(visualLine - block.firstLineNumber(), 0, std::max(0, block.layout()->lineCount() - 1));
    QTextLine line = block.layout()->lineAt(lineInBlock);
    if (!line.isValid()) return block.position();
    return block.position() + line.xToCursor(p.x() - textLeft() + m_contentX);
}

int EditorView::positionAt(qreal x, qreal y) const
{
    return hitTest(QPointF(x, y));
}

// ---- painting -----------------------------------------------------------------

void EditorView::paint(QPainter *p)
{
    const qreal w = width(), h = height();
    p->fillRect(QRectF(0, 0, w, h), m_backgroundColor);
    QTextDocument *td = doc();
    if (!td) return;

    const qreal lh = m_lineHeight;
    const qreal gw = gutterWidth();
    const qreal left = textLeft() - m_contentX;
    const int firstLine = std::max(0, int(std::floor(m_contentY / lh)));
    QTextBlock block = td->findBlockByLineNumber(std::min(firstLine, std::max(0, td->lineCount() - 1)));
    while (block.isValid() && !block.isVisible()) block = block.next();

    const QTextBlock cursorBlock = m_cursor.block();
    const int selStart = m_cursor.selectionStart();
    const int selEnd = m_cursor.selectionEnd();
    const bool focused = hasActiveFocus();
    const QList<QPair<int, int>> colRanges = m_columnMode ? columnRanges() : QList<QPair<int, int>>();
    const int colFirst = std::min(m_colAnchorLine, m_colCursorLine);

    QFont small = font();
    small.setPointSizeF(std::max(4.0, small.pointSizeF() * 0.72));
    const QFontMetricsF smallFm(small);

    struct Visible {
        QTextBlock block;
        qreal y;
    };
    QList<Visible> visible;

    // the text area, clipped right of the line numbers
    p->save();
    p->setClipRect(QRectF(gw, 0, w - gw, h));
    qreal y = block.isValid() ? blockTop(block) - m_contentY : 0;
    while (block.isValid() && y < h) {
        if (!block.isVisible()) {
            block = block.next();
            continue;
        }
        ensureLayout(block);
        QTextLayout *layout = block.layout();
        const int lines = std::max(1, layout->lineCount());
        const qreal bh = lines * lh;
        const int bpos = block.position();
        const int bend = bpos + block.length();     // includes the line end
        visible.append({block, y});

        // the current line
        if (m_highlightCurrentLine && block == cursorBlock && !m_columnMode)
            p->fillRect(QRectF(gw, y, w - gw, bh), m_currentLineColor);

        auto fillRange = [&](int a, int b, const QColor &color, bool lineEnd) {
            for (int i = 0; i < layout->lineCount(); ++i) {
                QTextLine line = layout->lineAt(i);
                const int ls = bpos + line.textStart();
                const int le = ls + line.textLength();
                const int s = std::max(a, ls), e = std::min(b, le);
                const bool last = i == layout->lineCount() - 1;
                if (s > e || (s == e && !(lineEnd && last && b > le))) continue;
                const qreal x1 = line.cursorToX(s - bpos);
                qreal x2 = line.cursorToX(e - bpos);
                if (lineEnd && last && b > le) x2 += m_charWidth * 0.6;
                p->fillRect(QRectF(left + x1, y + i * lh, std::max<qreal>(x2 - x1, 1), lh), color);
            }
        };
        auto fillRanges = [&](const QList<Range> &ranges, const QColor &color) {
            if (ranges.isEmpty()) return;
            auto it = std::lower_bound(ranges.begin(), ranges.end(), bpos, [](const Range &r, int pos) { return r.start + r.length < pos; });
            for (; it != ranges.end() && it->start < bend; ++it) fillRange(it->start, it->start + std::max(1, it->length), color, false);
        };
        fillRanges(m_marks, m_markColor);
        fillRanges(m_findHits, m_findColor);

        // the selection
        if (m_columnMode) {
            const int idx = block.blockNumber() - colFirst;
            if (idx >= 0 && idx < colRanges.size()) {
                const auto &r = colRanges[idx];
                QTextLine line = layout->lineAt(0);
                const qreal x1 = std::min(m_colAnchorX, m_colCursorX), x2 = std::max(m_colAnchorX, m_colCursorX);
                Q_UNUSED(r);
                if (x2 > x1) p->fillRect(QRectF(left + x1, y, x2 - x1, lh), m_selectionColor);
                if (focused && m_caretOn && line.isValid()) p->fillRect(QRectF(left + m_colCursorX, y, 2, lh), m_caretColor);
            }
        } else if (selStart != selEnd && selEnd >= bpos && selStart < bend) {
            fillRange(selStart, selEnd, m_selectionColor, selEnd >= bend);
        }

        // brackets
        auto boxAt = [&](int pos, const QColor &c) {
            if (pos < bpos || pos >= bend - 1) return;
            QTextLine line = layout->lineForTextPosition(pos - bpos);
            if (!line.isValid()) return;
            const qreal x1 = line.cursorToX(pos - bpos), x2 = line.cursorToX(pos - bpos + 1);
            const QRectF r(left + x1 + 0.5, y + line.lineNumber() * lh + 0.5, std::max<qreal>(x2 - x1, 2) - 1, lh - 1);
            QColor fill = c;
            fill.setAlphaF(0.22);
            p->fillRect(r, fill);
            p->setPen(QPen(c, 1));
            p->drawRect(r);
        };
        if (m_bracketA >= 0) boxAt(m_bracketA, m_bracketBad ? m_badBracketColor : m_bracketColor);
        if (m_bracketB >= 0) boxAt(m_bracketB, m_bracketColor);

        // the text, in the colours of the highlighter
        if (!m_preedit.isEmpty() && block == cursorBlock) layout->setPreeditArea(m_cursor.position() - bpos, m_preedit);
        p->setPen(m_textColor);
        // the clip is in painter coordinates: only what is in view
        layout->draw(p, QPointF(left, y), {}, QRectF(gw, y, w - gw, bh + 1));
        if (!m_preedit.isEmpty() && block == cursorBlock) layout->setPreeditArea(-1, QString());

        // spaces as dots and tabs as arrows, in view only
        if (m_showWhitespace) {
            const QString text = block.text();
            p->setPen(QPen(m_whitespaceColor, std::max<qreal>(1, lh / 14)));
            for (int i = 0; i < layout->lineCount(); ++i) {
                QTextLine line = layout->lineAt(i);
                int from = line.textStart(), to = line.textStart() + line.textLength();
                if (!m_wordWrap) {
                    from = std::max(from, line.xToCursor(m_contentX - m_charWidth));
                    to = std::min(to, line.xToCursor(m_contentX + w) + 1);
                }
                for (int c = from; c < to && c < text.size(); ++c) {
                    const QChar ch = text[c];
                    if (ch != u' ' && ch != u'\t') continue;
                    const qreal x1 = left + line.cursorToX(c), x2 = left + line.cursorToX(c + 1);
                    const qreal cy = y + i * lh + lh / 2;
                    if (ch == u' ') {
                        const qreal d = std::max<qreal>(1.6, lh / 9);
                        p->setBrush(m_whitespaceColor);
                        p->setPen(Qt::NoPen);
                        p->drawEllipse(QPointF((x1 + x2) / 2, cy), d / 2, d / 2);
                        p->setPen(QPen(m_whitespaceColor, std::max<qreal>(1, lh / 14)));
                        p->setBrush(Qt::NoBrush);
                    } else {
                        const qreal a = x1 + m_charWidth * 0.25, b = std::max(a + m_charWidth * 0.5, x2 - m_charWidth * 0.25);
                        const qreal s = lh * 0.16;
                        p->drawLine(QPointF(a, cy), QPointF(b, cy));
                        p->drawLine(QPointF(b - s, cy - s), QPointF(b, cy));
                        p->drawLine(QPointF(b - s, cy + s), QPointF(b, cy));
                    }
                }
            }
        }

        // what ends the line: LF, CRLF or CR, as small marks
        const bool folded = m_folding && block.next().isValid() && !block.next().isVisible();
        QTextLine lastLine = layout->lineAt(layout->lineCount() - 1);
        qreal endX = left + (lastLine.isValid() ? lastLine.naturalTextWidth() : 0) + m_charWidth * 0.5;
        const qreal lastY = y + (layout->lineCount() - 1) * lh;
        if (m_showLineEndings && block.next().isValid() && m_document) {
            const QString mark = m_document->lineEnding();
            const qreal tw = smallFm.horizontalAdvance(mark) + 6;
            const QRectF r(endX, lastY + lh * 0.18, tw, lh * 0.64);
            p->setPen(Qt::NoPen);
            QColor fill = m_whitespaceColor;
            fill.setAlphaF(std::min(1.0, fill.alphaF() * 0.45));
            p->setBrush(fill);
            p->drawRoundedRect(r, 3, 3);
            p->setFont(small);
            p->setPen(m_whitespaceColor);
            p->drawText(r, Qt::AlignCenter, mark);
            p->setBrush(Qt::NoBrush);
            endX += tw + m_charWidth * 0.5;
        }
        // a folded line: a pill with dots after it
        if (folded) {
            const QRectF r(endX, lastY + lh * 0.15, m_charWidth * 3.2, lh * 0.7);
            QColor fill = m_bracketColor;
            fill.setAlphaF(0.18);
            p->setPen(QPen(m_bracketColor, 1));
            p->setBrush(fill);
            p->drawRoundedRect(r, r.height() / 2, r.height() / 2);
            p->setBrush(m_bracketColor);
            p->setPen(Qt::NoPen);
            for (int i = -1; i <= 1; ++i) p->drawEllipse(r.center() + QPointF(i * m_charWidth * 0.75, 0), 1.3, 1.3);
            p->setBrush(Qt::NoBrush);
        }

        // the caret
        if (!m_columnMode && block == cursorBlock && focused && m_caretOn) {
            const int rel = m_cursor.position() - bpos + (m_preedit.isEmpty() ? 0 : m_preedit.size());
            QTextLine line = layout->lineForTextPosition(std::min(rel, block.length() - 1));
            if (line.isValid()) {
                const qreal cx = left + line.cursorToX(rel);
                const qreal cy = y + line.lineNumber() * lh;
                if (m_overwrite && m_preedit.isEmpty()) p->fillRect(QRectF(cx, cy + lh - 2, m_charWidth, 2), m_caretColor);
                else p->fillRect(QRectF(std::round(cx) - 0.5, cy, 2, lh), m_caretColor);
            }
        }

        y += bh;
        block = block.next();
    }
    p->restore();

    // the line numbers and fold marks
    if (gw > 0) {
        p->fillRect(QRectF(0, 0, gw, h), m_gutterColor);
        QFont numbers = font();
        const qreal foldW = m_folding ? m_lineHeight * 0.9 : 0;
        const qreal numRight = gw - foldW - m_charWidth * 0.6;
        const int cursorNumber = m_columnMode ? -1 : cursorBlock.blockNumber();
        for (const Visible &v : std::as_const(visible)) {
            const int n = v.block.blockNumber();
            if (m_showLineNumbers) {
                const bool current = n == cursorNumber;
                numbers.setBold(current);
                p->setFont(numbers);
                p->setPen(current ? m_currentLineNumberColor : m_lineNumberColor);
                p->drawText(QRectF(0, v.y, numRight, m_lineHeight), Qt::AlignRight | Qt::AlignVCenter, QString::number(n + 1));
            }
            if (m_folding && canFold(n + 1)) {
                const bool folded = isFolded(n + 1);
                const bool hover = m_hoverFoldLine == n;
                QColor c = hover ? m_currentLineNumberColor : m_lineNumberColor;
                if (!hover && !folded) c.setAlphaF(c.alphaF() * 0.7);
                const QPointF center(gw - foldW / 2 - m_charWidth * 0.25, v.y + m_lineHeight / 2);
                const qreal s = m_lineHeight * 0.16;
                QPainterPath path;
                if (folded) {
                    path.moveTo(center + QPointF(-s * 0.6, -s * 1.2));
                    path.lineTo(center + QPointF(s * 0.6, 0));
                    path.lineTo(center + QPointF(-s * 0.6, s * 1.2));
                } else {
                    path.moveTo(center + QPointF(-s * 1.2, -s * 0.6));
                    path.lineTo(center + QPointF(0, s * 0.6));
                    path.lineTo(center + QPointF(s * 1.2, -s * 0.6));
                }
                p->setPen(QPen(c, std::max<qreal>(1.2, m_lineHeight / 12), Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
                p->setBrush(Qt::NoBrush);
                p->drawPath(path);
            }
        }
    }
}

// ---- cursor -------------------------------------------------------------------

int EditorView::columnOf(const QTextCursor &c) const
{
    const QString text = c.block().text();
    const int rel = c.positionInBlock();
    int col = 0;
    for (int i = 0; i < rel && i < text.size(); ++i) col = text[i] == u'\t' ? (col / m_tabWidth + 1) * m_tabWidth : col + 1;
    return col;
}

int EditorView::cursorLine() const
{
    if (m_columnMode) return m_colCursorLine + 1;
    return m_cursor.isNull() ? 1 : m_cursor.blockNumber() + 1;
}

int EditorView::cursorColumn() const
{
    if (m_cursor.isNull()) return 1;
    if (m_columnMode) return int(std::round(m_colCursorX / m_charWidth)) + 1;
    return columnOf(m_cursor) + 1;
}

int EditorView::selectionLength() const
{
    if (m_columnMode) {
        int n = 0;
        for (const auto &r : columnRanges()) n += r.second - r.first;
        return n;
    }
    return m_cursor.selectionEnd() - m_cursor.selectionStart();
}

int EditorView::selectionLines() const
{
    if (m_columnMode) return std::abs(m_colCursorLine - m_colAnchorLine) + 1;
    if (!m_cursor.hasSelection() || !doc()) return 0;
    return doc()->findBlock(m_cursor.selectionEnd()).blockNumber() - doc()->findBlock(m_cursor.selectionStart()).blockNumber() + 1;
}

bool EditorView::canUndo() const
{
    return doc() && doc()->isUndoAvailable();
}

bool EditorView::canRedo() const
{
    return doc() && doc()->isRedoAvailable();
}

int EditorView::lineCount() const
{
    return doc() ? doc()->blockCount() : 0;
}

void EditorView::restartBlink()
{
    m_caretOn = true;
    if (hasActiveFocus()) m_blink.start();
    update();
}

void EditorView::cursorMoved(bool keepColumnMode)
{
    if (!keepColumnMode) m_columnMode = false;
    if (!m_cursor.isNull() && !m_cursor.block().isVisible()) unfoldAround(m_cursor.position());
    updateBrackets();
    restartBlink();
    if (hasActiveFocus() && QGuiApplication::inputMethod()) QGuiApplication::inputMethod()->update(Qt::ImCursorRectangle | Qt::ImCursorPosition | Qt::ImAnchorPosition | Qt::ImSurroundingText);
    Q_EMIT cursorChanged();
    Q_EMIT findChanged();
}

void EditorView::setCursorPosition(int position, int anchor)
{
    if (!doc()) return;
    const int max = doc()->characterCount() - 1;
    if (anchor >= 0) {
        m_cursor.setPosition(std::clamp(anchor, 0, max));
        m_cursor.setPosition(std::clamp(position, 0, max), QTextCursor::KeepAnchor);
    } else {
        m_cursor.setPosition(std::clamp(position, 0, max));
    }
    m_preferredX = -1;
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::goToLine(int line, int column)
{
    if (!doc()) return;
    const QTextBlock b = doc()->findBlockByNumber(std::clamp(line - 1, 0, doc()->blockCount() - 1));
    unfoldAround(b.position());
    // the column counts tabs as tabWidth columns
    const QString text = b.text();
    int col = 0, i = 0;
    while (i < text.size() && col < column - 1) {
        col = text[i] == u'\t' ? (col / m_tabWidth + 1) * m_tabWidth : col + 1;
        ++i;
    }
    m_cursor.setPosition(b.position() + i);
    cursorMoved();
    // the line in the middle, if it was out of view
    const QRectF r = rectForPosition(m_cursor.position());
    if (r.top() < m_contentY || r.bottom() > m_contentY + height()) setContentY(r.top() - height() / 3);
    ensureCursorVisible();
}

void EditorView::ensureCursorVisible()
{
    if (!doc()) return;
    QRectF r;
    if (m_columnMode) {
        const QTextBlock b = doc()->findBlockByNumber(m_colCursorLine);
        r = QRectF(m_colCursorX, blockTop(b), 1, m_lineHeight);
    } else {
        r = rectForPosition(m_cursor.position());
    }
    if (r.top() < m_contentY) setContentY(r.top());
    else if (r.bottom() > m_contentY + height()) setContentY(r.bottom() - height());
    if (!m_wordWrap) {
        const qreal tw = textAreaWidth();
        if (r.left() < m_contentX) setContentX(std::max<qreal>(0, r.left() - tw / 4));
        else if (r.left() + m_charWidth * 2 > m_contentX + tw) setContentX(r.left() - tw * 3 / 4);
    }
}

void EditorView::moveCursor(QTextCursor::MoveOperation op, bool select, int n)
{
    m_cursor.movePosition(op, select ? QTextCursor::KeepAnchor : QTextCursor::MoveAnchor, n);
}

void EditorView::smartHome(bool select)
{
    // first to the first character that is not a space, then to the start
    const QTextBlock b = m_cursor.block();
    QTextLine line = b.layout()->lineForTextPosition(m_cursor.positionInBlock());
    const QTextCursor::MoveMode mode = select ? QTextCursor::KeepAnchor : QTextCursor::MoveAnchor;
    if (line.isValid() && line.lineNumber() > 0) {
        m_cursor.setPosition(b.position() + line.textStart(), mode);
        return;
    }
    const int indent = leadingWhitespace(b.text()).size();
    const int target = m_cursor.positionInBlock() == indent ? 0 : indent;
    m_cursor.setPosition(b.position() + target, mode);
}

void EditorView::updateBrackets()
{
    m_bracketA = m_bracketB = -1;
    m_bracketBad = false;
    if (!doc() || m_cursor.hasSelection()) return;
    static const QString open = u"([{"_s, close = u")]}"_s;
    const QTextBlock b = m_cursor.block();
    const QString text = b.text();
    const int rel = m_cursor.positionInBlock();
    int at = -1;
    // the bracket after the cursor first, then the one before it
    if (rel < text.size() && (open.contains(text[rel]) || close.contains(text[rel]))) at = rel;
    else if (rel > 0 && (open.contains(text[rel - 1]) || close.contains(text[rel - 1]))) at = rel - 1;
    if (at < 0) return;
    const QChar c = text[at];
    const bool forward = open.contains(c);
    const QChar partner = forward ? close[open.indexOf(c)] : open[close.indexOf(c)];
    m_bracketA = b.position() + at;
    int depth = 0;
    QTextBlock block = b;
    int i = at;
    for (int steps = 0; block.isValid() && steps < kBracketBlocks; ++steps) {
        const QString t = block == b ? text : block.text();
        if (block != b) i = forward ? 0 : t.size() - 1;
        for (; forward ? i < t.size() : i >= 0; forward ? ++i : --i) {
            if (t[i] == c) ++depth;
            else if (t[i] == partner && --depth == 0) {
                m_bracketB = block.position() + i;
                return;
            }
        }
        block = forward ? block.next() : block.previous();
    }
    m_bracketBad = true;
}

bool EditorView::goToMatchingBracket()
{
    if (m_bracketA < 0 || m_bracketB < 0) return false;
    // in front of the partner: pressed again, it jumps back
    const int target = m_bracketB;
    m_cursor.setPosition(target);
    cursorMoved();
    ensureCursorVisible();
    return true;
}

// ---- edits --------------------------------------------------------------------

void EditorView::onContentsChange(int position, int removed, int added)
{
    m_textCacheValid = false;
    shiftRanges(m_findHits, position, removed, added);
    shiftRanges(m_marks, position, removed, added);
    if (QTextDocument *td = doc()) {
        // the longest line, for the horizontal scroll bar
        QTextBlock b = td->findBlock(position);
        const QTextBlock end = td->findBlock(position + added);
        for (int n = 0; b.isValid() && n < 100000; ++n) {
            m_maxChars = std::max(m_maxChars, b.length());
            if (b == end) break;
            b = b.next();
        }
        // a change at a folded line opens it
        const QTextBlock at = td->findBlock(position);
        if (at.isValid() && at.next().isValid() && !at.next().isVisible() && (removed > 0 || added > 0)) setFolded(at, false);
    }
    if (removed != added || removed > 0) Q_EMIT findChanged();
    updateContentSize();
    if (!m_editing) cursorMoved(m_columnMode);
}

void EditorView::shiftRanges(QList<Range> &ranges, int position, int removed, int added)
{
    if (ranges.isEmpty()) return;
    QList<Range> out;
    out.reserve(ranges.size());
    for (const Range &r : std::as_const(ranges)) {
        if (r.start + r.length <= position) out.append(r);
        else if (r.start >= position + removed) out.append({r.start + added - removed, r.length});
    }
    ranges = std::move(out);
}

void EditorView::insertText(const QString &text)
{
    if (!doc()) return;
    QString t = text;
    t.replace(u"\r\n"_s, u"\n"_s);
    t.replace(u'\r', u'\n');
    if (m_columnMode) {
        columnInsert(t);
        return;
    }
    // a plain insert is no block of its own: Qt joins typed characters into
    // one undo step; replacing something is one step with the insert
    const bool replacing = m_cursor.hasSelection() || (m_overwrite && !t.contains(u'\n'));
    if (replacing) m_cursor.beginEditBlock();
    if (m_overwrite && !m_cursor.hasSelection() && !t.contains(u'\n')) {
        // replaces as many characters as are typed, within the line
        const int left = m_cursor.block().length() - 1 - m_cursor.positionInBlock();
        m_cursor.movePosition(QTextCursor::NextCharacter, QTextCursor::KeepAnchor, std::min<int>(left, t.size()));
    }
    m_cursor.insertText(t);
    if (replacing) m_cursor.endEditBlock();
    m_preferredX = -1;
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::insertNewline()
{
    QString indent;
    if (m_autoIndent) {
        const QString text = m_cursor.block().text();
        const int rel = m_cursor.positionInBlock();
        indent = leadingWhitespace(text);
        if (indent.size() > rel) indent = indent.left(rel);
        // after an opening bracket or a colon (Python): one step further in
        const QString before = text.left(rel).trimmed();
        if (before.endsWith(u'{') || before.endsWith(u'[') || before.endsWith(u'(') || before.endsWith(u':'))
            indent += m_insertSpaces ? QString(m_tabWidth, u' ') : u"\t"_s;
    }
    insertText(u"\n"_s + indent);
}

void EditorView::insertTab()
{
    if (m_cursor.hasSelection() && m_cursor.block() != doc()->findBlock(m_cursor.anchor())) {
        indentLines(+1);
        return;
    }
    if (!m_insertSpaces) {
        insertText(u"\t"_s);
        return;
    }
    const int col = columnOf(m_cursor);
    insertText(QString(m_tabWidth - col % m_tabWidth, u' '));
}

void EditorView::backspace(bool word)
{
    if (m_cursor.hasSelection()) {
        deleteSelection();
        return;
    }
    if (word) {
        m_cursor.movePosition(QTextCursor::PreviousWord, QTextCursor::KeepAnchor);
    } else if (m_insertSpaces && m_cursor.positionInBlock() > 0) {
        // in the indentation: back to the previous tab stop
        const QString before = m_cursor.block().text().left(m_cursor.positionInBlock());
        if (!before.isEmpty() && before.trimmed().isEmpty() && !before.contains(u'\t')) {
            const int col = before.size();
            const int remove = col % m_tabWidth == 0 ? m_tabWidth : col % m_tabWidth;
            m_cursor.movePosition(QTextCursor::PreviousCharacter, QTextCursor::KeepAnchor, std::min(remove, col));
        } else {
            m_cursor.movePosition(QTextCursor::PreviousCharacter, QTextCursor::KeepAnchor);
        }
    } else {
        m_cursor.movePosition(QTextCursor::PreviousCharacter, QTextCursor::KeepAnchor);
    }
    m_cursor.removeSelectedText();
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::deleteForward(bool word)
{
    if (m_cursor.hasSelection()) {
        deleteSelection();
        return;
    }
    m_cursor.movePosition(word ? QTextCursor::NextWord : QTextCursor::NextCharacter, QTextCursor::KeepAnchor);
    m_cursor.removeSelectedText();
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::deleteSelection()
{
    if (m_columnMode) {
        columnDelete(true);
        return;
    }
    m_cursor.removeSelectedText();
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::undo()
{
    if (!doc()) return;
    m_columnMode = false;
    doc()->undo(&m_cursor);
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::redo()
{
    if (!doc()) return;
    m_columnMode = false;
    doc()->redo(&m_cursor);
    cursorMoved();
    ensureCursorVisible();
}

QString EditorView::selectedText() const
{
    if (m_columnMode) return columnText();
    QString s = m_cursor.selectedText();
    s.replace(QChar::ParagraphSeparator, u'\n');
    s.replace(QChar::LineSeparator, u'\n');
    return s;
}

QString EditorView::searchTextAtCursor() const
{
    if (m_cursor.hasSelection()) {
        const QString s = selectedText();
        if (!s.contains(u'\n')) return s;
        return {};
    }
    QTextCursor c = m_cursor;
    c.select(QTextCursor::WordUnderCursor);
    return c.selectedText();
}

QString EditorView::lineText(int line) const
{
    if (!doc()) return {};
    return doc()->findBlockByNumber(line - 1).text();
}

void EditorView::copy()
{
    const QString s = selectedText();
    if (!s.isEmpty()) QGuiApplication::clipboard()->setText(s);
    else if (!m_cursor.isNull()) {
        // nothing selected: the whole line, as many editors do
        QGuiApplication::clipboard()->setText(m_cursor.block().text() + u'\n');
    }
}

void EditorView::cut()
{
    if (!hasSelection()) {
        copy();
        QTextCursor c = lineSelection();
        m_cursor = c;
        deleteLines();
        return;
    }
    copy();
    deleteSelection();
}

void EditorView::paste()
{
    QString t = QGuiApplication::clipboard()->text();
    if (t.isEmpty()) return;
    t.replace(u"\r\n"_s, u"\n"_s);
    if (m_columnMode) {
        QStringList lines = t.split(u'\n');
        if (lines.size() > 1 && lines.last().isEmpty()) lines.removeLast();
        const int count = std::abs(m_colCursorLine - m_colAnchorLine) + 1;
        if (lines.size() == count && count > 1) {
            // one line of the clipboard into each line of the box
            const auto ranges = columnRanges();
            const int first = std::min(m_colAnchorLine, m_colCursorLine);
            const qreal x1 = std::min(m_colAnchorX, m_colCursorX);
            m_editing = true;
            m_cursor.beginEditBlock();
            for (int i = count - 1; i >= 0; --i) {
                QTextCursor c(doc());
                c.setPosition(ranges[i].first);
                c.setPosition(ranges[i].second, QTextCursor::KeepAnchor);
                c.insertText(lines[i]);
            }
            m_cursor.endEditBlock();
            m_editing = false;
            const QTextBlock b = doc()->findBlockByNumber(first);
            ensureLayout(b);
            Q_UNUSED(x1);
            m_columnMode = false;
            m_cursor.setPosition(ranges[0].first + lines[0].size());
            cursorMoved();
            return;
        }
    }
    insertText(t);
}

void EditorView::selectAll()
{
    m_columnMode = false;
    m_cursor.select(QTextCursor::Document);
    cursorMoved();
}

// ---- lines --------------------------------------------------------------------

QTextCursor EditorView::lineSelection() const
{
    QTextCursor c(doc());
    QTextBlock first = doc()->findBlock(m_cursor.selectionStart());
    QTextBlock last = doc()->findBlock(m_cursor.selectionEnd());
    if (m_cursor.hasSelection() && last != first && m_cursor.selectionEnd() == last.position()) last = last.previous();
    if (m_columnMode) {
        first = doc()->findBlockByNumber(std::min(m_colAnchorLine, m_colCursorLine));
        last = doc()->findBlockByNumber(std::max(m_colAnchorLine, m_colCursorLine));
    }
    c.setPosition(first.position());
    c.setPosition(last.position() + last.length() - 1, QTextCursor::KeepAnchor);
    return c;
}

void EditorView::replaceLines(const QTextCursor &lines, const QStringList &newLines, bool keepSelection)
{
    QTextCursor c = lines;
    const int start = c.selectionStart();
    const QString joined = newLines.join(u'\n');
    m_editing = true;
    c.beginEditBlock();
    c.insertText(joined);
    c.endEditBlock();
    m_editing = false;
    m_columnMode = false;
    if (keepSelection) {
        m_cursor.setPosition(start);
        m_cursor.setPosition(start + joined.size(), QTextCursor::KeepAnchor);
    }
    cursorMoved();
    ensureCursorVisible();
}

static QStringList splitLines(const QTextCursor &c)
{
    QString s = c.selectedText();
    s.replace(QChar::LineSeparator, QChar::ParagraphSeparator);
    return s.split(QChar::ParagraphSeparator);
}

void EditorView::duplicateLines()
{
    if (!doc()) return;
    // a selection inside one line: just that text again
    if (m_cursor.hasSelection() && !selectedText().contains(u'\n') && !m_columnMode) {
        const QString s = selectedText();
        const int end = m_cursor.selectionEnd();
        QTextCursor c(doc());
        c.setPosition(end);
        c.insertText(s);
        m_cursor.setPosition(end);
        m_cursor.setPosition(end + s.size(), QTextCursor::KeepAnchor);
        cursorMoved();
        return;
    }
    const QTextCursor lines = lineSelection();
    const QString text = lines.selectedText();
    const int pos = m_cursor.position(), anchor = m_cursor.anchor();
    const bool hadSelection = m_cursor.hasSelection();
    QTextCursor c(doc());
    c.setPosition(lines.selectionEnd());
    m_editing = true;
    c.insertText(u"\n"_s + QString(text).replace(QChar::ParagraphSeparator, u'\n'));
    m_editing = false;
    // the cursor stays on the original lines
    m_columnMode = false;
    if (hadSelection) m_cursor.setPosition(anchor);
    else m_cursor.setPosition(pos);
    m_cursor.setPosition(pos, hadSelection ? QTextCursor::KeepAnchor : QTextCursor::MoveAnchor);
    cursorMoved();
}

void EditorView::deleteLines()
{
    if (!doc()) return;
    QTextCursor c = lineSelection();
    const int start = c.selectionStart();
    int end = c.selectionEnd();
    int from = start;
    // with the line end after it, or before it for the last line
    if (end < doc()->characterCount() - 1) ++end;
    else if (from > 0) --from;
    c.setPosition(from);
    c.setPosition(end, QTextCursor::KeepAnchor);
    m_editing = true;
    c.removeSelectedText();
    m_editing = false;
    m_columnMode = false;
    m_cursor.setPosition(std::min(start, doc()->characterCount() - 1));
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::moveLines(int direction)
{
    if (!doc() || direction == 0) return;
    const QTextCursor lines = lineSelection();
    const QTextBlock first = doc()->findBlock(lines.selectionStart());
    const QTextBlock last = doc()->findBlock(lines.selectionEnd());
    const QTextBlock other = direction < 0 ? first.previous() : last.next();
    if (!other.isValid()) return;
    const int pos = m_cursor.position(), anchor = m_cursor.anchor();
    const QString moved = QString(lines.selectedText()).replace(QChar::ParagraphSeparator, u'\n');
    const QString otherText = other.text();
    QTextCursor c(doc());
    int shift;
    if (direction < 0) {
        c.setPosition(other.position());
        c.setPosition(lines.selectionEnd(), QTextCursor::KeepAnchor);
        shift = -(otherText.size() + 1);
        m_editing = true;
        c.beginEditBlock();
        c.insertText(moved + u'\n' + otherText);
        c.endEditBlock();
    } else {
        c.setPosition(lines.selectionStart());
        c.setPosition(other.position() + other.length() - 1, QTextCursor::KeepAnchor);
        shift = otherText.size() + 1;
        m_editing = true;
        c.beginEditBlock();
        c.insertText(otherText + u'\n' + moved);
        c.endEditBlock();
    }
    m_editing = false;
    m_columnMode = false;
    m_cursor.setPosition(anchor + shift);
    m_cursor.setPosition(pos + shift, QTextCursor::KeepAnchor);
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::toggleComment()
{
    if (!doc()) return;
    if (m_lineComment.isEmpty()) {
        // only block comments (HTML, CSS): around the selection or the line
        if (m_blockCommentStart.isEmpty()) return;
        QTextCursor c = m_cursor.hasSelection() ? m_cursor : lineSelection();
        QString s = QString(c.selectedText()).replace(QChar::ParagraphSeparator, u'\n');
        const QString trimmed = s.trimmed();
        if (trimmed.startsWith(m_blockCommentStart) && trimmed.endsWith(m_blockCommentEnd)) {
            const int a = s.indexOf(m_blockCommentStart);
            s.remove(a, m_blockCommentStart.size());
            if (s.mid(a, 1) == u" "_s) s.remove(a, 1);
            const int b = s.lastIndexOf(m_blockCommentEnd);
            s.remove(b, m_blockCommentEnd.size());
            if (b > 0 && s.mid(b - 1, 1) == u" "_s) s.remove(b - 1, 1);
        } else {
            const QString lead = leadingWhitespace(s);
            s = lead + m_blockCommentStart + u' ' + s.mid(lead.size()) + u' ' + m_blockCommentEnd;
        }
        replaceLines(c, s.split(u'\n'), true);
        return;
    }
    const QTextCursor lines = lineSelection();
    QStringList list = splitLines(lines);
    bool allCommented = true;
    int minIndent = INT_MAX;
    for (const QString &l : std::as_const(list)) {
        if (l.trimmed().isEmpty()) continue;
        if (!l.trimmed().startsWith(m_lineComment)) allCommented = false;
        minIndent = std::min(minIndent, int(leadingWhitespace(l).size()));
    }
    if (minIndent == INT_MAX) return;
    for (QString &l : list) {
        if (l.trimmed().isEmpty()) continue;
        if (allCommented) {
            const int at = l.indexOf(m_lineComment);
            l.remove(at, m_lineComment.size());
            if (l.mid(at, 1) == u" "_s) l.remove(at, 1);
        } else {
            l.insert(minIndent, m_lineComment + u' ');
        }
    }
    const bool hadSelection = m_cursor.hasSelection();
    const int line = m_cursor.blockNumber();
    const int col = m_cursor.positionInBlock();
    replaceLines(lines, list, hadSelection);
    if (!hadSelection) {
        const QTextBlock b = doc()->findBlockByNumber(line);
        const int delta = allCommented ? -(m_lineComment.size() + 1) : m_lineComment.size() + 1;
        m_cursor.setPosition(b.position() + std::clamp(col + delta, 0, b.length() - 1));
        cursorMoved();
    }
}

void EditorView::convertCase(int mode)
{
    if (!doc()) return;
    if (!m_cursor.hasSelection() && !m_columnMode) m_cursor.select(QTextCursor::WordUnderCursor);
    if (!m_cursor.hasSelection()) return;
    const int a = m_cursor.anchor(), p = m_cursor.position();
    QString s = selectedText();
    switch (mode) {
    case 0: s = s.toLower(); break;
    case 1: s = s.toUpper(); break;
    case 2: {
        bool start = true;
        for (QChar &c : s) {
            if (c.isLetter()) {
                c = start ? c.toUpper() : c.toLower();
                start = false;
            } else {
                start = !isWordChar(c) && c != u'\'';
            }
        }
        break;
    }
    case 3:
        for (QChar &c : s) c = c.isUpper() ? c.toLower() : c.toUpper();
        break;
    }
    m_editing = true;
    m_cursor.insertText(s);
    m_editing = false;
    m_cursor.setPosition(a);
    m_cursor.setPosition(p, QTextCursor::KeepAnchor);
    cursorMoved();
}

void EditorView::sortLines(bool descending, bool caseInsensitive, bool numeric)
{
    if (!doc()) return;
    QTextCursor lines;
    if (selectionLines() > 1) {
        lines = lineSelection();
    } else {
        lines = QTextCursor(doc());
        lines.select(QTextCursor::Document);
    }
    QStringList list = splitLines(lines);
    // a last empty line stays last
    const bool trailing = list.size() > 1 && list.last().isEmpty();
    if (trailing) list.removeLast();
    QCollator collator;
    collator.setNumericMode(numeric);
    collator.setCaseSensitivity(caseInsensitive ? Qt::CaseInsensitive : Qt::CaseSensitive);
    std::stable_sort(list.begin(), list.end(), [&](const QString &x, const QString &y) {
        if (numeric) {
            bool okX, okY;
            const double a = x.trimmed().toDouble(&okX), b = y.trimmed().toDouble(&okY);
            if (okX && okY && a != b) return descending ? a > b : a < b;
        }
        const int r = collator.compare(x, y);
        return descending ? r > 0 : r < 0;
    });
    if (trailing) list.append(QString());
    replaceLines(lines, list, m_cursor.hasSelection());
}

void EditorView::removeDuplicateLines()
{
    if (!doc()) return;
    QTextCursor lines;
    if (selectionLines() > 1) {
        lines = lineSelection();
    } else {
        lines = QTextCursor(doc());
        lines.select(QTextCursor::Document);
    }
    const QStringList list = splitLines(lines);
    QStringList out;
    QSet<QString> seen;
    for (const QString &l : list) {
        if (seen.contains(l) && !l.isEmpty()) continue;
        seen.insert(l);
        out.append(l);
    }
    if (out.size() != list.size()) replaceLines(lines, out, m_cursor.hasSelection());
}

void EditorView::trimTrailingSpaces()
{
    if (!doc()) return;
    QTextCursor c(doc());
    m_editing = true;
    c.beginEditBlock();
    for (QTextBlock b = doc()->firstBlock(); b.isValid(); b = b.next()) {
        const QString t = b.text();
        int n = 0;
        while (n < t.size() && (t[t.size() - 1 - n] == u' ' || t[t.size() - 1 - n] == u'\t')) ++n;
        if (n == 0) continue;
        c.setPosition(b.position() + t.size() - n);
        c.setPosition(b.position() + t.size(), QTextCursor::KeepAnchor);
        c.removeSelectedText();
    }
    c.endEditBlock();
    m_editing = false;
    cursorMoved();
}

void EditorView::joinLines()
{
    if (!doc()) return;
    QTextCursor lines = lineSelection();
    QStringList list = splitLines(lines);
    if (list.size() < 2) {
        // the line and the next one
        const QTextBlock next = m_cursor.block().next();
        if (!next.isValid()) return;
        lines.setPosition(m_cursor.block().position());
        lines.setPosition(next.position() + next.length() - 1, QTextCursor::KeepAnchor);
        list = splitLines(lines);
    }
    QString joined = list.first();
    for (int i = 1; i < list.size(); ++i) {
        const QString part = list[i].trimmed();
        if (part.isEmpty()) continue;
        if (!joined.isEmpty() && !joined.endsWith(u' ')) joined += u' ';
        joined += part;
    }
    replaceLines(lines, {joined}, false);
}

void EditorView::indentLines(int direction)
{
    if (!doc()) return;
    QTextCursor lines = lineSelection();
    QStringList list = splitLines(lines);
    const QString unit = m_insertSpaces ? QString(m_tabWidth, u' ') : u"\t"_s;
    for (QString &l : list) {
        if (direction > 0) {
            if (!l.trimmed().isEmpty()) l.prepend(unit);
        } else if (l.startsWith(u'\t')) {
            l.remove(0, 1);
        } else {
            int n = 0;
            while (n < m_tabWidth && n < l.size() && l[n] == u' ') ++n;
            l.remove(0, n);
        }
    }
    const bool multi = selectionLines() > 1;
    const int line = m_cursor.blockNumber(), col = m_cursor.positionInBlock();
    const int before = m_cursor.block().text().size();
    replaceLines(lines, list, multi);
    if (!multi) {
        const QTextBlock b = doc()->findBlockByNumber(line);
        m_cursor.setPosition(b.position() + std::clamp(col + int(b.text().size()) - before, 0, b.length() - 1));
        cursorMoved();
    }
}

void EditorView::convertIndentation(bool toSpaces)
{
    if (!doc()) return;
    QTextCursor all(doc());
    all.select(QTextCursor::Document);
    QStringList list = splitLines(all);
    bool changed = false;
    for (QString &l : list) {
        const QString lead = leadingWhitespace(l);
        if (lead.isEmpty()) continue;
        int width = 0;
        for (QChar c : lead) width = c == u'\t' ? (width / m_tabWidth + 1) * m_tabWidth : width + 1;
        const QString now = toSpaces ? QString(width, u' ') : QString(width / m_tabWidth, u'\t') + QString(width % m_tabWidth, u' ');
        if (now != lead) {
            l = now + l.mid(lead.size());
            changed = true;
        }
    }
    if (changed) {
        const int pos = m_cursor.position();
        replaceLines(all, list, false);
        m_cursor.setPosition(std::min(pos, doc()->characterCount() - 1));
        cursorMoved();
    }
}

// ---- column selection ---------------------------------------------------------

qreal EditorView::xForColumn(const QTextBlock &block, int column) const
{
    ensureLayout(block);
    QTextLine line = block.layout()->lineAt(0);
    if (!line.isValid()) return column * m_charWidth;
    const int len = block.length() - 1;
    if (column <= len) return line.cursorToX(column);
    return line.cursorToX(len) + (column - len) * m_charWidth;
}

void EditorView::startColumnSelection()
{
    if (m_columnMode) return;
    m_columnMode = true;
    m_colAnchorLine = m_colCursorLine = m_cursor.blockNumber();
    const QRectF r = rectForPosition(m_cursor.position());
    m_colAnchorX = m_colCursorX = r.left();
    m_cursor.clearSelection();
}

void EditorView::selectColumns(int fromLine, int fromColumn, int toLine, int toColumn)
{
    if (!doc()) return;
    const int n = doc()->blockCount();
    m_colAnchorLine = std::clamp(fromLine - 1, 0, n - 1);
    m_colCursorLine = std::clamp(toLine - 1, 0, n - 1);
    m_colAnchorX = (fromColumn - 1) * m_charWidth;
    m_colCursorX = (toColumn - 1) * m_charWidth;
    m_columnMode = true;
    m_cursor.setPosition(doc()->findBlockByNumber(m_colCursorLine).position());
    cursorMoved(true);
    ensureCursorVisible();
}

QList<QPair<int, int>> EditorView::columnRanges() const
{
    QList<QPair<int, int>> out;
    if (!doc()) return out;
    const int first = std::min(m_colAnchorLine, m_colCursorLine), last = std::max(m_colAnchorLine, m_colCursorLine);
    const qreal x1 = std::min(m_colAnchorX, m_colCursorX), x2 = std::max(m_colAnchorX, m_colCursorX);
    QTextBlock b = doc()->findBlockByNumber(first);
    for (int i = first; i <= last && b.isValid(); ++i, b = b.next()) {
        ensureLayout(b);
        QTextLine line = b.layout()->lineAt(0);
        const int len = b.length() - 1;
        int s = len, e = len;
        if (line.isValid()) {
            s = std::min(len, line.xToCursor(x1 + 0.01));
            e = std::min(len, line.xToCursor(x2 + 0.01));
        }
        out.append({b.position() + s, b.position() + e});
    }
    return out;
}

QString EditorView::columnText() const
{
    QStringList parts;
    for (const auto &r : columnRanges()) {
        QTextCursor c(doc());
        c.setPosition(r.first);
        c.setPosition(r.second, QTextCursor::KeepAnchor);
        parts << c.selectedText();
    }
    return parts.join(u'\n');
}

void EditorView::columnInsert(const QString &text)
{
    const auto ranges = columnRanges();
    if (ranges.isEmpty()) return;
    const int first = std::min(m_colAnchorLine, m_colCursorLine);
    const qreal x1 = std::min(m_colAnchorX, m_colCursorX);
    const QString t = QString(text).replace(u'\n', u' ');
    m_editing = true;
    m_cursor.beginEditBlock();
    for (int i = ranges.size() - 1; i >= 0; --i) {
        QTextCursor c(doc());
        c.setPosition(ranges[i].first);
        c.setPosition(ranges[i].second, QTextCursor::KeepAnchor);
        // short lines: filled up with spaces to the column
        QString pad;
        const QTextBlock b = doc()->findBlockByNumber(first + i);
        if (ranges[i].first == b.position() + b.length() - 1) {
            const qreal endX = xForColumn(b, b.length() - 1);
            const int n = int(std::round((x1 - endX) / m_charWidth));
            if (n > 0) pad = QString(n, u' ');
        }
        c.insertText(pad + t);
    }
    m_cursor.endEditBlock();
    m_editing = false;
    const QTextBlock b = doc()->findBlockByNumber(first);
    const int col = ranges[0].first - doc()->findBlockByNumber(first).position();
    Q_UNUSED(b);
    // the box shrinks to carets after the typed text
    const QTextBlock fb = doc()->findBlockByNumber(first);
    ensureLayout(fb);
    QTextLine line = fb.layout()->lineAt(0);
    qreal newX = x1 + t.size() * m_charWidth;
    if (line.isValid()) {
        const int padded = std::max<int>(col, line.xToCursor(x1 + 0.01));
        newX = std::max(x1, line.cursorToX(std::min(padded + int(t.size()), fb.length() - 1)));
        if (newX <= x1 && !t.isEmpty()) newX = x1 + t.size() * m_charWidth;
    }
    m_colAnchorX = m_colCursorX = newX;
    m_textCacheValid = false;
    cursorMoved(true);
    ensureCursorVisible();
}

void EditorView::columnDelete(bool forward)
{
    auto ranges = columnRanges();
    if (ranges.isEmpty()) return;
    const qreal x1 = std::min(m_colAnchorX, m_colCursorX), x2 = std::max(m_colAnchorX, m_colCursorX);
    const bool empty = x2 - x1 < 0.5;
    m_editing = true;
    m_cursor.beginEditBlock();
    for (int i = ranges.size() - 1; i >= 0; --i) {
        QTextCursor c(doc());
        const QTextBlock b = doc()->findBlock(ranges[i].first);
        int s = ranges[i].first, e = ranges[i].second;
        if (empty) {
            if (forward) e = std::min(s + 1, b.position() + b.length() - 1);
            else s = std::max(s - 1, b.position());
            // a caret beyond a short line deletes nothing there
            if (!forward && xForColumn(b, b.length() - 1) < x1 - 0.5) continue;
        }
        if (s == e) continue;
        c.setPosition(s);
        c.setPosition(e, QTextCursor::KeepAnchor);
        c.removeSelectedText();
    }
    m_cursor.endEditBlock();
    m_editing = false;
    qreal x = x1;
    if (empty && !forward) x = std::max<qreal>(0, x1 - m_charWidth);
    m_colAnchorX = m_colCursorX = x;
    m_textCacheValid = false;
    cursorMoved(true);
}

// ---- folding ------------------------------------------------------------------

int EditorView::indentOf(const QTextBlock &block) const
{
    const QString t = block.text();
    int w = 0;
    for (QChar c : t) {
        if (c == u' ') ++w;
        else if (c == u'\t') w = (w / m_tabWidth + 1) * m_tabWidth;
        else return w;
    }
    return -1;
}

QTextBlock EditorView::foldEnd(const QTextBlock &start) const
{
    const int ind = indentOf(start);
    QTextBlock last = start;
    if (ind < 0) return last;
    for (QTextBlock b = start.next(); b.isValid(); b = b.next()) {
        const int i = indentOf(b);
        if (i < 0) continue;
        if (i <= ind) break;
        last = b;
    }
    return last;
}

bool EditorView::canFold(int line) const
{
    if (!doc() || !m_folding) return false;
    const QTextBlock b = doc()->findBlockByNumber(line - 1);
    if (!b.isValid() || !b.isVisible()) return false;
    const int ind = indentOf(b);
    if (ind < 0) return false;
    for (QTextBlock n = b.next(); n.isValid(); n = n.next()) {
        const int i = indentOf(n);
        if (i < 0) continue;
        return i > ind;
    }
    return false;
}

bool EditorView::isFolded(int line) const
{
    if (!doc()) return false;
    const QTextBlock b = doc()->findBlockByNumber(line - 1);
    return b.isValid() && b.isVisible() && b.next().isValid() && !b.next().isVisible();
}

void EditorView::setFolded(const QTextBlock &start, bool folded)
{
    if (!doc() || !start.isValid()) return;
    QTextBlock end = foldEnd(start);
    if (!folded) {
        // everything hidden after it
        end = start;
        for (QTextBlock b = start.next(); b.isValid() && !b.isVisible(); b = b.next()) end = b;
    }
    if (end == start) return;
    for (QTextBlock b = start.next(); b.isValid(); b = b.next()) {
        b.setVisible(!folded);
        if (b == end) break;
    }
    const int from = start.next().position();
    doc()->markContentsDirty(from, end.position() + end.length() - from);
    // the cursor never stays in hidden lines
    if (folded && !m_cursor.block().isVisible()) {
        m_cursor.setPosition(start.position() + start.length() - 1);
        cursorMoved();
    }
    updateContentSize();
    update();
}

void EditorView::toggleFold(int line)
{
    if (!doc()) return;
    const QTextBlock b = doc()->findBlockByNumber(line - 1);
    if (isFolded(line)) setFolded(b, false);
    else if (canFold(line)) setFolded(b, true);
}

void EditorView::foldAll()
{
    if (!doc() || !m_folding) return;
    // the outermost levels, from the top
    for (QTextBlock b = doc()->firstBlock(); b.isValid();) {
        if (b.isVisible() && canFold(b.blockNumber() + 1)) {
            const QTextBlock end = foldEnd(b);
            setFolded(b, true);
            b = end.next();
        } else {
            b = b.next();
        }
    }
}

void EditorView::unfoldAll()
{
    if (!doc()) return;
    bool any = false;
    for (QTextBlock b = doc()->firstBlock(); b.isValid(); b = b.next()) {
        if (!b.isVisible()) {
            b.setVisible(true);
            any = true;
        }
    }
    if (any) {
        doc()->markContentsDirty(0, doc()->characterCount());
        updateContentSize();
    }
}

void EditorView::unfoldAround(int position)
{
    if (!doc()) return;
    QTextBlock b = doc()->findBlock(position);
    while (b.isValid() && !b.isVisible()) b = b.previous();
    if (b.isValid() && b.next().isValid() && !b.next().isVisible()) setFolded(b, false);
}

// ---- find ---------------------------------------------------------------------

const QString &EditorView::plainText() const
{
    if (!m_textCacheValid) {
        m_textCache = doc() ? doc()->toRawText().replace(QChar::ParagraphSeparator, u'\n').replace(QChar::LineSeparator, u'\n') : QString();
        m_textCacheValid = true;
    }
    return m_textCache;
}

QRegularExpression EditorView::makeExpression(const QString &pattern, int flags, QString *error)
{
    QString p = (flags & RegularExpression) ? pattern : QRegularExpression::escape(pattern);
    if (flags & WholeWord) p = u"(?<![\\w])(?:"_s + p + u")(?![\\w])"_s;
    QRegularExpression::PatternOptions opts = QRegularExpression::MultilineOption | QRegularExpression::UseUnicodePropertiesOption;
    if (!(flags & CaseSensitive)) opts |= QRegularExpression::CaseInsensitiveOption;
    QRegularExpression re(p, opts);
    if (!re.isValid() && error) *error = re.errorString();
    if (pattern.isEmpty()) return QRegularExpression(u"("_s);   // invalid on purpose
    return re;
}

QList<EditorView::Range> EditorView::allMatches(const QString &pattern, int flags, int from, int to, int limit)
{
    QList<Range> out;
    m_patternError.clear();
    if (pattern.isEmpty() || !doc()) return out;
    QString err;
    const QRegularExpression re = makeExpression(pattern, flags, &err);
    if (!re.isValid()) {
        m_patternError = err;
        return out;
    }
    const QString &t = plainText();
    if (to < 0 || to > t.size()) to = t.size();
    auto it = re.globalMatchView(QStringView(t).left(to), from);
    while (it.hasNext()) {
        const QRegularExpressionMatch m = it.next();
        if (m.capturedLength() == 0 && m.capturedStart() >= to) break;
        out.append({int(m.capturedStart()), int(m.capturedLength())});
        if (limit > 0 && out.size() >= limit) break;
    }
    return out;
}

int EditorView::findIndex() const
{
    if (m_findHits.isEmpty() || !m_cursor.hasSelection()) return 0;
    const int s = m_cursor.selectionStart(), len = m_cursor.selectionEnd() - s;
    auto it = std::lower_bound(m_findHits.begin(), m_findHits.end(), s, [](const Range &r, int pos) { return r.start < pos; });
    if (it != m_findHits.end() && it->start == s && it->length == len) return int(it - m_findHits.begin()) + 1;
    return 0;
}

bool EditorView::find(const QString &pattern, int flags)
{
    m_wrapped = false;
    m_patternError.clear();
    if (pattern.isEmpty() || !doc()) {
        Q_EMIT findChanged();
        return false;
    }
    QString err;
    const QRegularExpression re = makeExpression(pattern, flags, &err);
    if (!re.isValid()) {
        m_patternError = err;
        Q_EMIT findChanged();
        return false;
    }
    m_columnMode = false;
    const QString &t = plainText();
    const bool backward = flags & Backward;
    const bool wrap = !(flags & NoWrap);
    qsizetype start = -1, length = 0;
    if (!backward) {
        int from = m_cursor.selectionEnd();
        QRegularExpressionMatch m = re.match(t, from);
        // an empty match where the cursor is: one further
        if (m.hasMatch() && m.capturedLength() == 0 && m.capturedStart() == from && !m_cursor.hasSelection() && from < t.size())
            m = re.match(t, from + 1);
        if (!m.hasMatch() && wrap) {
            m = re.match(t, 0);
            m_wrapped = m.hasMatch();
        }
        if (m.hasMatch()) {
            start = m.capturedStart();
            length = m.capturedLength();
        }
    } else {
        const int before = m_cursor.selectionStart();
        auto it = re.globalMatch(t);
        qsizetype lastBefore = -1, lastBeforeLen = 0, lastAll = -1, lastAllLen = 0;
        while (it.hasNext()) {
            const QRegularExpressionMatch m = it.next();
            if (m.capturedStart() < before && m.capturedEnd() <= before) {
                lastBefore = m.capturedStart();
                lastBeforeLen = m.capturedLength();
            }
            lastAll = m.capturedStart();
            lastAllLen = m.capturedLength();
        }
        if (lastBefore >= 0) {
            start = lastBefore;
            length = lastBeforeLen;
        } else if (wrap && lastAll >= 0) {
            start = lastAll;
            length = lastAllLen;
            m_wrapped = true;
        }
    }
    if (start < 0) {
        Q_EMIT findChanged();
        return false;
    }
    unfoldAround(int(start));
    m_cursor.setPosition(int(start));
    m_cursor.setPosition(int(start + length), QTextCursor::KeepAnchor);
    cursorMoved();
    // a match out of view comes to the middle
    const QRectF r = rectForPosition(int(start));
    if (r.top() < m_contentY || r.bottom() > m_contentY + height()) setContentY(r.top() - height() / 3);
    ensureCursorVisible();
    return true;
}

int EditorView::highlightMatches(const QString &pattern, int flags)
{
    m_findHits = allMatches(pattern, flags & ~(Backward | InSelection), 0, -1, kMaxMatches);
    Q_EMIT findChanged();
    update();
    return int(m_findHits.size());
}

void EditorView::clearMatches()
{
    if (m_findHits.isEmpty() && m_patternError.isEmpty()) return;
    m_findHits.clear();
    m_patternError.clear();
    Q_EMIT findChanged();
    update();
}

int EditorView::countMatches(const QString &pattern, int flags)
{
    const int n = int(allMatches(pattern, flags, 0, -1).size());
    Q_EMIT findChanged();
    return n;
}

int EditorView::markAll(const QString &pattern, int flags)
{
    const QList<Range> found = allMatches(pattern, flags, 0, -1, kMaxMatches);
    // added to the marks there are
    QList<Range> merged = m_marks + found;
    std::sort(merged.begin(), merged.end(), [](const Range &a, const Range &b) { return a.start < b.start; });
    m_marks.clear();
    for (const Range &r : std::as_const(merged))
        if (m_marks.isEmpty() || m_marks.last().start != r.start) m_marks.append(r);
    Q_EMIT findChanged();
    update();
    return int(found.size());
}

void EditorView::clearMarks()
{
    m_marks.clear();
    Q_EMIT findChanged();
    update();
}

QList<int> EditorView::markedLines() const
{
    QList<int> lines;
    if (!doc()) return lines;
    for (const Range &r : m_marks) {
        const int n = doc()->findBlock(r.start).blockNumber() + 1;
        if (lines.isEmpty() || lines.last() != n) lines.append(n);
    }
    return lines;
}

QString EditorView::expandReplacement(const QRegularExpressionMatch &match, const QString &replacement)
{
    QString out;
    out.reserve(replacement.size());
    for (int i = 0; i < replacement.size(); ++i) {
        const QChar c = replacement[i];
        const QChar n = i + 1 < replacement.size() ? replacement[i + 1] : QChar();
        if (c == u'\\' && !n.isNull()) {
            ++i;
            if (n == u'n') out += u'\n';
            else if (n == u't') out += u'\t';
            else if (n.isDigit()) out += match.captured(n.digitValue());
            else out += n;
        } else if (c == u'$' && n.isDigit()) {
            ++i;
            out += match.captured(n.digitValue());
        } else if (c == u'$' && n == u'{') {
            const int close = replacement.indexOf(u'}', i + 2);
            if (close < 0) {
                out += c;
                continue;
            }
            const QString name = replacement.mid(i + 2, close - i - 2);
            bool num = false;
            const int idx = name.toInt(&num);
            out += num ? match.captured(idx) : match.captured(name);
            i = close;
        } else if (c == u'$' && n == u'$') {
            ++i;
            out += u'$';
        } else {
            out += c;
        }
    }
    return out;
}

bool EditorView::replace(const QString &pattern, const QString &replacement, int flags)
{
    if (pattern.isEmpty() || !doc()) return false;
    QString err;
    const QRegularExpression re = makeExpression(pattern, flags, &err);
    if (!re.isValid()) {
        m_patternError = err;
        Q_EMIT findChanged();
        return false;
    }
    // the selection is a match: replace it, then on to the next
    if (m_cursor.hasSelection()) {
        const QString &t = plainText();
        const int s = m_cursor.selectionStart(), e = m_cursor.selectionEnd();
        const QRegularExpressionMatch m = re.match(t, s, QRegularExpression::NormalMatch, QRegularExpression::AnchorAtOffsetMatchOption);
        if (m.hasMatch() && m.capturedEnd() == e) {
            const QString with = (flags & RegularExpression) ? expandReplacement(m, replacement) : replacement;
            m_cursor.insertText(with);
            cursorMoved();
        }
    }
    return find(pattern, flags & ~Backward);
}

bool EditorView::setSearchRegion(bool on)
{
    m_region = QTextCursor();
    if (!on || !doc() || !m_cursor.hasSelection()) return false;
    m_region = QTextCursor(doc());
    m_region.setPosition(m_cursor.selectionStart());
    m_region.setPosition(m_cursor.selectionEnd(), QTextCursor::KeepAnchor);
    return true;
}

int EditorView::replaceAll(const QString &pattern, const QString &replacement, int flags)
{
    if (pattern.isEmpty() || !doc()) return 0;
    QString err;
    const QRegularExpression re = makeExpression(pattern, flags, &err);
    if (!re.isValid()) {
        m_patternError = err;
        Q_EMIT findChanged();
        return 0;
    }
    const QString &t = plainText();
    int from = 0, to = int(t.size());
    if (flags & InSelection) {
        // the region of the find bar, else what is selected now; none: nothing to do
        const QTextCursor &r = m_region.hasSelection() ? m_region : m_cursor;
        if (!r.hasSelection()) return 0;
        from = r.selectionStart();
        to = r.selectionEnd();
    }
    // the new text of the region from the first to the last match, put in
    // with one change (one undo step, fast with many matches)
    QString out;
    int count = 0;
    qsizetype regionStart = -1, last = from;
    auto it = re.globalMatchView(QStringView(t).left(to), from);
    while (it.hasNext()) {
        const QRegularExpressionMatch m = it.next();
        if (m.capturedLength() == 0 && m.capturedStart() >= to) break;
        if (regionStart < 0) {
            regionStart = m.capturedStart();
            last = regionStart;
        }
        out += QStringView(t).mid(last, m.capturedStart() - last);
        out += (flags & RegularExpression) ? expandReplacement(m, replacement) : replacement;
        last = m.capturedEnd();
        ++count;
    }
    if (count == 0) return 0;
    const int pos = m_cursor.position();
    QTextCursor c(doc());
    c.setPosition(int(regionStart));
    c.setPosition(int(last), QTextCursor::KeepAnchor);
    m_editing = true;
    c.beginEditBlock();
    c.insertText(out);
    c.endEditBlock();
    m_editing = false;
    m_columnMode = false;
    if ((flags & InSelection)) {
        m_cursor.setPosition(from);
        m_cursor.setPosition(int(regionStart) + int(out.size()) + (to - int(last)), QTextCursor::KeepAnchor);
        if (m_region.hasSelection()) {
            m_region.setPosition(from);
            m_region.setPosition(m_cursor.selectionEnd(), QTextCursor::KeepAnchor);
        }
    } else {
        m_cursor.setPosition(std::min(pos, doc()->characterCount() - 1));
    }
    cursorMoved();
    return count;
}

// ---- input --------------------------------------------------------------------

bool EditorView::event(QEvent *e)
{
    if (e->type() == QEvent::ShortcutOverride) {
        // keys the editor needs itself win over the window's shortcuts
        auto *k = static_cast<QKeyEvent *>(e);
        const Qt::KeyboardModifiers mods = k->modifiers() & ~Qt::KeypadModifier;
        const int key = k->key();
        const bool ctrl = mods & Qt::ControlModifier;
        const bool shiftCtrl = (mods & Qt::ControlModifier) && (mods & Qt::ShiftModifier);
        if (k->matches(QKeySequence::Copy) || k->matches(QKeySequence::Cut) || k->matches(QKeySequence::Paste)
            || k->matches(QKeySequence::Undo) || k->matches(QKeySequence::Redo) || k->matches(QKeySequence::SelectAll)) {
            e->accept();
            return true;
        }
        switch (key) {
        case Qt::Key_Left:
        case Qt::Key_Right:
        case Qt::Key_Home:
        case Qt::Key_End:
        case Qt::Key_Backspace:
        case Qt::Key_Delete:
        case Qt::Key_Insert:
            e->accept();
            return true;
        case Qt::Key_Return:
        case Qt::Key_Enter:
        case Qt::Key_Tab:
        case Qt::Key_Backtab:
        case Qt::Key_PageUp:
        case Qt::Key_PageDown:
            // Ctrl+Tab, Ctrl+PgUp …: the window's
            if (!ctrl) {
                e->accept();
                return true;
            }
            break;
        case Qt::Key_Up:
        case Qt::Key_Down:
            if (!shiftCtrl) {
                e->accept();
                return true;
            }
            break;
        default:
            if (!ctrl && !k->text().isEmpty() && k->text().at(0).isPrint()) {
                e->accept();
                return true;
            }
        }
    }
    return QQuickPaintedItem::event(e);
}

void EditorView::keyPressEvent(QKeyEvent *e)
{
    if (!doc()) {
        e->ignore();
        return;
    }
    const Qt::KeyboardModifiers mods = e->modifiers() & ~Qt::KeypadModifier;
    const bool shift = mods & Qt::ShiftModifier;
    const bool ctrl = mods & Qt::ControlModifier;
    const bool alt = mods & Qt::AltModifier;
    const int key = e->key();

    if (e->matches(QKeySequence::Copy)) return copy();
    if (e->matches(QKeySequence::Cut)) return cut();
    if (e->matches(QKeySequence::Paste)) return paste();
    if (e->matches(QKeySequence::Undo)) return undo();
    if (e->matches(QKeySequence::Redo)) return redo();
    if (e->matches(QKeySequence::SelectAll)) return selectAll();

    // the box selection: Alt+Shift with the arrows
    if (alt && shift && !ctrl && (key == Qt::Key_Up || key == Qt::Key_Down || key == Qt::Key_Left || key == Qt::Key_Right)) {
        startColumnSelection();
        if (key == Qt::Key_Up) m_colCursorLine = std::max(0, m_colCursorLine - 1);
        else if (key == Qt::Key_Down) m_colCursorLine = std::min(doc()->blockCount() - 1, m_colCursorLine + 1);
        else if (key == Qt::Key_Left) m_colCursorX = std::max<qreal>(0, m_colCursorX - m_charWidth);
        else m_colCursorX += m_charWidth;
        m_colCursorX = std::round(m_colCursorX / m_charWidth) * m_charWidth;
        m_cursor.setPosition(doc()->findBlockByNumber(m_colCursorLine).position());
        cursorMoved(true);
        ensureCursorVisible();
        return;
    }
    if (m_columnMode) {
        if (key == Qt::Key_Backspace) return columnDelete(false);
        if (key == Qt::Key_Delete) return columnDelete(true);
        if (key == Qt::Key_Escape) {
            m_columnMode = false;
            cursorMoved();
            return;
        }
        const QString t = e->text();
        if (!ctrl && !t.isEmpty() && (t.at(0).isPrint() || t == u"\t")) return columnInsert(t);
        if (key == Qt::Key_Left || key == Qt::Key_Right || key == Qt::Key_Up || key == Qt::Key_Down || key == Qt::Key_Home || key == Qt::Key_End) {
            // back to one cursor, where the box's cursor was
            const QTextBlock b = doc()->findBlockByNumber(m_colCursorLine);
            ensureLayout(b);
            QTextLine line = b.layout()->lineAt(0);
            m_columnMode = false;
            m_cursor.setPosition(b.position() + (line.isValid() ? std::min(line.xToCursor(m_colCursorX), b.length() - 1) : 0));
        }
    }

    const bool select = shift;
    switch (key) {
    case Qt::Key_Left:
        if (!select && m_cursor.hasSelection() && !ctrl) m_cursor.setPosition(m_cursor.selectionStart());
        else moveCursor(ctrl ? QTextCursor::PreviousWord : QTextCursor::PreviousCharacter, select);
        break;
    case Qt::Key_Right:
        if (!select && m_cursor.hasSelection() && !ctrl) m_cursor.setPosition(m_cursor.selectionEnd());
        else moveCursor(ctrl ? QTextCursor::NextWord : QTextCursor::NextCharacter, select);
        break;
    case Qt::Key_Up:
        if (ctrl && !shift) {
            setContentY(m_contentY - m_lineHeight);
            return;
        }
        moveCursor(QTextCursor::Up, select);
        break;
    case Qt::Key_Down:
        if (ctrl && !shift) {
            setContentY(m_contentY + m_lineHeight);
            return;
        }
        moveCursor(QTextCursor::Down, select);
        break;
    case Qt::Key_Home:
        if (ctrl) moveCursor(QTextCursor::Start, select);
        else smartHome(select);
        break;
    case Qt::Key_End:
        moveCursor(ctrl ? QTextCursor::End : QTextCursor::EndOfLine, select);
        break;
    case Qt::Key_PageUp:
    case Qt::Key_PageDown: {
        const int lines = std::max(1, int(height() / m_lineHeight) - 1);
        const bool up = key == Qt::Key_PageUp;
        moveCursor(up ? QTextCursor::Up : QTextCursor::Down, select, lines);
        setContentY(m_contentY + (up ? -1 : 1) * lines * m_lineHeight);
        break;
    }
    case Qt::Key_Backspace:
        return backspace(ctrl);
    case Qt::Key_Delete:
        if (shift && !ctrl && !m_cursor.hasSelection()) return cut();
        return deleteForward(ctrl);
    case Qt::Key_Return:
    case Qt::Key_Enter:
        if (ctrl) {
            e->ignore();
            return;
        }
        return insertNewline();
    case Qt::Key_Tab:
        if (ctrl) {
            e->ignore();
            return;
        }
        return insertTab();
    case Qt::Key_Backtab:
        if (ctrl) {
            e->ignore();
            return;
        }
        return indentLines(-1);
    case Qt::Key_Insert:
        if (!mods) {
            setOverwrite(!m_overwrite);
            return;
        }
        e->ignore();
        return;
    case Qt::Key_Escape:
        if (m_cursor.hasSelection()) {
            m_cursor.clearSelection();
            break;
        }
        e->ignore();
        return;
    default: {
        const QString t = e->text();
        // AltGr arrives as Ctrl+Alt on some systems
        if (!t.isEmpty() && t.at(0).isPrint() && (!ctrl || alt)) {
            // a closing bracket on an empty line goes one step out
            if (m_autoIndent && (t == u"}" || t == u"]" || t == u")") && !m_cursor.hasSelection()) {
                const QString before = m_cursor.block().text().left(m_cursor.positionInBlock());
                if (!before.isEmpty() && before.trimmed().isEmpty()) {
                    int n = 0;
                    if (before.endsWith(u'\t')) n = 1;
                    else
                        while (n < m_tabWidth && n < before.size() && before[before.size() - 1 - n] == u' ') ++n;
                    m_cursor.beginEditBlock();
                    m_cursor.movePosition(QTextCursor::PreviousCharacter, QTextCursor::KeepAnchor, n);
                    m_cursor.insertText(t);
                    m_cursor.endEditBlock();
                    cursorMoved();
                    ensureCursorVisible();
                    return;
                }
            }
            return insertText(t);
        }
        e->ignore();
        return;
    }
    }
    m_preferredX = -1;
    cursorMoved();
    ensureCursorVisible();
}

void EditorView::mousePressEvent(QMouseEvent *e)
{
    if (!doc()) return;
    forceActiveFocus(Qt::MouseFocusReason);
    const QPointF p = e->position();
    const qreal gw = gutterWidth();

    if (e->button() == Qt::RightButton) {
        // a click outside the selection moves the cursor there first
        const int pos = hitTest(p);
        if (!m_columnMode && (pos < m_cursor.selectionStart() || pos > m_cursor.selectionEnd())) {
            m_cursor.setPosition(pos);
            cursorMoved();
        }
        Q_EMIT contextMenuRequested(p.x(), p.y());
        return;
    }
    if (e->button() == Qt::MiddleButton) {
        e->ignore();
        return;
    }

    // clicks in a row: double selects a word, triple the line
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (now - m_lastClickTime < QGuiApplication::styleHints()->mouseDoubleClickInterval() && (p - m_lastClickPos).manhattanLength() < 6) ++m_clickCount;
    else m_clickCount = 1;
    m_lastClickTime = now;
    m_lastClickPos = p;

    if (p.x() < gw) {
        const int pos = hitTest(QPointF(gw + 1, p.y()));
        const QTextBlock b = doc()->findBlock(pos);
        const qreal foldW = m_folding ? m_lineHeight * 0.9 : 0;
        if (m_folding && p.x() >= gw - foldW - m_charWidth * 0.5 && (canFold(b.blockNumber() + 1) || isFolded(b.blockNumber() + 1))) {
            toggleFold(b.blockNumber() + 1);
            return;
        }
        // the line numbers select whole lines
        m_columnMode = false;
        m_gutterSelecting = true;
        m_gutterAnchor = b.blockNumber();
        m_cursor.setPosition(b.position());
        m_cursor.setPosition(std::min(b.position() + b.length(), doc()->characterCount() - 1), QTextCursor::KeepAnchor);
        cursorMoved();
        return;
    }

    const int pos = hitTest(p);
    if (e->modifiers() & Qt::AltModifier) {
        // a box selection with the mouse
        m_columnMode = true;
        const QTextBlock b = doc()->findBlock(pos);
        m_colAnchorLine = m_colCursorLine = b.blockNumber();
        m_colAnchorX = m_colCursorX = std::max<qreal>(0, std::round((p.x() - textLeft() + m_contentX) / m_charWidth) * m_charWidth);
        m_cursor.setPosition(b.position());
        m_selecting = true;
        cursorMoved(true);
        return;
    }
    if (m_clickCount == 2) {
        m_cursor.setPosition(pos);
        m_cursor.select(QTextCursor::WordUnderCursor);
        m_wordSelecting = true;
        m_wordAnchorStart = m_cursor.selectionStart();
        m_wordAnchorEnd = m_cursor.selectionEnd();
    } else if (m_clickCount >= 3) {
        const QTextBlock b = doc()->findBlock(pos);
        m_cursor.setPosition(b.position());
        m_cursor.setPosition(std::min(b.position() + b.length(), doc()->characterCount() - 1), QTextCursor::KeepAnchor);
        m_clickCount = 0;
    } else if (e->modifiers() & Qt::ShiftModifier) {
        m_columnMode = false;
        m_cursor.setPosition(pos, QTextCursor::KeepAnchor);
    } else {
        m_cursor.setPosition(pos);
        m_wordSelecting = false;
    }
    m_selecting = true;
    m_mousePos = p;
    cursorMoved();
}

void EditorView::mouseDoubleClickEvent(QMouseEvent *e)
{
    // counted in mousePressEvent
    mousePressEvent(e);
}

void EditorView::mouseMoveEvent(QMouseEvent *e)
{
    if (!doc()) return;
    m_mousePos = e->position();
    if (m_gutterSelecting) {
        const int pos = hitTest(QPointF(gutterWidth() + 1, m_mousePos.y()));
        const QTextBlock b = doc()->findBlock(pos);
        const QTextBlock a = doc()->findBlockByNumber(m_gutterAnchor);
        if (b.blockNumber() >= a.blockNumber()) {
            m_cursor.setPosition(a.position());
            m_cursor.setPosition(std::min(b.position() + b.length(), doc()->characterCount() - 1), QTextCursor::KeepAnchor);
        } else {
            m_cursor.setPosition(std::min(a.position() + a.length(), doc()->characterCount() - 1));
            m_cursor.setPosition(b.position(), QTextCursor::KeepAnchor);
        }
        cursorMoved();
    } else if (m_selecting) {
        const int pos = hitTest(m_mousePos);
        if (m_columnMode) {
            m_colCursorLine = doc()->findBlock(pos).blockNumber();
            m_colCursorX = std::max<qreal>(0, std::round((m_mousePos.x() - textLeft() + m_contentX) / m_charWidth) * m_charWidth);
            m_cursor.setPosition(doc()->findBlockByNumber(m_colCursorLine).position());
            cursorMoved(true);
        } else if (m_wordSelecting) {
            QTextCursor w(doc());
            w.setPosition(pos);
            w.select(QTextCursor::WordUnderCursor);
            if (pos < m_wordAnchorStart) {
                m_cursor.setPosition(m_wordAnchorEnd);
                m_cursor.setPosition(std::min(pos, w.selectionStart()), QTextCursor::KeepAnchor);
            } else {
                m_cursor.setPosition(m_wordAnchorStart);
                m_cursor.setPosition(std::max(pos, w.selectionEnd()), QTextCursor::KeepAnchor);
            }
            cursorMoved();
        } else {
            m_cursor.setPosition(pos, QTextCursor::KeepAnchor);
            cursorMoved();
        }
    } else {
        return;
    }
    // past the edges: scrolls on its own
    const bool outside = m_mousePos.y() < 0 || m_mousePos.y() > height() || (!m_wordWrap && (m_mousePos.x() < gutterWidth() || m_mousePos.x() > width()));
    if (outside && !m_autoScroll.isActive()) m_autoScroll.start();
    else if (!outside) m_autoScroll.stop();
}

void EditorView::autoScrollStep()
{
    if (!m_selecting && !m_gutterSelecting) {
        m_autoScroll.stop();
        return;
    }
    if (m_mousePos.y() < 0) setContentY(m_contentY - std::max(m_lineHeight, -m_mousePos.y()));
    else if (m_mousePos.y() > height()) setContentY(m_contentY + std::max(m_lineHeight, m_mousePos.y() - height()));
    if (!m_wordWrap) {
        if (m_mousePos.x() < gutterWidth()) setContentX(m_contentX - m_charWidth * 2);
        else if (m_mousePos.x() > width()) setContentX(m_contentX + m_charWidth * 2);
    }
    QMouseEvent fake(QEvent::MouseMove, m_mousePos, m_mousePos, Qt::NoButton, Qt::LeftButton, Qt::NoModifier);
    mouseMoveEvent(&fake);
}

void EditorView::mouseReleaseEvent(QMouseEvent *)
{
    m_selecting = false;
    m_gutterSelecting = false;
    m_wordSelecting = false;
    m_autoScroll.stop();
    if (m_columnMode && std::abs(m_colAnchorX - m_colCursorX) < 0.5 && m_colAnchorLine == m_colCursorLine) {
        // a plain Alt+click: just a cursor
        const QTextBlock b = doc()->findBlockByNumber(m_colCursorLine);
        ensureLayout(b);
        QTextLine line = b.layout()->lineAt(0);
        m_columnMode = false;
        m_cursor.setPosition(b.position() + (line.isValid() ? std::min(line.xToCursor(m_colCursorX), b.length() - 1) : 0));
        cursorMoved();
    }
}

void EditorView::hoverMoveEvent(QHoverEvent *e)
{
    const qreal gw = gutterWidth();
    const bool inGutter = e->position().x() < gw;
    setCursor(inGutter ? Qt::ArrowCursor : Qt::IBeamCursor);
    int fold = -1;
    if (inGutter && m_folding && doc()) fold = doc()->findBlock(hitTest(QPointF(gw + 1, e->position().y()))).blockNumber();
    if (fold != m_hoverFoldLine) {
        m_hoverFoldLine = fold;
        update();
    }
}

void EditorView::wheelEvent(QWheelEvent *e)
{
    if (e->modifiers() & Qt::ControlModifier) {
        const int steps = e->angleDelta().y() / 120;
        if (steps != 0) Q_EMIT zoomRequested(steps);
        return;
    }
    QPoint pixels = e->pixelDelta();
    QPointF delta;
    if (!pixels.isNull()) {
        delta = pixels;
    } else {
        const QPoint angle = e->angleDelta();
        delta = QPointF(angle.x() / 120.0 * m_charWidth * 6, angle.y() / 120.0 * m_lineHeight * 3);
    }
    if (e->modifiers() & Qt::ShiftModifier) delta = QPointF(delta.y(), delta.x());
    setContentY(m_contentY - delta.y());
    setContentX(m_contentX - delta.x());
}

void EditorView::focusInEvent(QFocusEvent *e)
{
    QQuickPaintedItem::focusInEvent(e);
    restartBlink();
}

void EditorView::focusOutEvent(QFocusEvent *e)
{
    QQuickPaintedItem::focusOutEvent(e);
    m_blink.stop();
    m_caretOn = false;
    update();
}

void EditorView::inputMethodEvent(QInputMethodEvent *e)
{
    if (!doc()) return;
    if (!e->commitString().isEmpty() || e->replacementLength() > 0) {
        if (e->replacementLength() > 0) {
            m_cursor.setPosition(m_cursor.position() + e->replacementStart());
            m_cursor.setPosition(m_cursor.position() + e->replacementLength(), QTextCursor::KeepAnchor);
        }
        m_preedit.clear();
        insertText(e->commitString());
    }
    m_preedit = e->preeditString();
    update();
    e->accept();
}

QVariant EditorView::inputMethodQuery(Qt::InputMethodQuery q) const
{
    switch (q) {
    case Qt::ImEnabled:
        return true;
    case Qt::ImCursorRectangle:
        return cursorRectangle();
    case Qt::ImFont:
        return font();
    case Qt::ImCursorPosition:
        return m_cursor.positionInBlock();
    case Qt::ImAnchorPosition:
        return m_cursor.anchor() - m_cursor.block().position();
    case Qt::ImSurroundingText:
        return m_cursor.block().text();
    case Qt::ImCurrentSelection:
        return selectedText();
    case Qt::ImHints:
        return int(Qt::ImhMultiLine | Qt::ImhNoPredictiveText);
    default:
        return QQuickPaintedItem::inputMethodQuery(q);
    }
}
