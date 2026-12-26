/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "emulator.h"

#include <QChar>
#include <QUrl>

#include <algorithm>

namespace
{
// how many cells a character takes: 0 for combining marks, 2 for East
// Asian wide characters and emoji
int charWidth(char32_t c)
{
    if (c < 0x300) return 1;
    switch (QChar::category(c)) {
    case QChar::Mark_NonSpacing:
    case QChar::Mark_Enclosing:
    case QChar::Other_Format:
        return 0;
    default:
        break;
    }
    if ((c >= 0x1100 && c <= 0x115f) || c == 0x2329 || c == 0x232a || (c >= 0x231a && c <= 0x231b) || (c >= 0x23e9 && c <= 0x23ec)
        || (c >= 0x2614 && c <= 0x2615) || (c >= 0x2648 && c <= 0x2653) || c == 0x26a1 || (c >= 0x26aa && c <= 0x26ab) || (c >= 0x26bd && c <= 0x26be)
        || (c >= 0x26c4 && c <= 0x26c5) || c == 0x26d4 || c == 0x26ea || (c >= 0x26f2 && c <= 0x26f5) || c == 0x26fa || c == 0x26fd || c == 0x2705
        || (c >= 0x270a && c <= 0x270b) || c == 0x2728 || c == 0x274c || c == 0x274e || (c >= 0x2753 && c <= 0x2755) || c == 0x2757
        || (c >= 0x2795 && c <= 0x2797) || c == 0x27b0 || c == 0x27bf || (c >= 0x2b1b && c <= 0x2b1c) || c == 0x2b50 || c == 0x2b55
        || (c >= 0x2e80 && c <= 0x303e) || (c >= 0x3041 && c <= 0x33ff) || (c >= 0x3400 && c <= 0x4dbf) || (c >= 0x4e00 && c <= 0x9fff)
        || (c >= 0xa000 && c <= 0xa4cf) || (c >= 0xa960 && c <= 0xa97f) || (c >= 0xac00 && c <= 0xd7a3) || (c >= 0xf900 && c <= 0xfaff)
        || (c >= 0xfe10 && c <= 0xfe19) || (c >= 0xfe30 && c <= 0xfe6f) || (c >= 0xff00 && c <= 0xff60) || (c >= 0xffe0 && c <= 0xffe6)
        || (c >= 0x1f004 && c <= 0x1f004) || c == 0x1f0cf || c == 0x1f18e || (c >= 0x1f191 && c <= 0x1f19a) || (c >= 0x1f200 && c <= 0x1f251)
        || (c >= 0x1f300 && c <= 0x1f64f) || (c >= 0x1f680 && c <= 0x1f6ff) || (c >= 0x1f7e0 && c <= 0x1f7eb) || (c >= 0x1f90c && c <= 0x1f9ff)
        || (c >= 0x1fa70 && c <= 0x1faff) || (c >= 0x20000 && c <= 0x3fffd))
        return 2;
    return 1;
}

// the DEC special graphics set (ESC ( 0): lines and corners for boxes
char32_t decGraphics(char32_t c)
{
    static const char32_t map[] = {
        0x25c6, 0x2592, 0x2409, 0x240c, 0x240d, 0x240a, 0x00b0, 0x00b1, // ` a b c d e f g
        0x2424, 0x240b, 0x2518, 0x2510, 0x250c, 0x2514, 0x253c, 0x23ba, // h i j k l m n o
        0x23bb, 0x2500, 0x23bc, 0x23bd, 0x251c, 0x2524, 0x2534, 0x252c, // p q r s t u v w
        0x2502, 0x2264, 0x2265, 0x03c0, 0x2260, 0x00a3, 0x00b7, // x y z { | } ~
    };
    if (c >= 0x60 && c <= 0x7e) return map[c - 0x60];
    return c;
}
}

QString Line::text() const
{
    QString s;
    s.reserve(cells.size());
    for (const Cell &c : cells) {
        if (c.attrs & Cell::WideTail) continue;
        s += QString::fromUcs4(&c.ch, 1);
    }
    return s;
}

Emulator::Emulator(int columns, int rows, QObject *parent)
    : QObject(parent)
    , m_cols(std::max(columns, 2))
    , m_rows(std::max(rows, 1))
{
    reset();
}

