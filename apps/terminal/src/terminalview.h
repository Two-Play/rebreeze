/*
    One terminal in a tab: starts the shell on a pseudo terminal (Pty),
    feeds its output to the Emulator and draws the cells with QPainter.
    Handles the keyboard (xterm key codes), the mouse (selection, wheel,
    reporting to full-screen programs), the clipboard and searching.

        TerminalView { program: "/bin/bash"; fontFamily: "Hack"; fontPointSize: 11
                       background: …; foreground: …; palette: [16 colours] }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QFont>
#include <QQuickPaintedItem>
#include <QTimer>

class Emulator;
class Pty;
struct Line;

class TerminalView : public QQuickPaintedItem
{
    Q_OBJECT
    // what to start, before start()
    Q_PROPERTY(QString program MEMBER m_program NOTIFY programChanged)
    Q_PROPERTY(QStringList arguments MEMBER m_arguments NOTIFY programChanged)
    Q_PROPERTY(QString workingDirectory MEMBER m_workingDirectory NOTIFY programChanged)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(int exitCode READ exitCode NOTIFY runningChanged)
    // the window title the program set, else the name of the program in the foreground
    Q_PROPERTY(QString title READ title NOTIFY titleChanged)

    // look
    Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY fontChanged)
    Q_PROPERTY(qreal fontPointSize READ fontPointSize WRITE setFontPointSize NOTIFY fontChanged)
    Q_PROPERTY(qreal cellWidth READ cellWidth NOTIFY fontChanged)
    Q_PROPERTY(qreal cellHeight READ cellHeight NOTIFY fontChanged)
    Q_PROPERTY(QColor background MEMBER m_background WRITE setBackground NOTIFY colorsChanged)
    Q_PROPERTY(QColor foreground MEMBER m_foreground WRITE setForeground NOTIFY colorsChanged)
    Q_PROPERTY(QColor cursorColor MEMBER m_cursorColor WRITE setCursorColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor selectionColor MEMBER m_selectionColor WRITE setSelectionColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor matchColor MEMBER m_matchColor WRITE setMatchColor NOTIFY colorsChanged)
    // the 16 colours of the scheme (black, red, …, bright white)
    Q_PROPERTY(QVariantList colors READ palette WRITE setPalette NOTIFY colorsChanged)
    // how much of the background stays (see-through windows)
    Q_PROPERTY(qreal backgroundOpacity MEMBER m_backgroundOpacity WRITE setBackgroundOpacity NOTIFY colorsChanged)
    // room between the edge and the text
    Q_PROPERTY(int padding MEMBER m_padding WRITE setPadding NOTIFY sizeChanged)
    // 0 block, 1 bar, 2 underline
    Q_PROPERTY(int cursorShape MEMBER m_cursorShape WRITE setCursorShape NOTIFY cursorChanged)
    Q_PROPERTY(bool cursorBlink MEMBER m_cursorBlink WRITE setCursorBlink NOTIFY cursorChanged)

    // behaviour
    Q_PROPERTY(int scrollbackLines READ scrollbackLines WRITE setScrollbackLines NOTIFY scrollbackChanged)
    Q_PROPERTY(bool copyOnSelect MEMBER m_copyOnSelect NOTIFY copyOnSelectChanged)

    // size and scrolling
    Q_PROPERTY(int columns READ columns NOTIFY sizeChanged)
    Q_PROPERTY(int rows READ rows NOTIFY sizeChanged)
    // lines above the screen, and how far the view is scrolled up into them
    Q_PROPERTY(int historySize READ historySize NOTIFY scrollChanged)
    Q_PROPERTY(int scrollOffset READ scrollOffset WRITE setScrollOffset NOTIFY scrollChanged)
    Q_PROPERTY(bool altScreen READ altScreen NOTIFY modesChanged)
    Q_PROPERTY(bool mouseReporting READ mouseReporting NOTIFY modesChanged)

    Q_PROPERTY(bool hasSelection READ hasSelection NOTIFY selectionChanged)
    // the last search: how many lines matched, and which one is shown (1-based)
    Q_PROPERTY(int matchCount READ matchCount NOTIFY findChanged)
    Q_PROPERTY(int matchIndex READ matchIndex NOTIFY findChanged)

public:
    explicit TerminalView(QQuickItem *parent = nullptr);
    ~TerminalView() override;

    void paint(QPainter *painter) override;

    bool running() const;
    int exitCode() const { return m_exitCode; }
    QString title() const { return m_title; }
    QString fontFamily() const { return m_font.family(); }
    void setFontFamily(const QString &family);
    qreal fontPointSize() const { return m_pointSize; }
    void setFontPointSize(qreal size);
    qreal cellWidth() const { return m_cellW; }
    qreal cellHeight() const { return m_cellH; }
    void setBackground(const QColor &c);
    void setForeground(const QColor &c);
    void setCursorColor(const QColor &c);
    void setSelectionColor(const QColor &c);
    void setMatchColor(const QColor &c);
    QVariantList palette() const;
    void setPalette(const QVariantList &colors);
    void setBackgroundOpacity(qreal o);
    void setPadding(int p);
    void setCursorShape(int s);
    void setCursorBlink(bool on);
    int scrollbackLines() const;
    void setScrollbackLines(int lines);
    int columns() const;
    int rows() const;
    int historySize() const;
    int scrollOffset() const { return m_scrollOffset; }
    void setScrollOffset(int offset);
    bool altScreen() const;
    bool mouseReporting() const;
    bool hasSelection() const { return m_selStart != m_selEnd; }
    int matchCount() const { return m_matchCount; }
    int matchIndex() const { return m_matchIndex; }

    // starts the program (the shell)
    Q_INVOKABLE bool start();
    // types text as if from the keyboard
    Q_INVOKABLE void sendText(const QString &text);
    // pastes: with bracketed paste the program sees it as one block
    Q_INVOKABLE void pasteText(const QString &text);
    Q_INVOKABLE void copy();
    Q_INVOKABLE void paste();
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE QString selectedText() const;
    // looks for text from the shown match on (upwards unless forward)
    Q_INVOKABLE bool find(const QString &text, bool caseSensitive, bool forward);
    Q_INVOKABLE void clearFind();
    Q_INVOKABLE void scrollBy(int lines);
    Q_INVOKABLE void scrollToBottom();
    // empties the screen and the scrollback, the shell then draws its prompt again
    Q_INVOKABLE void clear();
    // a program other than the shell runs in it (asked before closing)
    Q_INVOKABLE bool hasRunningProcess() const;
    Q_INVOKABLE QString foregroundProcess() const;
    // the folder the shell is in now (for a new tab in the same place)
    Q_INVOKABLE QString currentFolder() const;
    // the visible text (tests)
    Q_INVOKABLE QString screenText() const;
    // writes straight to the screen as if the program had (tests, messages)
    Q_INVOKABLE void showOutput(const QString &text);

Q_SIGNALS:
    void programChanged();
    void runningChanged();
    void finished(int exitCode);
    void titleChanged();
    void fontChanged();
    void colorsChanged();
    void cursorChanged();
    void scrollbackChanged();
    void copyOnSelectChanged();
    void sizeChanged();
    void scrollChanged();
    void modesChanged();
    void selectionChanged();
    void findChanged();
    void bell();
    // right click (without mouse reporting): x, y in the item
    void contextMenuRequested(qreal x, qreal y);
    // Ctrl + wheel: +1 bigger, -1 smaller
    void zoomRequested(int step);

protected:
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    bool event(QEvent *event) override;
    void keyPressEvent(QKeyEvent *event) override;
    void inputMethodEvent(QInputMethodEvent *event) override;
    QVariant inputMethodQuery(Qt::InputMethodQuery query) const override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void mouseDoubleClickEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    void focusInEvent(QFocusEvent *event) override;
    void focusOutEvent(QFocusEvent *event) override;
    void hoverMoveEvent(QHoverEvent *event) override;

private:
    struct Pos {
        qint64 line = 0; // dropped() + index of the line
        int col = 0;
        bool operator==(const Pos &o) const = default;
        bool operator<(const Pos &o) const { return line < o.line || (line == o.line && col < o.col); }
    };
    void updateMetrics();
    void updateSize();
    void updateTitle();
    QColor color(quint32 c, bool foreground) const;
    QFont fontFor(quint16 attrs) const;
    int firstVisible() const;
    Pos posAt(QPointF p, bool clampToScreen = true) const;
    QPoint cellAt(QPointF p) const;
    bool selected(qint64 line, int col) const;
    void expandSelection();
    void finishSelection();
    void sendMouse(int button, QPointF p, bool press, Qt::KeyboardModifiers mods, bool motion = false);
    void write(const QByteArray &data);
    void restartBlink();
    // the text of a line and for every character the column it starts at
    static QString lineText(const Line &l, QList<int> *columns);

    Emulator *m_emu;
    Pty *m_pty;
    QString m_program, m_workingDirectory;
    QStringList m_arguments;
    int m_exitCode = 0;
    bool m_started = false;
    QString m_title;
    QTimer m_titleTimer;

    // in pixels: the picture the text is drawn into has its own DPI, which
    // would size a point font differently from the cell metrics
    QFont m_font;
    qreal m_pointSize = 11;
    qreal m_cellW = 8, m_cellH = 16, m_ascent = 12;
    QColor m_background{0x1c, 0x1c, 0x1c};
    QColor m_foreground{0xd4, 0xd4, 0xd4};
    QColor m_cursorColor;
    QColor m_selectionColor{0x26, 0x4f, 0x78};
    QColor m_matchColor{0xc8, 0x8a, 0x00};
    QList<QColor> m_palette;
    qreal m_backgroundOpacity = 1;
    int m_padding = 8;
    int m_cursorShape = 0;
    bool m_cursorBlink = true;
    bool m_blinkOn = true;
    QTimer m_blinkTimer;
    bool m_copyOnSelect = false;

    int m_scrollOffset = 0;
    qreal m_wheelRest = 0;

    // selection: from start to end (in any order); word or line steps
    Pos m_selStart, m_selEnd, m_selAnchor;
    bool m_selecting = false;
    int m_selMode = 0; // 0 characters, 1 words, 2 lines
    QElapsedTimer m_lastDoubleClick;
    int m_mouseButtonDown = -1;
    QPoint m_lastMouseCell{-1, -1};

    QString m_findText;
    bool m_findCase = false;
    Pos m_match{-1, 0};
    int m_matchLength = 0;
    int m_matchCount = 0;
    int m_matchIndex = 0;
};
