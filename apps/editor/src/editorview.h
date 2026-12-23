/*
    The text area of a document: draws only the lines in view (line numbers,
    the current line, the selection, marks, matching brackets, spaces and
    line ends) and edits the text – keys, mouse, input methods, undo.

    The text itself is a QTextDocument with the plain text layout (one
    QTextLayout per line, laid out when it comes into view), so files of a
    few megabytes stay fast. Scrolling is in pixels: contentY, contentX,
    contentHeight and contentWidth, for scroll bars in QML.

    Besides a normal selection there is a column (box) selection: Alt with
    the mouse, or Alt+Shift with the arrow keys. Typing then writes into
    every line of it at once.

    Folding goes by indentation: a line folds the lines below it that are
    indented further.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "document.h"

#include <QColor>
#include <QPointer>
#include <QQuickPaintedItem>
#include <QRegularExpression>
#include <QTextCursor>
#include <QTimer>

class QTextBlock;
class QTextLayout;

class EditorView : public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(Document *document READ document WRITE setDocument NOTIFY documentChanged)

    // ---- look ----
    Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY layoutChanged)
    Q_PROPERTY(qreal fontSize READ fontSize WRITE setFontSize NOTIFY layoutChanged)
    // percent of the font size (Ctrl+wheel)
    Q_PROPERTY(int zoom READ zoom WRITE setZoom NOTIFY layoutChanged)
    Q_PROPERTY(int tabWidth READ tabWidth WRITE setTabWidth NOTIFY layoutChanged)
    // Tab writes spaces instead of a tab character
    Q_PROPERTY(bool insertSpaces MEMBER m_insertSpaces NOTIFY optionsChanged)
    Q_PROPERTY(bool autoIndent MEMBER m_autoIndent NOTIFY optionsChanged)
    Q_PROPERTY(bool wordWrap READ wordWrap WRITE setWordWrap NOTIFY layoutChanged)
    Q_PROPERTY(bool showWhitespace READ showWhitespace WRITE setShowWhitespace NOTIFY optionsChanged)
    Q_PROPERTY(bool showLineEndings READ showLineEndings WRITE setShowLineEndings NOTIFY optionsChanged)
    Q_PROPERTY(bool showLineNumbers READ showLineNumbers WRITE setShowLineNumbers NOTIFY layoutChanged)
    Q_PROPERTY(bool highlightCurrentLine MEMBER m_highlightCurrentLine NOTIFY optionsChanged)
    Q_PROPERTY(bool folding READ folding WRITE setFolding NOTIFY layoutChanged)
    Q_PROPERTY(bool overwrite READ overwrite WRITE setOverwrite NOTIFY cursorChanged)

    // ---- colours (from the window's style) ----
    Q_PROPERTY(QColor textColor MEMBER m_textColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor backgroundColor MEMBER m_backgroundColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor gutterColor MEMBER m_gutterColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor lineNumberColor MEMBER m_lineNumberColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor currentLineNumberColor MEMBER m_currentLineNumberColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor currentLineColor MEMBER m_currentLineColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor selectionColor MEMBER m_selectionColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor caretColor MEMBER m_caretColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor whitespaceColor MEMBER m_whitespaceColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor findColor MEMBER m_findColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor markColor MEMBER m_markColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor bracketColor MEMBER m_bracketColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor badBracketColor MEMBER m_badBracketColor NOTIFY colorsChanged)

    // ---- scrolling, in pixels ----
    Q_PROPERTY(qreal contentY READ contentY WRITE setContentY NOTIFY scrolled)
    Q_PROPERTY(qreal contentX READ contentX WRITE setContentX NOTIFY scrolled)
    Q_PROPERTY(qreal contentHeight READ contentHeight NOTIFY contentSizeChanged)
    Q_PROPERTY(qreal contentWidth READ contentWidth NOTIFY contentSizeChanged)
    // the width of the text area (without line numbers)
    Q_PROPERTY(qreal textAreaWidth READ textAreaWidth NOTIFY contentSizeChanged)
    Q_PROPERTY(qreal gutterWidth READ gutterWidth NOTIFY contentSizeChanged)
    Q_PROPERTY(qreal lineHeight READ lineHeight NOTIFY layoutChanged)

    // ---- cursor and selection ----
    Q_PROPERTY(int cursorPosition READ cursorPosition NOTIFY cursorChanged)
    Q_PROPERTY(int selectionStart READ selectionStart NOTIFY cursorChanged)
    // 1-based, like the status bar shows them; the column counts a tab as
    // tabWidth columns
    Q_PROPERTY(int cursorLine READ cursorLine NOTIFY cursorChanged)
    Q_PROPERTY(int cursorColumn READ cursorColumn NOTIFY cursorChanged)
    // characters selected, and in how many lines
    Q_PROPERTY(int selectionLength READ selectionLength NOTIFY cursorChanged)
    Q_PROPERTY(int selectionLines READ selectionLines NOTIFY cursorChanged)
    Q_PROPERTY(bool hasSelection READ hasSelection NOTIFY cursorChanged)
    Q_PROPERTY(bool columnSelection READ columnSelection NOTIFY cursorChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoStateChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY undoStateChanged)
    Q_PROPERTY(int lineCount READ lineCount NOTIFY contentSizeChanged)

    // ---- find ----
    // the live matches of the find bar, and the marks of "Mark all"
    Q_PROPERTY(int findCount READ findCount NOTIFY findChanged)
    // which match the selection is (1-based), 0 if none
    Q_PROPERTY(int findIndex READ findIndex NOTIFY findChanged)
    Q_PROPERTY(int markCount READ markCount NOTIFY findChanged)
    // the last search went past the end and started over
    Q_PROPERTY(bool wrapped READ wrapped NOTIFY findChanged)
    // the last pattern was no valid regular expression
    Q_PROPERTY(QString patternError READ patternError NOTIFY findChanged)

    // the comment marks of the language (toggleComment)
    Q_PROPERTY(QString lineComment MEMBER m_lineComment NOTIFY optionsChanged)
    Q_PROPERTY(QString blockCommentStart MEMBER m_blockCommentStart NOTIFY optionsChanged)
    Q_PROPERTY(QString blockCommentEnd MEMBER m_blockCommentEnd NOTIFY optionsChanged)

public:
    explicit EditorView(QQuickItem *parent = nullptr);
    ~EditorView() override;

    enum FindFlag {
        CaseSensitive = 1,
        WholeWord = 2,
        RegularExpression = 4,
        Backward = 8,
        NoWrap = 16,
        InSelection = 32,
    };
    Q_ENUM(FindFlag)

    Document *document() const { return m_document; }
    void setDocument(Document *d);

    QString fontFamily() const { return m_fontFamily; }
    void setFontFamily(const QString &f);
    qreal fontSize() const { return m_fontSize; }
    void setFontSize(qreal s);
    int zoom() const { return m_zoom; }
    void setZoom(int z);
    int tabWidth() const { return m_tabWidth; }
    void setTabWidth(int w);
    bool wordWrap() const { return m_wordWrap; }
    void setWordWrap(bool w);
    bool showWhitespace() const { return m_showWhitespace; }
    void setShowWhitespace(bool s);
    bool showLineEndings() const { return m_showLineEndings; }
    void setShowLineEndings(bool s);
    bool showLineNumbers() const { return m_showLineNumbers; }
    void setShowLineNumbers(bool s);
    bool folding() const { return m_folding; }
    void setFolding(bool f);
    bool overwrite() const { return m_overwrite; }
    void setOverwrite(bool o);

    qreal contentY() const { return m_contentY; }
    void setContentY(qreal y);
    qreal contentX() const { return m_contentX; }
    void setContentX(qreal x);
    qreal contentHeight() const;
    qreal contentWidth() const;
    qreal textAreaWidth() const;
    qreal gutterWidth() const;
    qreal lineHeight() const { return m_lineHeight; }

    int cursorPosition() const { return m_cursor.position(); }
    int selectionStart() const { return m_cursor.selectionStart(); }
    int cursorLine() const;
    int cursorColumn() const;
    int selectionLength() const;
    int selectionLines() const;
    bool hasSelection() const { return m_cursor.hasSelection() || m_columnMode; }
    bool columnSelection() const { return m_columnMode; }
    bool canUndo() const;
    bool canRedo() const;
    int lineCount() const;
    int findCount() const { return int(m_findHits.size()); }
    int findIndex() const;
    int markCount() const { return int(m_marks.size()); }
    bool wrapped() const { return m_wrapped; }
    QString patternError() const { return m_patternError; }

    // ---- editing ----
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    Q_INVOKABLE void cut();
    Q_INVOKABLE void copy();
    Q_INVOKABLE void paste();
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void deleteSelection();
    Q_INVOKABLE void insertText(const QString &text);
    Q_INVOKABLE QString selectedText() const;
    // the word under the cursor, or the selection if it is in one line
    Q_INVOKABLE QString searchTextAtCursor() const;
    Q_INVOKABLE QString lineText(int line) const;      // 1-based
    // moves the cursor (and the anchor: -1 = no selection)
    Q_INVOKABLE void setCursorPosition(int position, int anchor = -1);
    Q_INVOKABLE void goToLine(int line, int column = 1);   // 1-based
    Q_INVOKABLE void ensureCursorVisible();
    // a column selection from line/column to line/column (1-based)
    Q_INVOKABLE void selectColumns(int fromLine, int fromColumn, int toLine, int toColumn);
    int positionAt(qreal x, qreal y) const;
    QRectF cursorRectangle() const;
    // to the partner of the bracket at the cursor; false if there is none
    Q_INVOKABLE bool goToMatchingBracket();

    // ---- lines ----
    Q_INVOKABLE void duplicateLines();
    Q_INVOKABLE void deleteLines();
    Q_INVOKABLE void moveLines(int direction);          // -1 up, +1 down
    Q_INVOKABLE void toggleComment();
    // 0 lower, 1 upper, 2 title case, 3 swapped
    Q_INVOKABLE void convertCase(int mode);
    // the selected lines, or all; descending, ignoring case, numbers by value
    Q_INVOKABLE void sortLines(bool descending, bool caseInsensitive, bool numeric = false);
    Q_INVOKABLE void removeDuplicateLines();
    Q_INVOKABLE void trimTrailingSpaces();
    Q_INVOKABLE void joinLines();
    Q_INVOKABLE void indentLines(int direction);        // +1 in, -1 out
    // tabs to spaces (true) or leading spaces to tabs (false), in the whole text
    Q_INVOKABLE void convertIndentation(bool toSpaces);

    // ---- folding ----
    Q_INVOKABLE void toggleFold(int line);              // 1-based
    Q_INVOKABLE void foldAll();
    Q_INVOKABLE void unfoldAll();
    Q_INVOKABLE bool isFolded(int line) const;
    Q_INVOKABLE bool canFold(int line) const;

    // ---- find and replace ----
    // selects the next match from the cursor; false if there is none
    Q_INVOKABLE bool find(const QString &pattern, int flags);
    // shows every match (find bar) and returns how many there are
    Q_INVOKABLE int highlightMatches(const QString &pattern, int flags);
    Q_INVOKABLE void clearMatches();
    // replaces the selected match and selects the next one
    Q_INVOKABLE bool replace(const QString &pattern, const QString &replacement, int flags);
    // remembers the selection for InSelection (finding moves the selection away); false if there is none
    Q_INVOKABLE bool setSearchRegion(bool on);
    // replaces all matches (in the selection with InSelection); returns how many
    Q_INVOKABLE int replaceAll(const QString &pattern, const QString &replacement, int flags);
    // marks every match until cleared; returns how many
    Q_INVOKABLE int markAll(const QString &pattern, int flags);
    Q_INVOKABLE void clearMarks();
    Q_INVOKABLE int countMatches(const QString &pattern, int flags);
    // the lines that have a mark (1-based), for "copy marked lines" and tests
    Q_INVOKABLE QList<int> markedLines() const;

    // the replacement text of a regular expression match: $1, \1, ${name}, \n, \t
    static QString expandReplacement(const QRegularExpressionMatch &match, const QString &replacement);
    // the expression for a search, or an invalid one with an error
    static QRegularExpression makeExpression(const QString &pattern, int flags, QString *error = nullptr);

Q_SIGNALS:
    void documentChanged();
    void layoutChanged();
    void optionsChanged();
    void colorsChanged();
    void scrolled();
    void contentSizeChanged();
    void cursorChanged();
    void undoStateChanged();
    void findChanged();
    // a right click: the menu goes there
    void contextMenuRequested(qreal x, qreal y);
    // Ctrl with the wheel
    void zoomRequested(int steps);

protected:
    void paint(QPainter *painter) override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    void keyPressEvent(QKeyEvent *event) override;
    bool event(QEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void mouseDoubleClickEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    void focusInEvent(QFocusEvent *event) override;
    void focusOutEvent(QFocusEvent *event) override;
    void inputMethodEvent(QInputMethodEvent *event) override;
    QVariant inputMethodQuery(Qt::InputMethodQuery query) const override;
    void hoverMoveEvent(QHoverEvent *event) override;

private:
    struct Range {
        int start;
        int length;
    };

    QTextDocument *doc() const;
    QFont font() const;
    void applyFont();
    void applyTextOption();
    void relayout();
    void updateContentSize();
    void ensureLayout(const QTextBlock &block) const;
    // the visual line of the top of a block (counting wrapped lines)
    qreal blockTop(const QTextBlock &block) const;
    QRectF rectForPosition(int position) const;
    int hitTest(QPointF p, bool *pastEnd = nullptr) const;
    qreal textLeft() const;
    qreal xForColumn(const QTextBlock &block, int column) const;
    int columnOf(const QTextCursor &c) const;
    void cursorMoved(bool keepColumnMode = false);
    void restartBlink();
    void updateBrackets();
    void onContentsChange(int position, int removed, int added);
    void shiftRanges(QList<Range> &ranges, int position, int removed, int added);
    const QString &plainText() const;
    QList<Range> allMatches(const QString &pattern, int flags, int from = 0, int to = -1, int limit = -1);
    void moveCursor(QTextCursor::MoveOperation op, bool select, int n = 1);
    void insertNewline();
    void insertTab();
    void backspace(bool word);
    void deleteForward(bool word);
    void smartHome(bool select);
    // the blocks of the selection (or the cursor's), whole
    QTextCursor lineSelection() const;
    void replaceLines(const QTextCursor &lines, const QStringList &newLines, bool keepSelection = true);
    // column selection
    void startColumnSelection();
    void columnInsert(const QString &text);
    void columnDelete(bool forward);
    QString columnText() const;
    QList<QPair<int, int>> columnRanges() const;     // per line: start, end
    // folding
    int indentOf(const QTextBlock &block) const;      // -1 for blank lines
    QTextBlock foldEnd(const QTextBlock &start) const;
    void setFolded(const QTextBlock &start, bool folded);
    void unfoldAround(int position);
    void autoScrollStep();

    QPointer<Document> m_document;
    QTextCursor m_cursor;
    // the selection "only in the selection" works on (follows edits)
    QTextCursor m_region;
    int m_reloadLine = 0;    // the cursor's line before a new text came in
    QString m_fontFamily = QStringLiteral("monospace");
    qreal m_fontSize = 10;
    int m_zoom = 100;
    int m_tabWidth = 4;
    bool m_insertSpaces = false;
    bool m_autoIndent = true;
    bool m_wordWrap = false;
    bool m_showWhitespace = false;
    bool m_showLineEndings = false;
    bool m_showLineNumbers = true;
    bool m_highlightCurrentLine = true;
    bool m_folding = true;
    bool m_overwrite = false;

    QColor m_textColor = Qt::black;
    QColor m_backgroundColor = Qt::white;
    QColor m_gutterColor = Qt::transparent;
    QColor m_lineNumberColor = Qt::gray;
    QColor m_currentLineNumberColor = Qt::black;
    QColor m_currentLineColor = QColor(0, 0, 0, 12);
    QColor m_selectionColor = QColor(0, 120, 215, 70);
    QColor m_caretColor = Qt::black;
    QColor m_whitespaceColor = QColor(0, 0, 0, 60);
    QColor m_findColor = QColor(255, 200, 0, 110);
    QColor m_markColor = QColor(0, 200, 120, 90);
    QColor m_bracketColor = QColor(0, 120, 215);
    QColor m_badBracketColor = Qt::red;

    qreal m_contentY = 0;
    qreal m_contentX = 0;
    qreal m_lineHeight = 16;
    qreal m_ascent = 12;
    qreal m_charWidth = 8;
    int m_maxChars = 0;

    bool m_caretOn = true;
    QTimer m_blink;
    int m_preferredX = -1;

    // mouse
    bool m_selecting = false;
    bool m_gutterSelecting = false;
    int m_gutterAnchor = -1;
    QPointF m_mousePos;
    QTimer m_autoScroll;
    qint64 m_lastClickTime = 0;
    QPointF m_lastClickPos;
    int m_clickCount = 0;
    bool m_wordSelecting = false;
    int m_wordAnchorStart = 0;
    int m_wordAnchorEnd = 0;
    int m_hoverFoldLine = -1;

    // column selection: lines (block numbers) and x positions in the text
    bool m_columnMode = false;
    int m_colAnchorLine = 0;
    int m_colCursorLine = 0;
    qreal m_colAnchorX = 0;
    qreal m_colCursorX = 0;

    // brackets at the cursor: positions, or -1; bad: no partner
    int m_bracketA = -1;
    int m_bracketB = -1;
    bool m_bracketBad = false;

    QList<Range> m_findHits;
    QList<Range> m_marks;
    bool m_wrapped = false;
    QString m_patternError;
    mutable QString m_textCache;
    mutable bool m_textCacheValid = false;

    QString m_lineComment = QStringLiteral("#");
    QString m_blockCommentStart;
    QString m_blockCommentEnd;
    QString m_preedit;
    bool m_editing = false;
};