void Emulator::reset()
{
    m_lines.clear();
    m_altLines.clear();
    m_fg = m_bg = Cell::Default;
    m_attrs = 0;
    for (int i = 0; i < m_rows; ++i) {
        m_lines.append(blankLine());
        m_altLines.append(blankLine());
    }
    m_x = m_y = 0;
    m_pendingWrap = false;
    m_top = 0;
    m_bottom = m_rows - 1;
    m_charsets[0] = m_charsets[1] = 0;
    m_activeCharset = 0;
    m_alt = false;
    m_autoWrap = true;
    m_originMode = m_insertMode = m_newLineMode = false;
    m_cursorVisible = true;
    m_appCursor = m_bracketedPaste = m_sgrMouse = m_reverseVideo = false;
    m_mouse = MouseOff;
    m_cursorStyle = 0;
    m_saved = m_savedAlt = Cursor();
    m_state = Ground;
    resetTabs();
    Q_EMIT modesChanged();
    Q_EMIT changed();
}

void Emulator::clearScrollback()
{
    m_dropped += qint64(m_history.size());
    m_history.clear();
    Q_EMIT changed();
}

void Emulator::setScrollbackLimit(int lines)
{
    m_scrollbackLimit = std::max(lines, 0);
    while (int(m_history.size()) > m_scrollbackLimit) {
        m_history.pop_front();
        ++m_dropped;
    }
}

const Line &Emulator::line(int index) const
{
    const int h = int(m_history.size());
    if (index < h) return m_history[std::max(index, 0)];
    return screen()[std::clamp(index - h, 0, m_rows - 1)];
}

QString Emulator::screenText() const
{
    QStringList out;
    for (const Line &l : screen()) {
        QString t = l.text();
        while (t.endsWith(u' ')) t.chop(1);
        out << t;
    }
    while (!out.isEmpty() && out.last().isEmpty()) out.removeLast();
    return out.join(u'\n');
}

Cell Emulator::blankCell() const
{
    Cell c;
    c.bg = m_bg; // erasing fills with the current background (bce)
    return c;
}

Line Emulator::blankLine() const
{
    Line l;
    l.cells.fill(blankCell(), m_cols);
    return l;
}

void Emulator::resetTabs()
{
    m_tabs.fill(false, m_cols);
    for (int i = 8; i < m_cols; i += 8) m_tabs[i] = true;
}

void Emulator::pushHistory(const Line &l)
{
    if (m_scrollbackLimit <= 0) {
        ++m_dropped;
        return;
    }
    m_history.push_back(l);
    if (int(m_history.size()) > m_scrollbackLimit) {
        m_history.pop_front();
        ++m_dropped;
    }
}

// ---- size ----------------------------------------------------------------

void Emulator::resize(int columns, int rows)
{
    columns = std::max(columns, 2);
    rows = std::max(rows, 1);
    if (columns == m_cols && rows == m_rows) return;

    auto fitColumns = [&](Line &l) {
        if (l.cells.size() > columns) {
            l.cells.resize(columns);
            if (l.cells.last().attrs & Cell::Wide) l.cells.last() = Cell();
        } else {
            while (l.cells.size() < columns) l.cells.append(Cell());
        }
    };
    for (Line &l : m_lines) fitColumns(l);
    for (Line &l : m_altLines) fitColumns(l);
    // the scrollback keeps its lines in full length (the view cuts them when
    // drawing), so narrowing the window and widening it again loses nothing there
    m_cols = columns;

    // fewer rows: the lines above the cursor go into the scrollback, the
    // empty ones below it go away
    auto fitRows = [&](QList<Line> &lines, int &cursorY, bool keepHistory) {
        while (lines.size() > rows) {
            if (lines.size() - 1 > cursorY) {
                // an empty line under the cursor
                const Line &last = lines.last();
                const bool empty = std::all_of(last.cells.begin(), last.cells.end(), [](const Cell &c) { return c.ch == U' ' && c.bg == Cell::Default; });
                if (empty) {
                    lines.removeLast();
                    continue;
                }
            }
            if (keepHistory) pushHistory(lines.first());
            lines.removeFirst();
            --cursorY;
        }
        // more rows: lines come back from the scrollback
        while (lines.size() < rows) {
            if (keepHistory && !m_history.empty()) {
                Line back = m_history.back();
                m_history.pop_back();
                fitColumns(back);
                lines.prepend(back);
                ++cursorY;
            } else {
                Line l;
                l.cells.fill(Cell(), columns);
                lines.append(l);
            }
        }
        cursorY = std::clamp(cursorY, 0, rows - 1);
    };
    int altY = m_y;
    int y = m_y;
    fitRows(m_lines, m_alt ? m_saved.y : y, true);
    fitRows(m_altLines, m_alt ? altY : m_savedAlt.y, false);
    m_rows = rows;
    m_y = m_alt ? altY : y;
    m_x = std::clamp(m_x, 0, m_cols - 1);
    m_pendingWrap = false;
    m_top = 0;
    m_bottom = m_rows - 1;
    resetTabs();
    Q_EMIT changed();
}

