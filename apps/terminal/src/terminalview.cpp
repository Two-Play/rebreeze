/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "terminalview.h"
#include "emulator.h"
#include "pty.h"
#include "shell.h"

#include <QClipboard>
#include <QCursor>
#include <QFileInfo>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QInputMethodEvent>
#include <QPainter>
#include <QPainterPath>
#include <QScreen>
#include <QStyleHints>

#include <algorithm>
#include <cmath>
#include <pwd.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
// the 256 colour table: the scheme's 16, a 6×6×6 cube and 24 greys
QColor xtermColor(int i, const QList<QColor> &base)
{
    if (i < 16) return base.value(i);
    if (i < 232) {
        i -= 16;
        auto level = [](int v) { return v == 0 ? 0 : 55 + v * 40; };
        return QColor(level(i / 36), level((i / 6) % 6), level(i % 6));
    }
    const int g = 8 + (i - 232) * 10;
    return QColor(g, g, g);
}

QColor mix(const QColor &a, const QColor &b, qreal t)
{
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * t, a.greenF() + (b.greenF() - a.greenF()) * t, a.blueF() + (b.blueF() - a.blueF()) * t,
                            a.alphaF() + (b.alphaF() - a.alphaF()) * t);
}

bool isWordChar(QChar c)
{
    return c.isLetterOrNumber() || u"-_./~:@%+=?&#"_s.contains(c);
}

// box-drawing lines and blocks, drawn to fill the cell exactly (from a
// font they often leave gaps or sit at the wrong height)
bool drawBoxChar(QPainter *p, const QRectF &cell, char32_t ch, const QColor &color)
{
    // the weight of each arm: up, down, left, right (1 light, 2 heavy, 3 double)
    struct Box {
        char32_t ch;
        quint8 u, d, l, r;
    };
    static const Box boxes[] = {
        {0x2500, 0, 0, 1, 1}, {0x2501, 0, 0, 2, 2}, {0x2502, 1, 1, 0, 0}, {0x2503, 2, 2, 0, 0}, {0x250c, 0, 1, 0, 1}, {0x250f, 0, 2, 0, 2},
        {0x2510, 0, 1, 1, 0}, {0x2513, 0, 2, 2, 0}, {0x2514, 1, 0, 0, 1}, {0x2517, 2, 0, 0, 2}, {0x2518, 1, 0, 1, 0}, {0x251b, 2, 0, 2, 0},
        {0x251c, 1, 1, 0, 1}, {0x2523, 2, 2, 0, 2}, {0x2524, 1, 1, 1, 0}, {0x252b, 2, 2, 2, 0}, {0x252c, 0, 1, 1, 1}, {0x2533, 0, 2, 2, 2},
        {0x2534, 1, 0, 1, 1}, {0x253b, 2, 0, 2, 2}, {0x253c, 1, 1, 1, 1}, {0x254b, 2, 2, 2, 2}, {0x2550, 0, 0, 3, 3}, {0x2551, 3, 3, 0, 0},
        {0x2554, 0, 3, 0, 3}, {0x2557, 0, 3, 3, 0}, {0x255a, 3, 0, 0, 3}, {0x255d, 3, 0, 3, 0}, {0x2560, 3, 3, 0, 3}, {0x2563, 3, 3, 3, 0},
        {0x2566, 0, 3, 3, 3}, {0x2569, 3, 0, 3, 3}, {0x256c, 3, 3, 3, 3}, {0x2574, 0, 0, 1, 0}, {0x2575, 1, 0, 0, 0}, {0x2576, 0, 0, 0, 1},
        {0x2577, 0, 1, 0, 0},
    };
    const qreal lw = std::max(1.0, std::round(cell.height() / 18));
    const qreal cx = std::floor(cell.center().x()), cy = std::floor(cell.center().y());
    for (const Box &b : boxes) {
        if (b.ch != ch) continue;
        auto arm = [&](int weight, qreal x1, qreal y1, qreal x2, qreal y2, bool vertical) {
            if (!weight) return;
            const qreal w = weight == 2 ? lw * 2 : lw;
            if (weight == 3) {
                const qreal gap = lw * 1.5;
                for (const qreal o : {-gap, gap}) {
                    const QRectF r = vertical ? QRectF(cx + o - lw / 2, std::min(y1, y2), lw, std::abs(y2 - y1)) : QRectF(std::min(x1, x2), cy + o - lw / 2, std::abs(x2 - x1), lw);
                    p->fillRect(r, color);
                }
                return;
            }
            const QRectF r = vertical ? QRectF(cx - w / 2, std::min(y1, y2), w, std::abs(y2 - y1)) : QRectF(std::min(x1, x2), cy - w / 2, std::abs(x2 - x1), w);
            p->fillRect(r, color);
        };
        const qreal ext = lw / 2; // arms meet in the middle without a notch
        arm(b.u, cx, cell.top(), cx, cy + (b.u ? ext : 0), true);
        arm(b.d, cx, cy - (b.d ? ext : 0), cx, cell.bottom(), true);
        arm(b.l, cell.left(), cy, cx + ext, cy, false);
        arm(b.r, cx - ext, cy, cell.right(), cy, false);
        return true;
    }
    // rounded corners ╭ ╮ ╯ ╰
    if (ch >= 0x256d && ch <= 0x2570) {
        const qreal r = std::min(cell.width(), cell.height()) / 2;
        QPainterPath path;
        const QPointF c(cx, cy);
        switch (ch) {
        case 0x256d: path.moveTo(cx, cell.bottom()); path.lineTo(cx, cy + r); path.quadTo(c, QPointF(cx + r, cy)); path.lineTo(cell.right(), cy); break;
        case 0x256e: path.moveTo(cx, cell.bottom()); path.lineTo(cx, cy + r); path.quadTo(c, QPointF(cx - r, cy)); path.lineTo(cell.left(), cy); break;
        case 0x256f: path.moveTo(cx, cell.top()); path.lineTo(cx, cy - r); path.quadTo(c, QPointF(cx - r, cy)); path.lineTo(cell.left(), cy); break;
        default: path.moveTo(cx, cell.top()); path.lineTo(cx, cy - r); path.quadTo(c, QPointF(cx + r, cy)); path.lineTo(cell.right(), cy); break;
        }
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(QPen(color, lw, Qt::SolidLine, Qt::FlatCap));
        p->setBrush(Qt::NoBrush);
        p->translate(lw / 2 - 0.5 * (int(lw) % 2 == 0), 0);
        p->drawPath(path);
        p->restore();
        return true;
    }
    // blocks
    const qreal w = cell.width(), h = cell.height();
    if (ch == 0x2588) { p->fillRect(cell, color); return true; }
    if (ch == 0x2580) { p->fillRect(QRectF(cell.left(), cell.top(), w, std::round(h / 2)), color); return true; }
    if (ch == 0x2594) { p->fillRect(QRectF(cell.left(), cell.top(), w, std::ceil(h / 8)), color); return true; }
    if (ch >= 0x2581 && ch <= 0x2587) { // lower eighths
        const qreal bh = std::round(h * int(ch - 0x2580) / 8);
        p->fillRect(QRectF(cell.left(), cell.bottom() - bh, w, bh), color);
        return true;
    }
    if (ch >= 0x2589 && ch <= 0x258f) { // left eighths
        const qreal bw = w * (8 - int(ch - 0x2588)) / 8;
        p->fillRect(QRectF(cell.left(), cell.top(), bw, h), color);
        return true;
    }
    if (ch == 0x2590) { p->fillRect(QRectF(cell.left() + w / 2, cell.top(), w / 2, h), color); return true; }
    if (ch == 0x2595) { p->fillRect(QRectF(cell.right() - w / 8, cell.top(), w / 8, h), color); return true; }
    if (ch >= 0x2591 && ch <= 0x2593) { // shades
        QColor c = color;
        c.setAlphaF(c.alphaF() * (ch - 0x2590) / 4.0);
        p->fillRect(cell, c);
        return true;
    }
    return false;
}

