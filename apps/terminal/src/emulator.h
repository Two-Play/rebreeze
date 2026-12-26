/*
    The terminal itself without any drawing: reads what the program writes
    (text and the escape sequences of an xterm-256color terminal) and keeps
    the screen as a grid of cells, plus the lines that scrolled away.

    Covers what shells and full-screen programs (vim, htop, less, mc) use:
    cursor movement, erasing, scroll regions, insert/delete, 16/256/24-bit
    colours, bold/italic/underline/reverse, the alternate screen, the DEC
    line-drawing set, wide characters, tab stops, mouse reporting modes,
    bracketed paste, window titles (OSC 0/2) and the working folder (OSC 7).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QList>
#include <QObject>
#include <QString>

#include <deque>

struct Cell {
    enum Attr : quint16 {
        Bold = 1,
        Dim = 2,
        Italic = 4,
        Underline = 8,
        Blink = 16,
        Reverse = 32,
        Hidden = 64,
        Strike = 128,
        Wide = 256, // the left half of a double-width character
        WideTail = 512, // the right half (no character of its own)
    };
    // colours: 0 = default, 0x01000000 | index = palette, 0x02000000 | rgb
    static constexpr quint32 Default = 0;
    static constexpr quint32 Indexed = 0x01000000;
    static constexpr quint32 Rgb = 0x02000000;

    char32_t ch = U' ';
    quint32 fg = Default;
    quint32 bg = Default;
    quint16 attrs = 0;

    bool operator==(const Cell &o) const = default;
};

struct Line {
    QList<Cell> cells;
    // the text goes on in the next line (it was wrapped, not ended)
    bool wrapped = false;
    QString text() const;
};

class Emulator : public QObject
{
    Q_OBJECT
public:
    enum MouseMode { MouseOff = 0, MouseClicks = 1000, MouseDrag = 1002, MouseMotion = 1003 };

    explicit Emulator(int columns = 80, int rows = 24, QObject *parent = nullptr);

    void feed(const QByteArray &data);
    // what a paste sends to the program: no ESC or other control characters
    // (except tab and line breaks, which become CR), wrapped in the
    // bracketed-paste markers if the program asked for them
    static QByteArray pastePayload(const QString &text, bool bracketed);
    void resize(int columns, int rows);
    void reset();
    // forget the lines that scrolled away
    void clearScrollback();

    int columns() const { return m_cols; }
    int rows() const { return m_rows; }
    void setScrollbackLimit(int lines);
    int scrollbackLimit() const { return m_scrollbackLimit; }

    // all lines: the scrollback first, then the screen. Lines that fell out
    // of the scrollback are counted in dropped(), so dropped() + index is a
    // number that stays the same for a line (selection, search).
    int lineCount() const { return int(m_history.size()) + m_rows; }
    int scrollbackSize() const { return int(m_history.size()); }
    const Line &line(int index) const;
    qint64 dropped() const { return m_dropped; }

    int cursorX() const { return m_x; }
    int cursorY() const { return m_y; }
    bool cursorVisible() const { return m_cursorVisible; }
    // DECSCUSR: 0 = the user's choice, 1/2 block, 3/4 underline, 5/6 bar
    int cursorStyle() const { return m_cursorStyle; }

    bool altScreen() const { return m_alt; }
    bool appCursorKeys() const { return m_appCursor; }
    bool bracketedPaste() const { return m_bracketedPaste; }
    MouseMode mouseMode() const { return m_mouse; }
    bool sgrMouse() const { return m_sgrMouse; }
    bool reverseVideo() const { return m_reverseVideo; }
    QString title() const { return m_title; }
    QString workingDirectory() const { return m_cwd; }

    // answered when a program asks for the colours (OSC 10/11)
    void setReportColors(quint32 fg, quint32 bg)
    {
        m_reportFg = fg;
        m_reportBg = bg;
    }

    // the whole screen (or all lines) as plain text, for tests and copying
    QString screenText() const;

Q_SIGNALS:
    // something on the screen changed
    void changed();
    // answers to the program (cursor position, device attributes)
    void reply(const QByteArray &data);
    void titleChanged();
    void workingDirectoryChanged();
    void bell();
    void modesChanged();
    // lines were added to the scrollback (count), to keep a scrolled view still
    void scrolledIntoHistory(int count);

private:
    struct Cursor {
        int x = 0, y = 0;
        quint32 fg = Cell::Default, bg = Cell::Default;
        quint16 attrs = 0;
        bool originMode = false;
        bool pendingWrap = false;
        int charsets[2] = {0, 0};
        int activeCharset = 0;
    };

    void put(char32_t ch);
    void control(char c);
    void escape(char c);
    void csi(char final);
    void osc();
    void sgr();
    void setMode(bool on);

    Line blankLine() const;
    Cell blankCell() const;
    QList<Line> &screen() { return m_alt ? m_altLines : m_lines; }
    const QList<Line> &screen() const { return m_alt ? m_altLines : m_lines; }

    void newLine();
    void index();
    void reverseIndex();
    void scrollUp(int top, int bottom, int n);
    void scrollDown(int top, int bottom, int n);
    void eraseCells(int y, int from, int to);
    void moveTo(int x, int y);
    void saveCursor();
    void restoreCursor();
    void switchScreen(bool alt, bool clear, bool save);
    void resetTabs();
    int param(int i, int def) const;
    void pushHistory(const Line &l);

    int m_cols, m_rows;
    QList<Line> m_lines, m_altLines;
    std::deque<Line> m_history;
    int m_scrollbackLimit = 10000;
    qint64 m_dropped = 0;

    int m_x = 0, m_y = 0;
    quint32 m_fg = Cell::Default, m_bg = Cell::Default;
    quint16 m_attrs = 0;
    bool m_pendingWrap = false;
    int m_top = 0, m_bottom = 0;
    int m_charsets[2] = {0, 0}; // 0 = ASCII, 1 = DEC line drawing
    int m_activeCharset = 0;
    QList<bool> m_tabs;
    Cursor m_saved, m_savedAlt;

    bool m_alt = false;
    bool m_autoWrap = true;
    bool m_originMode = false;
    bool m_insertMode = false;
    bool m_newLineMode = false;
    bool m_cursorVisible = true;
    bool m_appCursor = false;
    bool m_bracketedPaste = false;
    bool m_sgrMouse = false;
    bool m_reverseVideo = false;
    MouseMode m_mouse = MouseOff;
    int m_cursorStyle = 0;
    char32_t m_lastChar = 0;

    QString m_title, m_cwd;
    quint32 m_reportFg = 0xd4d4d4, m_reportBg = 0x1c1c1c;

    // parser
    enum State { Ground, Escape, EscapeIntermediate, Csi, Osc, OscEscape, Dcs, DcsEscape, Charset };
    State m_state = Ground;
    QByteArray m_params;
    QByteArray m_intermediate;
    char m_private = 0;
    QList<int> m_args;
    QByteArray m_osc;
    int m_charsetSlot = 0;
    // UTF-8 being put together
    char32_t m_utf8 = 0;
    int m_utf8Left = 0;
    char32_t m_utf8Min = 0; // smallest value the running UTF-8 form may encode
    // limits of one control sequence
    static constexpr int MaxParamBytes = 256;
    static constexpr int MaxArgs = 32;
};