// ---- parser --------------------------------------------------------------

QByteArray Emulator::pastePayload(const QString &text, bool bracketed)
{
    // every control character goes (ESC first, so no end marker can be built
    // from pieces), except tab; line breaks become CR
    QString t;
    t.reserve(text.size());
    for (int i = 0; i < text.size(); ++i) {
        const QChar c = text[i];
        const ushort u = c.unicode();
        if (u == u'\r') {
            t += u'\r';
            if (i + 1 < text.size() && text[i + 1] == u'\n') ++i;
        } else if (u == u'\n') {
            t += u'\r';
        } else if (u == u'\t' || (u >= 0x20 && u != 0x7f && !(u >= 0x80 && u < 0xa0))) {
            t += c;
        }
    }
    const QByteArray data = t.toUtf8();
    return bracketed ? "\x1b[200~" + data + "\x1b[201~" : data;
}

void Emulator::feed(const QByteArray &data)
{
    for (const char ch : data) {
        const auto b = static_cast<unsigned char>(ch);

        // escape sequences are plain ASCII; they also cancel a broken UTF-8 character
        if (m_state != Ground) {
            if (m_state == Osc || m_state == Dcs) {
                if (b == 0x07) { // BEL ends an OSC
                    if (m_state == Osc) osc();
                    m_state = Ground;
                } else if (b == 0x1b) {
                    m_state = m_state == Osc ? OscEscape : DcsEscape;
                } else if (m_state == Osc && m_osc.size() < 4096) {
                    m_osc += ch;
                }
                continue;
            }
            if (m_state == OscEscape || m_state == DcsEscape) {
                // ESC \ (string terminator)
                if (m_state == OscEscape) osc();
                m_state = Ground;
                if (b != '\\') {
                    m_intermediate.clear();
                    escape(ch);
                }
                continue;
            }
            if (b < 0x20 && b != 0x1b) {
                // controls run in the middle of a sequence
                if (b == 0x18 || b == 0x1a) m_state = Ground; // CAN, SUB
                else control(ch);
                continue;
            }
            if (b == 0x1b) {
                m_state = Escape;
                m_intermediate.clear();
                continue;
            }
            switch (m_state) {
            case Escape:
            case EscapeIntermediate:
                if (b >= 0x20 && b <= 0x2f) {
                    if (m_state == Escape && (b == '(' || b == ')' || b == '*' || b == '+')) {
                        m_charsetSlot = (b == '(' || b == '*') ? 0 : 1;
                        m_state = Charset;
                    } else {
                        if (m_intermediate.size() < 8) m_intermediate += ch;
                        m_state = EscapeIntermediate;
                    }
                } else {
                    m_state = Ground;
                    escape(ch);
                }
                break;
            case Charset:
                m_charsets[m_charsetSlot] = (b == '0') ? 1 : 0;
                m_state = Ground;
                break;
            case Csi:
                if (b >= 0x30 && b <= 0x3f) {
                    if (m_params.isEmpty() && (b == '?' || b == '>' || b == '=' || b == '<')) m_private = ch;
                    else if (m_params.size() < MaxParamBytes) m_params += ch; // the rest of an endless sequence is dropped
                } else if (b >= 0x20 && b <= 0x2f) {
                    if (m_intermediate.size() < 8) m_intermediate += ch;
                } else if (b >= 0x40 && b <= 0x7e) {
                    m_state = Ground;
                    // the numbers (':' as in 38:2::r:g:b is read like ';')
                    m_args.clear();
                    int value = -1;
                    for (const char p : std::as_const(m_params)) {
                        if (p >= '0' && p <= '9') {
                            value = (value < 0 ? 0 : value) * 10 + (p - '0');
                            if (value > 65535) value = 65535;
                        } else if (p == ';' || p == ':') {
                            if (m_args.size() < MaxArgs) m_args << value;
                            value = -1;
                        }
                    }
                    if (m_args.size() < MaxArgs) m_args << value;
                    csi(ch);
                } else {
                    m_state = Ground;
                }
                break;
            default:
                m_state = Ground;
                break;
            }
            continue;
        }

        // ---- ground: text and controls ----
        if (m_utf8Left > 0) {
            if ((b & 0xc0) == 0x80) {
                m_utf8 = (m_utf8 << 6) | (b & 0x3f);
                if (--m_utf8Left == 0) {
                    // overlong forms, surrogates and values past Unicode are not characters
                    const bool valid = m_utf8 >= m_utf8Min && m_utf8 <= 0x10ffff && !(m_utf8 >= 0xd800 && m_utf8 <= 0xdfff);
                    put(valid ? m_utf8 : U'\ufffd');
                }
                continue;
            }
            m_utf8Left = 0;
            put(0xfffd);
        }
        if (b < 0x20 || b == 0x7f) {
            if (b == 0x1b) {
                m_state = Escape;
                m_intermediate.clear();
            } else if (b != 0x7f) {
                control(ch);
            }
        } else if (b < 0x80) {
            put(b);
        } else if ((b & 0xe0) == 0xc0) {
            m_utf8 = b & 0x1f;
            m_utf8Left = 1;
            m_utf8Min = 0x80;
        } else if ((b & 0xf0) == 0xe0) {
            m_utf8 = b & 0x0f;
            m_utf8Left = 2;
            m_utf8Min = 0x800;
        } else if ((b & 0xf8) == 0xf0) {
            m_utf8 = b & 0x07;
            m_utf8Left = 3;
            m_utf8Min = 0x10000;
        } else {
            put(0xfffd);
        }
    }
    Q_EMIT changed();
}