int pixelSize(qreal points)
{
    const QScreen *screen = QGuiApplication::primaryScreen();
    const qreal dpi = screen ? screen->logicalDotsPerInchY() : 96;
    return std::max(1, int(std::round(points * dpi / 72)));
}

QString defaultShell()
{
    return Shell::login();
}
}

TerminalView::TerminalView(QQuickItem *parent)
    : QQuickPaintedItem(parent)
    , m_emu(new Emulator(80, 24, this))
    , m_pty(new Pty(this))
{
    setFlag(ItemAcceptsInputMethod, true);
    setFlag(ItemIsFocusScope, false);
    setActiveFocusOnTab(true);
    setAcceptedMouseButtons(Qt::AllButtons);
    setAcceptHoverEvents(true);
    setCursor(Qt::IBeamCursor);
    setOpaquePainting(false);
    setFillColor(Qt::transparent);

    m_font = QFont(u"monospace"_s);
    m_font.setStyleHint(QFont::Monospace);
    m_font.setFixedPitch(true);
    m_font.setPixelSize(pixelSize(m_pointSize));
    m_font.setKerning(false);
    // the usual xterm-like colours until the scheme sets its own
    for (const char *c : {"#2e2e2e", "#e05561", "#5fb873", "#e2b85a", "#4aa3f0", "#c376de", "#4fbfc9", "#d4d4d4", "#6e6e6e", "#ff7a85", "#82d895",
                          "#f2cf7a", "#7cbcff", "#dd9cf1", "#7ddbe3", "#ffffff"})
        m_palette << QColor(QLatin1StringView(c));
    updateMetrics();

    connect(m_emu, &Emulator::changed, this, [this] {
        update();
    });
    connect(m_emu, &Emulator::reply, this, [this](const QByteArray &d) {
        m_pty->write(d);
    });
    connect(m_emu, &Emulator::titleChanged, this, &TerminalView::updateTitle);
    connect(m_emu, &Emulator::modesChanged, this, [this] {
        Q_EMIT modesChanged();
        update();
    });
    connect(m_emu, &Emulator::bell, this, &TerminalView::bell);
    connect(m_emu, &Emulator::scrolledIntoHistory, this, [this](int n) {
        // a view scrolled up stays on the same lines while output goes on
        if (m_scrollOffset > 0) m_scrollOffset = std::min(m_scrollOffset + n, m_emu->scrollbackSize());
        Q_EMIT scrollChanged();
    });
    connect(m_pty, &Pty::received, this, [this](const QByteArray &d) {
        m_emu->feed(d);
        m_blinkOn = true;
    });
    connect(m_pty, &Pty::finished, this, [this](int code) {
        m_exitCode = code;
        m_titleTimer.stop();
        Q_EMIT runningChanged();
        Q_EMIT finished(code);
        update();
    });

    m_titleTimer.setInterval(1000);
    connect(&m_titleTimer, &QTimer::timeout, this, &TerminalView::updateTitle);
    m_blinkTimer.setInterval(QGuiApplication::styleHints()->cursorFlashTime() > 0 ? QGuiApplication::styleHints()->cursorFlashTime() / 2 : 530);
    connect(&m_blinkTimer, &QTimer::timeout, this, [this] {
        m_blinkOn = !m_blinkOn;
        update();
    });
}

TerminalView::~TerminalView() = default;

// ---- the program -----------------------------------------------------------

bool TerminalView::running() const
{
    return m_pty->running();
}

bool TerminalView::start()
{
    if (m_started) return false;
    m_started = true;
    updateSize();
    const QString program = m_program.isEmpty() ? defaultShell() : m_program;
    if (!m_pty->start(program, m_arguments, m_workingDirectory, m_emu->columns(), m_emu->rows())) {
        m_exitCode = 127;
        showOutput(u"\x1b[31m"_s + program + u": not found\x1b[0m\r\n"_s);
        Q_EMIT finished(127);
        return false;
    }
    m_titleTimer.start();
    updateTitle();
    Q_EMIT runningChanged();
    return true;
}

void TerminalView::updateTitle()
{
    QString t = m_emu->title();
    if (t.isEmpty()) t = Pty::processName(m_pty->foregroundPid());
    if (t.isEmpty()) t = QFileInfo(m_program.isEmpty() ? defaultShell() : m_program).fileName();
    if (t != m_title) {
        m_title = t;
        Q_EMIT titleChanged();
    }
}

bool TerminalView::hasRunningProcess() const
{
    return m_pty->running() && m_pty->foregroundPid() != m_pty->pid();
}

QString TerminalView::foregroundProcess() const
{
    return Pty::processName(m_pty->foregroundPid());
}