int Emulator::param(int i, int def) const
{
    if (i >= m_args.size() || m_args[i] < 0) return def;
    return m_args[i];
}

// ---- text ----------------------------------------------------------------

void Emulator::put(char32_t ch)
{
    if (m_charsets[m_activeCharset] == 1) ch = decGraphics(ch);
    const int w = charWidth(ch);
    if (w == 0) return; // combining marks are not kept
    QList<Line> &s = screen();

    if (m_pendingWrap && m_autoWrap) {
        s[m_y].wrapped = true;
        newLine();
        m_x = 0;
    }
    m_pendingWrap = false;
    if (w == 2 && m_x == m_cols - 1) {
        if (!m_autoWrap) return;
        s[m_y].cells[m_x] = blankCell();
        s[m_y].wrapped = true;
        newLine();
        m_x = 0;
    }

    QList<Cell> &cells = s[m_y].cells;
    if (m_insertMode) {
        for (int i = 0; i < w; ++i) {
            cells.insert(m_x, blankCell());
            cells.removeLast();
        }
    }
    // overwriting half of a wide character clears the other half
    if (cells[m_x].attrs & Cell::WideTail && m_x > 0) cells[m_x - 1] = blankCell();
    if (cells[m_x + w - 1].attrs & Cell::Wide && m_x + w < m_cols) cells[m_x + w] = blankCell();

    Cell c;
    c.ch = ch;
    c.fg = m_fg;
    c.bg = m_bg;
    c.attrs = m_attrs | (w == 2 ? Cell::Wide : 0);
    cells[m_x] = c;
    if (w == 2) {
        Cell tail = c;
        tail.ch = U' ';
        tail.attrs = m_attrs | Cell::WideTail;
        cells[m_x + 1] = tail;
    }
    m_lastChar = ch;
    m_x += w;
    if (m_x >= m_cols) {
        m_x = m_cols - 1;
        m_pendingWrap = true;
    }
}

void Emulator::control(char c)
{
    switch (c) {
    case 0x07:
        Q_EMIT bell();
        break;
    case 0x08: // backspace
        if (m_x > 0) --m_x;
        m_pendingWrap = false;
        break;
    case 0x09: { // tab
        int x = m_x + 1;
        while (x < m_cols - 1 && !m_tabs.value(x)) ++x;
        m_x = std::min(x, m_cols - 1);
        m_pendingWrap = false;
        break;
    }
    case 0x0a:
    case 0x0b:
    case 0x0c:
        newLine();
        if (m_newLineMode) m_x = 0;
        break;
    case 0x0d:
        m_x = 0;
        m_pendingWrap = false;
        break;
    case 0x0e:
        m_activeCharset = 1;
        break;
    case 0x0f:
        m_activeCharset = 0;
        break;
    default:
        break;
    }
}

// ---- lines and scrolling -------------------------------------------------

void Emulator::newLine()
{
    index();
}

void Emulator::index()
{
    m_pendingWrap = false;
    if (m_y == m_bottom) scrollUp(m_top, m_bottom, 1);
    else if (m_y < m_rows - 1) ++m_y;
}

void Emulator::reverseIndex()
{
    m_pendingWrap = false;
    if (m_y == m_top) scrollDown(m_top, m_bottom, 1);
    else if (m_y > 0) --m_y;
}

void Emulator::scrollUp(int top, int bottom, int n)
{
    QList<Line> &s = screen();
    n = std::clamp(n, 0, bottom - top + 1);
    const bool history = !m_alt && top == 0;
    for (int i = 0; i < n; ++i) {
        if (history) pushHistory(s[top]);
        s.removeAt(top);
        s.insert(bottom, blankLine());
    }
    if (history && n > 0) Q_EMIT scrolledIntoHistory(n);
}

void Emulator::scrollDown(int top, int bottom, int n)
{
    QList<Line> &s = screen();
    n = std::clamp(n, 0, bottom - top + 1);
    for (int i = 0; i < n; ++i) {
        s.removeAt(bottom);
        s.insert(top, blankLine());
    }
}

void Emulator::eraseCells(int y, int from, int to)
{
    QList<Cell> &cells = screen()[y].cells;
    from = std::max(from, 0);
    to = std::min(to, m_cols - 1);
    for (int x = from; x <= to; ++x) cells[x] = blankCell();
    // half a wide character left over at the edges
    if (from > 0 && cells[from - 1].attrs & Cell::Wide) cells[from - 1] = blankCell();
    if (to + 1 < m_cols && cells[to + 1].attrs & Cell::WideTail) cells[to + 1] = blankCell();
    if (to >= m_cols - 1) screen()[y].wrapped = false;
}

void Emulator::moveTo(int x, int y)
{
    const int minY = m_originMode ? m_top : 0;
    const int maxY = m_originMode ? m_bottom : m_rows - 1;
    m_x = std::clamp(x, 0, m_cols - 1);
    m_y = std::clamp(y + (m_originMode ? m_top : 0), minY, maxY);
    m_pendingWrap = false;
}

void Emulator::saveCursor()
{
    Cursor &c = m_alt ? m_savedAlt : m_saved;
    c.x = m_x;
    c.y = m_y;
    c.fg = m_fg;
    c.bg = m_bg;
    c.attrs = m_attrs;
    c.originMode = m_originMode;
    c.pendingWrap = m_pendingWrap;
    c.charsets[0] = m_charsets[0];
    c.charsets[1] = m_charsets[1];
    c.activeCharset = m_activeCharset;
}

void Emulator::restoreCursor()
{
    const Cursor &c = m_alt ? m_savedAlt : m_saved;
    m_x = std::clamp(c.x, 0, m_cols - 1);
    m_y = std::clamp(c.y, 0, m_rows - 1);
    m_fg = c.fg;
    m_bg = c.bg;
    m_attrs = c.attrs;
    m_originMode = c.originMode;
    m_pendingWrap = c.pendingWrap;
    m_charsets[0] = c.charsets[0];
    m_charsets[1] = c.charsets[1];
    m_activeCharset = c.activeCharset;
}

void Emulator::switchScreen(bool alt, bool clear, bool save)
{
    if (alt == m_alt) return;
    if (alt) {
        if (save) saveCursor();
        m_alt = true;
        if (clear) {
            for (Line &l : m_altLines) l = blankLine();
        }
    } else {
        if (clear) {
            for (Line &l : m_altLines) l = blankLine();
        }
        m_alt = false;
        if (save) restoreCursor();
    }
    m_top = 0;
    m_bottom = m_rows - 1;
    m_pendingWrap = false;
    Q_EMIT modesChanged();
}

// ---- escape sequences ----------------------------------------------------

void Emulator::escape(char c)
{
    if (!m_intermediate.isEmpty()) {
        if (m_intermediate == "#" && c == '8') { // DECALN: fill with E
            for (Line &l : screen()) {
                for (Cell &cell : l.cells) {
                    cell = Cell();
                    cell.ch = U'E';
                }
            }
        }
        return;
    }
    switch (c) {
    case '[':
        m_state = Csi;
        m_params.clear();
        m_intermediate.clear();
        m_private = 0;
        break;
    case ']':
        m_state = Osc;
        m_osc.clear();
        break;
    case 'P': // DCS: read and ignored
    case 'X':
    case '^':
    case '_':
        m_state = Dcs;
        break;
    case '7':
        saveCursor();
        break;
    case '8':
        restoreCursor();
        break;
    case 'D':
        index();
        break;
    case 'E':
        index();
        m_x = 0;
        break;
    case 'M':
        reverseIndex();
        break;
    case 'H':
        if (m_x < m_tabs.size()) m_tabs[m_x] = true;
        break;
    case 'c':
        reset();
        break;
    case '=':
    case '>':
        // application keypad: the keypad sends the same as the main keys here
        break;
    default:
        break;
    }
}