QString TerminalView::currentFolder() const
{
    const QString folder = Pty::processFolder(m_pty->pid());
    return folder.isEmpty() ? m_emu->workingDirectory() : folder;
}

QString TerminalView::screenText() const
{
    return m_emu->screenText();
}

void TerminalView::showOutput(const QString &text)
{
    m_emu->feed(text.toUtf8());
}

void TerminalView::write(const QByteArray &data)
{
    m_pty->write(data);
}

void TerminalView::sendText(const QString &text)
{
    write(text.toUtf8());
    scrollToBottom();
}

// ---- look ------------------------------------------------------------------

void TerminalView::setFontFamily(const QString &family)
{
    if (family.isEmpty() || family == m_font.family()) return;
    m_font.setFamily(family);
    updateMetrics();
}

void TerminalView::setFontPointSize(qreal size)
{
    size = std::clamp(size, 5.0, 72.0);
    if (qFuzzyCompare(size, m_pointSize)) return;
    m_pointSize = size;
    m_font.setPixelSize(pixelSize(size));
    updateMetrics();
}

void TerminalView::updateMetrics()
{
    const QFontMetricsF fm(m_font);
    m_cellW = std::max(fm.horizontalAdvance(u'M'), 1.0);
    m_cellH = std::ceil(fm.height());
    m_ascent = std::round(fm.ascent());
    Q_EMIT fontChanged();
    updateSize();
    update();
}

void TerminalView::setBackground(const QColor &c)
{
    if (c == m_background) return;
    m_background = c;
    m_emu->setReportColors(m_foreground.rgb() & 0xffffff, c.rgb() & 0xffffff);
    Q_EMIT colorsChanged();
    update();
}

void TerminalView::setForeground(const QColor &c)
{
    if (c == m_foreground) return;
    m_foreground = c;
    m_emu->setReportColors(c.rgb() & 0xffffff, m_background.rgb() & 0xffffff);
    Q_EMIT colorsChanged();
    update();
}

void TerminalView::setCursorColor(const QColor &c)
{
    m_cursorColor = c;
    Q_EMIT colorsChanged();
    update();
}

void TerminalView::setSelectionColor(const QColor &c)
{
    m_selectionColor = c;
    Q_EMIT colorsChanged();
    update();
}

void TerminalView::setMatchColor(const QColor &c)
{
    m_matchColor = c;
    Q_EMIT colorsChanged();
    update();
}

QVariantList TerminalView::palette() const
{
    QVariantList out;
    for (const QColor &c : m_palette) out << c;
    return out;
}

void TerminalView::setPalette(const QVariantList &colors)
{
    for (int i = 0; i < std::min<int>(16, colors.size()); ++i) {
        const QColor c = colors[i].value<QColor>();
        if (c.isValid()) m_palette[i] = c;
    }
    Q_EMIT colorsChanged();
    update();
}

void TerminalView::setBackgroundOpacity(qreal o)
{
    m_backgroundOpacity = std::clamp(o, 0.0, 1.0);
    Q_EMIT colorsChanged();
    update();
}

void TerminalView::setPadding(int p)
{
    m_padding = std::max(p, 0);
    updateSize();
    update();
}

void TerminalView::setCursorShape(int s)
{
    m_cursorShape = s;
    Q_EMIT cursorChanged();
    update();
}

void TerminalView::setCursorBlink(bool on)
{
    m_cursorBlink = on;
    restartBlink();
    Q_EMIT cursorChanged();
}

void TerminalView::restartBlink()
{
    m_blinkOn = true;
    if (m_cursorBlink && hasActiveFocus()) m_blinkTimer.start();
    else m_blinkTimer.stop();
    update();
}

int TerminalView::scrollbackLines() const
{
    return m_emu->scrollbackLimit();
}

void TerminalView::setScrollbackLines(int lines)
{
    if (lines == m_emu->scrollbackLimit()) return;
    m_emu->setScrollbackLimit(lines);
    m_scrollOffset = std::min(m_scrollOffset, m_emu->scrollbackSize());
    Q_EMIT scrollbackChanged();
    Q_EMIT scrollChanged();
    update();
}

// ---- size and scrolling ------------------------------------------------------

int TerminalView::columns() const
{
    return m_emu->columns();
}

int TerminalView::rows() const
{
    return m_emu->rows();
}

int TerminalView::historySize() const
{
    return m_emu->scrollbackSize();
}

bool TerminalView::altScreen() const
{
    return m_emu->altScreen();
}

bool TerminalView::mouseReporting() const
{
    return m_emu->mouseMode() != Emulator::MouseOff;
}

void TerminalView::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickPaintedItem::geometryChange(newGeometry, oldGeometry);
    if (newGeometry.size() != oldGeometry.size()) updateSize();
}

void TerminalView::updateSize()
{
    if (width() <= 0 || height() <= 0) return;
    const int cols = std::max(2, int((width() - 2 * m_padding) / m_cellW));
    const int rows = std::max(1, int((height() - 2 * m_padding) / m_cellH));
    if (cols == m_emu->columns() && rows == m_emu->rows()) return;
    m_emu->resize(cols, rows);
    m_pty->resize(cols, rows);
    m_scrollOffset = std::min(m_scrollOffset, m_emu->scrollbackSize());
    Q_EMIT sizeChanged();
    Q_EMIT scrollChanged();
}

void TerminalView::setScrollOffset(int offset)
{
    offset = std::clamp(offset, 0, m_emu->scrollbackSize());
    if (offset == m_scrollOffset) return;
    m_scrollOffset = offset;
    Q_EMIT scrollChanged();
    update();
}

void TerminalView::scrollBy(int lines)
{
    setScrollOffset(m_scrollOffset + lines);
}

void TerminalView::scrollToBottom()
{
    setScrollOffset(0);
}

int TerminalView::firstVisible() const
{
    return m_emu->scrollbackSize() - m_scrollOffset;
}

void TerminalView::clear()
{
    m_emu->clearScrollback();
    m_scrollOffset = 0;
    clearSelection();
    Q_EMIT scrollChanged();
    // Ctrl+L: the shell clears the screen and draws its prompt at the top
    if (!m_emu->altScreen()) write("\x0c");
}

// ---- colours -------------------------------------------------------------------