void Emulator::csi(char final)
{
    const int n = std::max(param(0, 1), 1);

    if (m_private == '?' && (final == 'h' || final == 'l')) {
        setMode(final == 'h');
        return;
    }
    if (m_private == '>') {
        if (final == 'c') Q_EMIT reply("\x1b[>1;10;0c"); // secondary device attributes
        return; // modifyOtherKeys and similar: not supported
    }
    if (m_private) return;

    if (!m_intermediate.isEmpty()) {
        if (m_intermediate == " " && final == 'q') { // DECSCUSR
            m_cursorStyle = param(0, 0);
            Q_EMIT modesChanged();
        } else if (m_intermediate == "!" && final == 'p') { // DECSTR soft reset
            m_fg = m_bg = Cell::Default;
            m_attrs = 0;
            m_insertMode = m_originMode = false;
            m_autoWrap = true;
            m_cursorVisible = true;
            m_top = 0;
            m_bottom = m_rows - 1;
            m_charsets[0] = m_charsets[1] = 0;
            m_activeCharset = 0;
            Q_EMIT modesChanged();
        }
        return;
    }

    QList<Line> &s = screen();
    switch (final) {
    case '@': { // ICH insert blanks
        QList<Cell> &cells = s[m_y].cells;
        for (int i = 0; i < std::min(n, m_cols - m_x); ++i) {
            cells.insert(m_x, blankCell());
            cells.removeLast();
        }
        m_pendingWrap = false;
        break;
    }
    case 'A':
        m_y = std::max(m_y - n, m_y >= m_top ? m_top : 0);
        m_pendingWrap = false;
        break;
    case 'B':
    case 'e':
        m_y = std::min(m_y + n, m_y <= m_bottom ? m_bottom : m_rows - 1);
        m_pendingWrap = false;
        break;
    case 'C':
    case 'a':
        m_x = std::min(m_x + n, m_cols - 1);
        m_pendingWrap = false;
        break;
    case 'D':
        m_x = std::max(m_x - n, 0);
        m_pendingWrap = false;
        break;
    case 'E':
        m_y = std::min(m_y + n, m_y <= m_bottom ? m_bottom : m_rows - 1);
        m_x = 0;
        m_pendingWrap = false;
        break;
    case 'F':
        m_y = std::max(m_y - n, m_y >= m_top ? m_top : 0);
        m_x = 0;
        m_pendingWrap = false;
        break;
    case 'G':
    case '`':
        m_x = std::clamp(n - 1, 0, m_cols - 1);
        m_pendingWrap = false;
        break;
    case 'H':
    case 'f':
        moveTo(std::max(param(1, 1), 1) - 1, n - 1);
        break;
    case 'I':
        for (int i = 0; i < n; ++i) control('\t');
        break;
    case 'J': {
        const int mode = param(0, 0);
        if (mode == 0) {
            eraseCells(m_y, m_x, m_cols - 1);
            for (int y = m_y + 1; y < m_rows; ++y) s[y] = blankLine();
        } else if (mode == 1) {
            eraseCells(m_y, 0, m_x);
            for (int y = 0; y < m_y; ++y) s[y] = blankLine();
        } else if (mode == 2) {
            for (Line &l : s) l = blankLine();
        } else if (mode == 3) {
            clearScrollback();
        }
        m_pendingWrap = false;
        break;
    }
    case 'K': {
        const int mode = param(0, 0);
        if (mode == 0) eraseCells(m_y, m_x, m_cols - 1);
        else if (mode == 1) eraseCells(m_y, 0, m_x);
        else eraseCells(m_y, 0, m_cols - 1);
        m_pendingWrap = false;
        break;
    }
    case 'L':
        if (m_y >= m_top && m_y <= m_bottom) scrollDown(m_y, m_bottom, n);
        m_x = 0;
        m_pendingWrap = false;
        break;
    case 'M':
        if (m_y >= m_top && m_y <= m_bottom) {
            // deleted lines do not go into the scrollback
            for (int i = 0; i < std::min(n, m_bottom - m_y + 1); ++i) {
                s.removeAt(m_y);
                s.insert(m_bottom, blankLine());
            }
        }
        m_x = 0;
        m_pendingWrap = false;
        break;
    case 'P': { // DCH delete characters
        QList<Cell> &cells = s[m_y].cells;
        for (int i = 0; i < std::min(n, m_cols - m_x); ++i) {
            cells.removeAt(m_x);
            cells.append(blankCell());
        }
        m_pendingWrap = false;
        break;
    }
    case 'S':
        scrollUp(m_top, m_bottom, n);
        break;
    case 'T':
        scrollDown(m_top, m_bottom, n);
        break;
    case 'X':
        eraseCells(m_y, m_x, m_x + n - 1);
        m_pendingWrap = false;
        break;
    case 'Z': { // back tab
        for (int i = 0; i < n; ++i) {
            int x = m_x - 1;
            while (x > 0 && !m_tabs.value(x)) --x;
            m_x = std::max(x, 0);
        }
        m_pendingWrap = false;
        break;
    }
    case 'b': // repeat the last character
        if (m_lastChar) {
            // more than one screen of it shows nothing new
            for (int i = 0; i < std::min(n, m_cols * m_rows); ++i) put(m_lastChar);
        }
        break;
    case 'c':
        if (param(0, 0) == 0) Q_EMIT reply("\x1b[?62;22c"); // VT220 with colours
        break;
    case 'd':
        moveTo(m_x, n - 1);
        break;
    case 'g':
        if (param(0, 0) == 0 && m_x < m_tabs.size()) m_tabs[m_x] = false;
        else if (param(0, 0) == 3) m_tabs.fill(false);
        break;
    case 'h':
    case 'l':
        for (int i = 0; i < m_args.size(); ++i) {
            if (m_args[i] == 4) m_insertMode = final == 'h';
            else if (m_args[i] == 20) m_newLineMode = final == 'h';
        }
        break;
    case 'm':
        sgr();
        break;
    case 'n':
        if (param(0, 0) == 5) {
            Q_EMIT reply("\x1b[0n");
        } else if (param(0, 0) == 6) {
            const int y = m_originMode ? m_y - m_top : m_y;
            Q_EMIT reply(QByteArray("\x1b[") + QByteArray::number(y + 1) + ';' + QByteArray::number(m_x + 1) + 'R');
        }
        break;
    case 'r': {
        const int top = std::max(param(0, 1), 1) - 1;
        const int bottom = std::min(param(1, m_rows), m_rows) - 1;
        if (top < bottom) {
            m_top = top;
            m_bottom = bottom;
            moveTo(0, 0);
        }
        break;
    }
    case 's':
        saveCursor();
        break;
    case 'u':
        restoreCursor();
        break;
    case 't':
        if (param(0, 0) == 18) { // the size in characters
            Q_EMIT reply(QByteArray("\x1b[8;") + QByteArray::number(m_rows) + ';' + QByteArray::number(m_cols) + 't');
        }
        break;
    default:
        break;
    }
}

void Emulator::setMode(bool on)
{
    for (const int mode : std::as_const(m_args)) {
        switch (mode) {
        case 1:
            m_appCursor = on;
            break;
        case 5:
            m_reverseVideo = on;
            break;
        case 6:
            m_originMode = on;
            moveTo(0, 0);
            break;
        case 7:
            m_autoWrap = on;
            break;
        case 25:
            m_cursorVisible = on;
            break;
        case 47:
        case 1047:
            switchScreen(on, mode == 1047 && !on, false);
            break;
        case 1048:
            if (on) saveCursor();
            else restoreCursor();
            break;
        case 1049:
            switchScreen(on, true, true);
            break;
        case 9:
        case 1000:
            m_mouse = on ? MouseClicks : MouseOff;
            break;
        case 1002:
            m_mouse = on ? MouseDrag : MouseOff;
            break;
        case 1003:
            m_mouse = on ? MouseMotion : MouseOff;
            break;
        case 1006:
            m_sgrMouse = on;
            break;
        case 2004:
            m_bracketedPaste = on;
            break;
        default:
            break;
        }
    }
    Q_EMIT modesChanged();
}

void Emulator::sgr()
{
    for (int i = 0; i < m_args.size(); ++i) {
        const int p = m_args[i] < 0 ? 0 : m_args[i];
        // 38/48: extended colours
        auto extended = [&](quint32 &target) {
            const int kind = param(i + 1, -1);
            if (kind == 5) {
                target = Cell::Indexed | quint32(std::clamp(param(i + 2, 0), 0, 255));
                i += 2;
            } else if (kind == 2) {
                // 38;2;r;g;b – and 38:2:id:r:g:b, which has one number more
                int at = i + 2;
                if (m_args.size() - at >= 4 && m_params.contains(':')) ++at;
                const int r = std::clamp(param(at, 0), 0, 255), g = std::clamp(param(at + 1, 0), 0, 255), b = std::clamp(param(at + 2, 0), 0, 255);
                target = Cell::Rgb | quint32(r << 16 | g << 8 | b);
                i = at + 2;
            }
        };
        switch (p) {
        case 0:
            m_fg = m_bg = Cell::Default;
            m_attrs = 0;
            break;
        case 1:
            m_attrs |= Cell::Bold;
            break;
        case 2:
            m_attrs |= Cell::Dim;
            break;
        case 3:
            m_attrs |= Cell::Italic;
            break;
        case 4:
            m_attrs |= Cell::Underline;
            break;
        case 5:
        case 6:
            m_attrs |= Cell::Blink;
            break;
        case 7:
            m_attrs |= Cell::Reverse;
            break;
        case 8:
            m_attrs |= Cell::Hidden;
            break;
        case 9:
            m_attrs |= Cell::Strike;
            break;
        case 21:
            m_attrs |= Cell::Underline;
            break;
        case 22:
            m_attrs &= ~(Cell::Bold | Cell::Dim);
            break;
        case 23:
            m_attrs &= ~Cell::Italic;
            break;
        case 24:
            m_attrs &= ~Cell::Underline;
            break;
        case 25:
            m_attrs &= ~Cell::Blink;
            break;
        case 27:
            m_attrs &= ~Cell::Reverse;
            break;
        case 28:
            m_attrs &= ~Cell::Hidden;
            break;
        case 29:
            m_attrs &= ~Cell::Strike;
            break;
        case 38:
            extended(m_fg);
            break;
        case 39:
            m_fg = Cell::Default;
            break;
        case 48:
            extended(m_bg);
            break;
        case 49:
            m_bg = Cell::Default;
            break;
        case 58: { // underline colour: read and ignored
            quint32 dummy;
            extended(dummy);
            break;
        }
        default:
            if (p >= 30 && p <= 37) m_fg = Cell::Indexed | quint32(p - 30);
            else if (p >= 40 && p <= 47) m_bg = Cell::Indexed | quint32(p - 40);
            else if (p >= 90 && p <= 97) m_fg = Cell::Indexed | quint32(p - 90 + 8);
            else if (p >= 100 && p <= 107) m_bg = Cell::Indexed | quint32(p - 100 + 8);
            break;
        }
    }
}