QColor TerminalView::color(quint32 c, bool foreground) const
{
    if (c & Cell::Rgb) return QColor((c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff);
    if (c & Cell::Indexed) return xtermColor(int(c & 0xff), m_palette);
    return foreground ? m_foreground : m_background;
}

QFont TerminalView::fontFor(quint16 attrs) const
{
    QFont f = m_font;
    if (attrs & Cell::Bold) f.setBold(true);
    if (attrs & Cell::Italic) f.setItalic(true);
    return f;
}

// ---- drawing ---------------------------------------------------------------------

QString TerminalView::lineText(const Line &l, QList<int> *columns)
{
    QString s;
    for (int x = 0; x < l.cells.size(); ++x) {
        const Cell &c = l.cells[x];
        if (c.attrs & Cell::WideTail) continue;
        const QString ch = QString::fromUcs4(&c.ch, 1);
        s += ch;
        if (columns) {
            for (int i = 0; i < ch.size(); ++i) columns->append(x);
        }
    }
    return s;
}

void TerminalView::paint(QPainter *p)
{
    QColor ground = m_background;
    ground.setAlphaF(ground.alphaF() * m_backgroundOpacity);
    p->setCompositionMode(QPainter::CompositionMode_Source);
    p->fillRect(QRectF(0, 0, width(), height()), ground);
    p->setCompositionMode(QPainter::CompositionMode_SourceOver);

    const int rows = m_emu->rows(), cols = m_emu->columns();
    const int first = firstVisible();
    const qint64 dropped = m_emu->dropped();
    const bool reverseScreen = m_emu->reverseVideo();
    const QPair<Pos, Pos> sel = m_selStart < m_selEnd ? qMakePair(m_selStart, m_selEnd) : qMakePair(m_selEnd, m_selStart);
    const bool anySelection = sel.first != sel.second;
    auto x0 = [this](int col) { return std::round(m_padding + col * m_cellW); };

    for (int r = 0; r < rows; ++r) {
        const int index = first + r;
        const Line &line = m_emu->line(index);
        const qint64 global = dropped + index;
        const qreal top = m_padding + r * m_cellH;

        // the places the search text is found in this line
        QList<QPair<int, int>> hits;
        if (!m_findText.isEmpty()) {
            QList<int> colOf;
            const QString t = lineText(line, &colOf);
            const Qt::CaseSensitivity cs = m_findCase ? Qt::CaseSensitive : Qt::CaseInsensitive;
            for (qsizetype i = t.indexOf(m_findText, 0, cs); i >= 0; i = t.indexOf(m_findText, i + 1, cs)) {
                const qsizetype end = i + m_findText.size() - 1;
                hits.append({colOf[i], colOf[std::min(end, colOf.size() - 1)] + 1});
            }
        }
        const bool currentLine = m_match.line == global;

        struct Style {
            QColor fg, bg;
            quint16 attrs;
        };
        QList<Style> styles(cols);
        for (int x = 0; x < cols && x < line.cells.size(); ++x) {
            const Cell &c = line.cells[x];
            QColor fg = color(c.fg, true);
            QColor bg = c.bg == Cell::Default ? QColor() : color(c.bg, false);
            if (bool(c.attrs & Cell::Reverse) != reverseScreen) {
                const QColor oldFg = fg;
                fg = bg.isValid() ? bg : m_background;
                bg = oldFg;
            }
            if (c.attrs & Cell::Dim) fg = mix(fg, bg.isValid() ? bg : m_background, 0.4);
            for (const auto &h : std::as_const(hits)) {
                if (x >= h.first && x < h.second) {
                    const bool current = currentLine && h.first == m_match.col;
                    QColor m = m_matchColor;
                    if (!current) m.setAlphaF(0.4);
                    bg = bg.isValid() ? mix(bg, m, m.alphaF()) : m;
                    if (current) fg = qGray(m_matchColor.rgb()) > 140 ? QColor(Qt::black) : QColor(Qt::white);
                }
            }
            if (anySelection && selected(global, x)) bg = m_selectionColor;
            if (c.attrs & Cell::Hidden) fg = Qt::transparent;
            styles[x] = {fg, bg, c.attrs};
        }

        // backgrounds, in runs of the same colour
        for (int x = 0; x < cols;) {
            const QColor bg = styles[x].bg;
            int end = x + 1;
            while (end < cols && styles[end].bg == bg) ++end;
            if (bg.isValid()) {
                const qreal l = x0(x), rgt = end == cols ? width() - (m_padding > 0 ? m_padding - 0.0 : 0) : x0(end);
                p->fillRect(QRectF(l, top, std::max(rgt - l, 0.0), m_cellH), bg);
            }
            x = end;
        }

        // text: runs of plain characters drawn at once, the others each in its cell
        QString run;
        int runStart = 0;
        QColor runFg;
        quint16 runAttrs = 0;
        auto flush = [&] {
            if (run.isEmpty()) return;
            p->setFont(fontFor(runAttrs));
            p->setPen(runFg);
            p->drawText(QPointF(x0(runStart), top + m_ascent), run);
            run.clear();
        };
        for (int x = 0; x < cols && x < line.cells.size(); ++x) {
            const Cell &c = line.cells[x];
            const Style &st = styles[x];
            if (c.attrs & (Cell::Underline | Cell::Strike) && !(c.attrs & Cell::WideTail)) {
                const int w = c.attrs & Cell::Wide ? 2 : 1;
                p->setPen(QPen(st.fg, std::max(1.0, m_cellH / 16)));
                if (c.attrs & Cell::Underline) {
                    const qreal y = top + m_ascent + std::max(1.0, m_cellH / 10);
                    p->drawLine(QPointF(x0(x), y), QPointF(x0(x + w), y));
                }
                if (c.attrs & Cell::Strike) {
                    const qreal y = top + m_cellH / 2;
                    p->drawLine(QPointF(x0(x), y), QPointF(x0(x + w), y));
                }
            }
            if (c.attrs & Cell::WideTail) continue;
            const quint16 styleAttrs = c.attrs & (Cell::Bold | Cell::Italic);
            const bool plain = c.ch < 0x7f && !(c.attrs & Cell::Wide);
            if (!plain || st.fg != runFg || styleAttrs != runAttrs) flush();
            if (plain) {
                if (run.isEmpty()) {
                    runStart = x;
                    runFg = st.fg;
                    runAttrs = styleAttrs;
                }
                run += QChar(char16_t(c.ch));
            } else {
                const qreal cellsX = x0(x);
                if (c.ch >= 0x2500 && c.ch <= 0x259f
                    && drawBoxChar(p, QRectF(cellsX, top, x0(x + 1) - cellsX, m_cellH), c.ch, st.fg))
                    continue;
                // one character, centred in its one or two cells
                const QString ch = QString::fromUcs4(&c.ch, 1);
                const QFont f = fontFor(styleAttrs);
                p->setFont(f);
                p->setPen(st.fg);
                const qreal cellsW = (c.attrs & Cell::Wide ? 2 : 1) * m_cellW;
                const qreal w = QFontMetricsF(f).horizontalAdvance(ch);
                const qreal dx = w < cellsW ? (cellsW - w) / 2 : 0;
                p->drawText(QPointF(x0(x) + dx, top + m_ascent), ch);
            }
        }
        flush();
    }

    // the cursor
    const int cursorRow = m_emu->cursorY() + m_scrollOffset;
    if (m_emu->cursorVisible() && cursorRow < rows && m_pty->running()) {
        const bool focused = hasActiveFocus();
        const int style = m_emu->cursorStyle();
        const int shape = style == 0 ? m_cursorShape : (style <= 2 ? 0 : style <= 4 ? 2 : 1);
        const bool blinkingStyle = style == 0 ? m_cursorBlink : (style % 2 == 1);
        if (!focused || !blinkingStyle || m_blinkOn) {
            const int cx = m_emu->cursorX();
            const Cell &c = m_emu->line(m_emu->scrollbackSize() + m_emu->cursorY()).cells.value(cx);
            const qreal cw = (c.attrs & Cell::Wide ? 2 : 1) * m_cellW;
            const QRectF cell(x0(cx), m_padding + cursorRow * m_cellH, cw, m_cellH);
            const QColor cc = m_cursorColor.isValid() ? m_cursorColor : m_foreground;
            if (!focused) {
                p->setPen(QPen(cc, 1));
                p->setBrush(Qt::NoBrush);
                p->drawRect(cell.adjusted(0.5, 0.5, -0.5, -0.5));
            } else if (shape == 1) {
                p->fillRect(QRectF(cell.x(), cell.y(), std::max(2.0, m_cellH / 9), m_cellH), cc);
            } else if (shape == 2) {
                const qreal h = std::max(2.0, m_cellH / 9);
                p->fillRect(QRectF(cell.x(), cell.bottom() - h, cw, h), cc);
            } else {
                p->fillRect(cell, cc);
                if (c.ch != U' ') {
                    p->setFont(fontFor(c.attrs & (Cell::Bold | Cell::Italic)));
                    p->setPen(m_background);
                    p->drawText(QPointF(cell.x(), cell.y() + m_ascent), QString::fromUcs4(&c.ch, 1));
                }
            }
        }
    }
}

// ---- selection -----------------------------------------------------------------

TerminalView::Pos TerminalView::posAt(QPointF p, bool clampToScreen) const
{
    Q_UNUSED(clampToScreen)
    const int col = std::clamp(int(std::round((p.x() - m_padding) / m_cellW)), 0, m_emu->columns());
    const int row = std::clamp(int(std::floor((p.y() - m_padding) / m_cellH)), 0, m_emu->rows() - 1);
    return {m_emu->dropped() + firstVisible() + row, col};
}

QPoint TerminalView::cellAt(QPointF p) const
{
    const int col = std::clamp(int((p.x() - m_padding) / m_cellW), 0, m_emu->columns() - 1);
    const int row = std::clamp(int((p.y() - m_padding) / m_cellH), 0, m_emu->rows() - 1);
    return {col, row};
}

bool TerminalView::selected(qint64 line, int col) const
{
    const Pos a = std::min(m_selStart, m_selEnd), b = std::max(m_selStart, m_selEnd);
    const Pos here{line, col};
    return !(here < a) && here < b;
}

void TerminalView::expandSelection()
{
    // from the anchor to m_selEnd, in words or lines
    Pos a = std::min(m_selAnchor, m_selEnd), b = std::max(m_selAnchor, m_selEnd);
    const qint64 dropped = m_emu->dropped();
    if (m_selMode == 2) {
        a.col = 0;
        b.col = m_emu->columns();
    } else if (m_selMode == 1) {
        auto cellsOf = [&](qint64 line) -> const QList<Cell> & { return m_emu->line(int(line - dropped)).cells; };
        auto charAt = [&](const QList<Cell> &cells, int x) { return x >= 0 && x < cells.size() ? QChar(char16_t(cells[x].ch > 0xffff ? u'x' : cells[x].ch)) : QChar(); };
        const QList<Cell> &ca = cellsOf(a.line);
        if (isWordChar(charAt(ca, a.col))) {
            while (a.col > 0 && isWordChar(charAt(ca, a.col - 1))) --a.col;
        }
        const QList<Cell> &cb = cellsOf(b.line);
        int x = std::max(b.col - (b == a ? 0 : 1), 0);
        if (isWordChar(charAt(cb, x))) {
            while (x + 1 < cb.size() && isWordChar(charAt(cb, x + 1))) ++x;
        }
        b.col = std::min(x + 1, int(cb.size()));
    }
    m_selStart = a;
    m_selEnd = b;
    Q_EMIT selectionChanged();
    update();
}

void TerminalView::clearSelection()
{
    if (m_selStart == m_selEnd) return;
    m_selStart = m_selEnd = m_selAnchor = {};
    Q_EMIT selectionChanged();
    update();
}

void TerminalView::selectAll()
{
    m_selMode = 0;
    m_selStart = {m_emu->dropped(), 0};
    m_selEnd = {m_emu->dropped() + m_emu->lineCount() - 1, m_emu->columns()};
    Q_EMIT selectionChanged();
    finishSelection();
    update();
}

QString TerminalView::selectedText() const
{
    const Pos a = std::min(m_selStart, m_selEnd), b = std::max(m_selStart, m_selEnd);
    if (a == b) return {};
    const qint64 dropped = m_emu->dropped();
    QString out;
    for (qint64 g = std::max(a.line, dropped); g <= b.line; ++g) {
        const int index = int(g - dropped);
        if (index >= m_emu->lineCount()) break;
        const Line &l = m_emu->line(index);
        const int from = g == a.line ? a.col : 0;
        const int to = g == b.line ? b.col : int(l.cells.size());
        QString part;
        for (int x = from; x < to && x < l.cells.size(); ++x) {
            if (l.cells[x].attrs & Cell::WideTail) continue;
            part += QString::fromUcs4(&l.cells[x].ch, 1);
        }
        const bool continues = l.wrapped && g != b.line;
        if (!continues) {
            while (part.endsWith(u' ')) part.chop(1);
        }
        out += part;
        if (g != b.line && !continues) out += u'\n';
    }
    // empty lines at the end (select all) are not wanted
    while (out.endsWith(u'\n')) out.chop(1);
    return out;
}

void TerminalView::finishSelection()
{
    const QString text = selectedText();
    if (text.isEmpty()) return;
    QClipboard *cb = QGuiApplication::clipboard();
    if (cb->supportsSelection()) cb->setText(text, QClipboard::Selection);
    if (m_copyOnSelect) cb->setText(text, QClipboard::Clipboard);
}

void TerminalView::copy()
{
    const QString text = selectedText();
    if (!text.isEmpty()) QGuiApplication::clipboard()->setText(text, QClipboard::Clipboard);
}

void TerminalView::paste()
{
    pasteText(QGuiApplication::clipboard()->text(QClipboard::Clipboard));
}

void TerminalView::pasteText(const QString &text)
{
    if (text.isEmpty() || !m_pty->running()) return;
    QString t = text;
    t.replace(u"\r\n"_s, u"\r"_s).replace(u'\n', u'\r');
    QByteArray data = t.toUtf8();
    if (m_emu->bracketedPaste()) {
        // a pasted "end of paste" must not end the block early
        data.replace("\x1b[201~", "");
        data = "\x1b[200~" + data + "\x1b[201~";
    }
    write(data);
    scrollToBottom();
}

// ---- searching -----------------------------------------------------------------

bool TerminalView::find(const QString &text, bool caseSensitive, bool forward)
{
    const bool same = text == m_findText && caseSensitive == m_findCase;
    m_findText = text;
    m_findCase = caseSensitive;
    if (text.isEmpty()) {
        clearFind();
        return false;
    }
    const Qt::CaseSensitivity cs = caseSensitive ? Qt::CaseSensitive : Qt::CaseInsensitive;
    const qint64 dropped = m_emu->dropped();
    const int count = m_emu->lineCount();

    // every match, top to bottom
    struct Hit {
        qint64 line;
        int col;
        int length;
    };
    QList<Hit> hits;
    for (int i = 0; i < count; ++i) {
        QList<int> colOf;
        const QString t = lineText(m_emu->line(i), &colOf);
        for (qsizetype at = t.indexOf(text, 0, cs); at >= 0; at = t.indexOf(text, at + 1, cs)) {
            const int endCol = colOf[std::min(at + text.size() - 1, colOf.size() - 1)] + 1;
            hits.append({dropped + i, colOf[at], endCol - colOf[at]});
        }
    }
    m_matchCount = int(hits.size());
    if (hits.isEmpty()) {
        m_match = {-1, 0};
        m_matchIndex = 0;
        Q_EMIT findChanged();
        update();
        return false;
    }

    // the next one from the shown match on; a new search starts at the
    // bottom and goes up (the newest output first)
    int pick = -1;
    const Pos current = m_match;
    const bool haveCurrent = current.line >= dropped;
    if (!haveCurrent) {
        pick = forward ? 0 : int(hits.size()) - 1;
    } else if (same) {
        if (forward) {
            for (int i = 0; i < hits.size(); ++i)
                if (current < Pos{hits[i].line, hits[i].col}) {
                    pick = i;
                    break;
                }
            if (pick < 0) pick = 0;
        } else {
            for (int i = int(hits.size()) - 1; i >= 0; --i)
                if (Pos{hits[i].line, hits[i].col} < current) {
                    pick = i;
                    break;
                }
            if (pick < 0) pick = int(hits.size()) - 1;
        }
    } else {
        // the text changed while typing: stay at the shown match if it still fits
        for (int i = int(hits.size()) - 1; i >= 0; --i)
            if (!(current < Pos{hits[i].line, hits[i].col})) {
                pick = i;
                break;
            }
        if (pick < 0) pick = int(hits.size()) - 1;
    }
    m_match = {hits[pick].line, hits[pick].col};
    m_matchLength = hits[pick].length;
    m_matchIndex = pick + 1;

    // scroll so the match can be seen, in the middle if it was far off
    const int index = int(m_match.line - dropped);
    const int first = firstVisible();
    if (index < first || index >= first + m_emu->rows()) {
        const int wantedFirst = std::clamp(index - m_emu->rows() / 2, 0, m_emu->scrollbackSize());
        setScrollOffset(m_emu->scrollbackSize() - wantedFirst);
    }
    Q_EMIT findChanged();
    update();
    return true;
}

void TerminalView::clearFind()
{
    m_findText.clear();
    m_match = {-1, 0};
    m_matchCount = m_matchIndex = 0;
    Q_EMIT findChanged();
    update();
}

// ---- keyboard --------------------------------------------------------------------

bool TerminalView::event(QEvent *e)
{
    if (e->type() == QEvent::ShortcutOverride) {
        // keys go to the program, except the window's own shortcuts
        // (Ctrl+Shift+…, Ctrl+Tab, zoom, Ctrl+Alt+number)
        auto *k = static_cast<QKeyEvent *>(e);
        const auto mods = k->modifiers();
        const bool ctrl = mods & Qt::ControlModifier, shift = mods & Qt::ShiftModifier, alt = mods & Qt::AltModifier;
        const int key = k->key();
        bool app = false;
        if (ctrl && shift && key >= Qt::Key_A && key <= Qt::Key_Z) app = true;
        if (ctrl && (key == Qt::Key_Tab || key == Qt::Key_Backtab)) app = true;
        if (ctrl && !alt && (key == Qt::Key_Plus || key == Qt::Key_Equal || key == Qt::Key_Minus || key == Qt::Key_0 || key == Qt::Key_Comma)) app = true;
        if (ctrl && alt && key >= Qt::Key_1 && key <= Qt::Key_9) app = true;
        if (!app) {
            e->accept();
            return true;
        }
    }
    return QQuickPaintedItem::event(e);
}

void TerminalView::keyPressEvent(QKeyEvent *e)
{
    const auto mods = e->modifiers();
    const bool shift = mods & Qt::ShiftModifier, ctrl = mods & Qt::ControlModifier, alt = mods & Qt::AltModifier;
    const int key = e->key();

    // the view itself: Shift + page keys scroll back
    if (shift && !ctrl && !alt) {
        if (key == Qt::Key_PageUp) {
            scrollBy(std::max(m_emu->rows() - 1, 1));
            return;
        }
        if (key == Qt::Key_PageDown) {
            scrollBy(-std::max(m_emu->rows() - 1, 1));
            return;
        }
        if (key == Qt::Key_Insert) {
            QClipboard *cb = QGuiApplication::clipboard();
            pasteText(cb->text(cb->supportsSelection() ? QClipboard::Selection : QClipboard::Clipboard));
            return;
        }
    }

    const int m = 1 + (shift ? 1 : 0) + (alt ? 2 : 0) + (ctrl ? 4 : 0);
    const QByteArray mod = QByteArray::number(m);
    QByteArray seq;
    auto cursorKey = [&](char final) {
        if (m > 1) seq = "\x1b[1;" + mod + final;
        else if (m_emu->appCursorKeys()) seq = QByteArray("\x1bO") + final;
        else seq = QByteArray("\x1b[") + final;
    };
    auto tilde = [&](int n) { seq = "\x1b[" + QByteArray::number(n) + (m > 1 ? ";" + mod : QByteArray()) + '~'; };
    auto function = [&](char final) { seq = m > 1 ? "\x1b[1;" + mod + final : QByteArray("\x1bO") + final; };

    switch (key) {
    case Qt::Key_Up: cursorKey('A'); break;
    case Qt::Key_Down: cursorKey('B'); break;
    case Qt::Key_Right: cursorKey('C'); break;
    case Qt::Key_Left: cursorKey('D'); break;
    case Qt::Key_Home: cursorKey('H'); break;
    case Qt::Key_End: cursorKey('F'); break;
    case Qt::Key_Insert: tilde(2); break;
    case Qt::Key_Delete: tilde(3); break;
    case Qt::Key_PageUp: tilde(5); break;
    case Qt::Key_PageDown: tilde(6); break;
    case Qt::Key_F1: function('P'); break;
    case Qt::Key_F2: function('Q'); break;
    case Qt::Key_F3: function('R'); break;
    case Qt::Key_F4: function('S'); break;
    case Qt::Key_F5: tilde(15); break;
    case Qt::Key_F6: tilde(17); break;
    case Qt::Key_F7: tilde(18); break;
    case Qt::Key_F8: tilde(19); break;
    case Qt::Key_F9: tilde(20); break;
    case Qt::Key_F10: tilde(21); break;
    case Qt::Key_F11: tilde(23); break;
    case Qt::Key_F12: tilde(24); break;
    case Qt::Key_Return:
    case Qt::Key_Enter: seq = alt ? "\x1b\r" : "\r"; break;
    case Qt::Key_Backspace: seq = ctrl ? "\x08" : "\x7f"; if (alt) seq.prepend('\x1b'); break;
    case Qt::Key_Tab: seq = shift ? "\x1b[Z" : "\t"; break;
    case Qt::Key_Backtab: seq = "\x1b[Z"; break;
    case Qt::Key_Escape: seq = "\x1b"; break;
    default: {
        const QString text = e->text();
        if (ctrl && alt && !text.isEmpty() && text.at(0).isPrint()) {
            // AltGr on some layouts
            seq = text.toUtf8();
        } else if (ctrl) {
            char c = 0;
            if (!text.isEmpty() && text.at(0).unicode() < 0x20) c = char(text.at(0).unicode());
            else if (key >= Qt::Key_A && key <= Qt::Key_Z) c = char(key - Qt::Key_A + 1);
            else if (key == Qt::Key_Space || key == Qt::Key_At || key == Qt::Key_2) c = 0;
            else if (key == Qt::Key_BracketLeft || key == Qt::Key_3) c = 0x1b;
            else if (key == Qt::Key_Backslash || key == Qt::Key_4) c = 0x1c;
            else if (key == Qt::Key_BracketRight || key == Qt::Key_5) c = 0x1d;
            else if (key == Qt::Key_AsciiCircum || key == Qt::Key_6) c = 0x1e;
            else if (key == Qt::Key_Underscore || key == Qt::Key_Minus || key == Qt::Key_Slash || key == Qt::Key_7) c = 0x1f;
            else if (key == Qt::Key_Question || key == Qt::Key_8) c = 0x7f;
            else if (!text.isEmpty()) {
                seq = text.toUtf8();
                break;
            } else {
                e->ignore();
                return;
            }
            seq = QByteArray(1, c);
            if (alt) seq.prepend('\x1b');
        } else if (!text.isEmpty()) {
            seq = text.toUtf8();
            if (alt) seq.prepend('\x1b');
        } else {
            e->ignore();
            return;
        }
    }
    }
    write(seq);
    scrollToBottom();
    restartBlink();
    e->accept();
}

void TerminalView::inputMethodEvent(QInputMethodEvent *e)
{
    if (!e->commitString().isEmpty()) {
        write(e->commitString().toUtf8());
        scrollToBottom();
    }
    e->accept();
}

QVariant TerminalView::inputMethodQuery(Qt::InputMethodQuery query) const
{
    switch (query) {
    case Qt::ImEnabled:
        return true;
    case Qt::ImCursorRectangle:
    case Qt::ImInputItemClipRectangle:
        return QRectF(m_padding + m_emu->cursorX() * m_cellW, m_padding + (m_emu->cursorY() + m_scrollOffset) * m_cellH, m_cellW, m_cellH);
    case Qt::ImFont:
        return m_font;
    case Qt::ImHints:
        return int(Qt::ImhNoPredictiveText | Qt::ImhNoAutoUppercase);
    default:
        return QQuickPaintedItem::inputMethodQuery(query);
    }
}

void TerminalView::focusInEvent(QFocusEvent *e)
{
    QQuickPaintedItem::focusInEvent(e);
    restartBlink();
}

void TerminalView::focusOutEvent(QFocusEvent *e)
{
    QQuickPaintedItem::focusOutEvent(e);
    restartBlink();
}

// ---- mouse -------------------------------------------------------------------------

void TerminalView::sendMouse(int button, QPointF p, bool press, Qt::KeyboardModifiers mods, bool motion)
{
    const QPoint c = cellAt(p);
    int b = button;
    if (motion) b += 32;
    if (mods & Qt::ShiftModifier) b += 4;
    if (mods & (Qt::AltModifier | Qt::MetaModifier)) b += 8;
    if (mods & Qt::ControlModifier) b += 16;
    if (m_emu->sgrMouse()) {
        write("\x1b[<" + QByteArray::number(b) + ';' + QByteArray::number(c.x() + 1) + ';' + QByteArray::number(c.y() + 1) + (press ? 'M' : 'm'));
    } else {
        if (!press) b = (b & ~3) | 3;
        QByteArray d("\x1b[M");
        d += char(32 + b);
        d += char(std::min(32 + c.x() + 1, 255));
        d += char(std::min(32 + c.y() + 1, 255));
        write(d);
    }
}

static int buttonNumber(Qt::MouseButton b)
{
    switch (b) {
    case Qt::LeftButton: return 0;
    case Qt::MiddleButton: return 1;
    case Qt::RightButton: return 2;
    default: return -1;
    }
}

void TerminalView::mousePressEvent(QMouseEvent *e)
{
    forceActiveFocus(Qt::MouseFocusReason);
    const QPointF p = e->position();
    e->accept();
    if (mouseReporting() && !(e->modifiers() & Qt::ShiftModifier)) {
        const int b = buttonNumber(e->button());
        if (b >= 0) {
            m_mouseButtonDown = b;
            m_lastMouseCell = cellAt(p);
            sendMouse(b, p, true, e->modifiers());
        }
        return;
    }
    if (e->button() == Qt::LeftButton) {
        if (m_lastDoubleClick.isValid() && m_lastDoubleClick.elapsed() < QGuiApplication::styleHints()->mouseDoubleClickInterval()) {
            // third click: the whole line
            m_selMode = 2;
            m_selAnchor = m_selEnd = posAt(p);
            expandSelection();
            m_lastDoubleClick.invalidate();
            finishSelection();
            return;
        }
        if (e->modifiers() & Qt::ShiftModifier && hasSelection()) {
            m_selEnd = posAt(p);
            m_selAnchor = m_selStart;
            expandSelection();
            finishSelection();
            return;
        }
        m_selMode = 0;
        const bool had = hasSelection();
        m_selAnchor = m_selStart = m_selEnd = posAt(p);
        m_selecting = true;
        if (had) Q_EMIT selectionChanged();
        update();
    } else if (e->button() == Qt::MiddleButton) {
        QClipboard *cb = QGuiApplication::clipboard();
        if (cb->supportsSelection()) pasteText(cb->text(QClipboard::Selection));
    } else if (e->button() == Qt::RightButton) {
        Q_EMIT contextMenuRequested(p.x(), p.y());
    }
}

void TerminalView::mouseDoubleClickEvent(QMouseEvent *e)
{
    if (mouseReporting() && !(e->modifiers() & Qt::ShiftModifier)) {
        mousePressEvent(e);
        return;
    }
    if (e->button() != Qt::LeftButton) return;
    m_selMode = 1;
    m_selAnchor = m_selEnd = posAt(e->position());
    // the word under the pointer: from its cell, not the nearest border
    m_selAnchor.col = m_selEnd.col = cellAt(e->position()).x();
    expandSelection();
    m_selecting = true;
    m_lastDoubleClick.start();
    e->accept();
}

void TerminalView::mouseMoveEvent(QMouseEvent *e)
{
    const QPointF p = e->position();
    if (m_mouseButtonDown >= 0) {
        if (m_emu->mouseMode() >= Emulator::MouseDrag && cellAt(p) != m_lastMouseCell) {
            m_lastMouseCell = cellAt(p);
            sendMouse(m_mouseButtonDown, p, true, e->modifiers(), true);
        }
        return;
    }
    if (!m_selecting) return;
    // dragging past the top or bottom scrolls
    if (p.y() < 0) scrollBy(1);
    else if (p.y() > height()) scrollBy(-1);
    m_selEnd = posAt(p);
    if (m_selMode == 1) m_selEnd.col = std::min(cellAt(p).x() + (m_selEnd < m_selAnchor ? 0 : 1), m_emu->columns());
    if (m_selMode == 0) {
        m_selStart = m_selAnchor;
        Q_EMIT selectionChanged();
        update();
    } else {
        expandSelection();
    }
}

void TerminalView::mouseReleaseEvent(QMouseEvent *e)
{
    if (m_mouseButtonDown >= 0) {
        sendMouse(m_mouseButtonDown, e->position(), false, e->modifiers());
        m_mouseButtonDown = -1;
        return;
    }
    if (m_selecting) {
        m_selecting = false;
        finishSelection();
    }
}

void TerminalView::hoverMoveEvent(QHoverEvent *e)
{
    if (m_emu->mouseMode() == Emulator::MouseMotion) {
        const QPoint c = cellAt(e->position());
        if (c != m_lastMouseCell) {
            m_lastMouseCell = c;
            sendMouse(3, e->position(), true, e->modifiers(), true);
        }
    }
}

void TerminalView::wheelEvent(QWheelEvent *e)
{
    e->accept();
    if (e->modifiers() & Qt::ControlModifier) {
        if (e->angleDelta().y() != 0) Q_EMIT zoomRequested(e->angleDelta().y() > 0 ? 1 : -1);
        return;
    }
    // three lines a notch, or by pixels from a touchpad
    if (!e->pixelDelta().isNull()) m_wheelRest += e->pixelDelta().y() / m_cellH;
    else m_wheelRest += e->angleDelta().y() / 40.0;
    const int lines = int(m_wheelRest);
    if (lines == 0) return;
    m_wheelRest -= lines;

    if (mouseReporting() && !(e->modifiers() & Qt::ShiftModifier)) {
        for (int i = 0; i < std::max(1, std::abs(lines) / 3); ++i) sendMouse(lines > 0 ? 64 : 65, e->position(), true, e->modifiers());
    } else if (m_emu->altScreen()) {
        // less, man and the like: the wheel moves with the arrow keys
        const QByteArray key = m_emu->appCursorKeys() ? (lines > 0 ? "\x1bOA" : "\x1bOB") : (lines > 0 ? "\x1b[A" : "\x1b[B");
        write(key.repeated(std::abs(lines)));
    } else {
        scrollBy(lines);
    }
}