void Emulator::osc()
{
    const int semi = m_osc.indexOf(';');
    const QByteArray code = semi < 0 ? m_osc : m_osc.left(semi);
    const QByteArray arg = semi < 0 ? QByteArray() : m_osc.mid(semi + 1);
    if (code == "0" || code == "2") {
        QString t = QString::fromUtf8(arg).left(256);
        // no control characters in a title a program chose, and none that
        // reorder the text (a title must not read differently than it is)
        t.removeIf([](QChar c) {
            const ushort u = c.unicode();
            return u < 0x20 || (u >= 0x7f && u < 0xa0) || u == 0x200e || u == 0x200f || (u >= 0x2028 && u <= 0x202e) || (u >= 0x2066 && u <= 0x2069);
        });
        if (t != m_title) {
            m_title = t;
            Q_EMIT titleChanged();
        }
    } else if (code == "7") {
        // file://host/path
        const QUrl url(QString::fromUtf8(arg));
        // the host is this computer's name; only the path counts
        const QString path = url.scheme() == u"file" ? url.path() : QString();
        if (!path.isEmpty() && path != m_cwd) {
            m_cwd = path;
            Q_EMIT workingDirectoryChanged();
        }
    } else if ((code == "10" || code == "11") && arg == "?") {
        const quint32 c = code == "10" ? m_reportFg : m_reportBg;
        auto hex = [](int v) { return QByteArray::number(v * 257, 16).rightJustified(4, '0'); };
        Q_EMIT reply("\x1b]" + code + ";rgb:" + hex((c >> 16) & 0xff) + '/' + hex((c >> 8) & 0xff) + '/' + hex(c & 0xff) + "\x1b\\");
    }
    // OSC 52 (clipboard) is left out on purpose: programs must not read or
    // fill the clipboard behind the user's back
}
