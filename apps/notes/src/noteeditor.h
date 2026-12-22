/*
    The text of one note window: a QML TextEdit (its QTextDocument) tied
    to a note of the store. Loads the note's Markdown into the document,
    writes it back a moment after each change (autosave), and reloads it
    when another program changed the file.

    It also does what a TextEdit cannot do alone: bold, italic,
    underlined, struck-out text, lists and check lists (the boxes can be
    clicked), links (clicked to open), pictures pasted or dropped in, and
    pasted rich text reduced to what a note can keep.

        TextEdit { id: edit; textFormat: TextEdit.RichText }
        NoteEditor { store: Notes; noteId: …; textItem: edit }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QColor>
#include <QImage>
#include <QObject>
#include <QPointer>
#include <QQuickItem>
#include <QPointF>
#include <QTextCharFormat>
#include <QTimer>
#include <QUrl>

class NoteStore;
class QTextDocument;
class QTextCursor;
class QTextBlock;

class NoteEditor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QObject *store READ store WRITE setStore NOTIFY storeChanged)
    Q_PROPERTY(QString noteId READ noteId WRITE setNoteId NOTIFY noteIdChanged)
    Q_PROPERTY(QQuickItem *textItem READ textItem WRITE setTextItem NOTIFY textItemChanged)
    // links are drawn in this colour (it is not saved)
    Q_PROPERTY(QColor linkColor READ linkColor WRITE setLinkColor NOTIFY linkColorChanged)
    // pictures are made smaller to this width
    Q_PROPERTY(int imageWidth READ imageWidth WRITE setImageWidth NOTIFY imageWidthChanged)

    // what the text at the cursor is
    Q_PROPERTY(bool bold READ bold NOTIFY formatChanged)
    Q_PROPERTY(bool italic READ italic NOTIFY formatChanged)
    Q_PROPERTY(bool underline READ underline NOTIFY formatChanged)
    Q_PROPERTY(bool strike READ strike NOTIFY formatChanged)
    // "", "bullet", "number" or "check"
    Q_PROPERTY(QString list READ list NOTIFY formatChanged)
    Q_PROPERTY(QString link READ link NOTIFY formatChanged)
    // a change is waiting to be written
    Q_PROPERTY(bool dirty READ dirty NOTIFY dirtyChanged)

public:
    explicit NoteEditor(QObject *parent = nullptr);
    ~NoteEditor() override;

    QObject *store() const;
    void setStore(QObject *store);
    QString noteId() const { return m_noteId; }
    void setNoteId(const QString &id);
    QQuickItem *textItem() const { return m_item; }
    void setTextItem(QQuickItem *item);
    QColor linkColor() const { return m_linkColor; }
    void setLinkColor(const QColor &c);
    int imageWidth() const { return m_imageWidth; }
    void setImageWidth(int w);

    bool bold() const { return m_bold; }
    bool italic() const { return m_italic; }
    bool underline() const { return m_underline; }
    bool strike() const { return m_strike; }
    QString list() const { return m_list; }
    QString link() const { return m_link; }
    bool dirty() const { return m_dirty; }

    Q_INVOKABLE void toggleBold();
    Q_INVOKABLE void toggleItalic();
    Q_INVOKABLE void toggleUnderline();
    Q_INVOKABLE void toggleStrike();
    // bullet, number or check; the same again ends the list
    Q_INVOKABLE void setList(const QString &kind);
    // ticks the line's box, or makes the line a check list item
    Q_INVOKABLE void toggleCheck();
    Q_INVOKABLE void toggleCheckAt(int blockNumber);
    Q_INVOKABLE bool isChecked(int blockNumber) const;
    Q_INVOKABLE void indent();
    Q_INVOKABLE void outdent();
    // Return in a list: a new item (unticked), or the end of the list
    // after an empty one; false: the TextEdit does it
    Q_INVOKABLE bool handleReturn();
    // Space after "-", "*", "1." or "[]" at the start of a line: a list
    Q_INVOKABLE bool handleSpace();
    // Tab and Shift+Tab in a list
    Q_INVOKABLE bool handleTab(bool back);
    // pictures, rich text and addresses from the clipboard; false: the
    // TextEdit pastes the plain text
    Q_INVOKABLE bool paste();
    // a picture file (or another file as a link) at a place in the text
    // (-1: the cursor)
    Q_INVOKABLE bool insertFile(const QUrl &url, int position = -1);
    Q_INVOKABLE bool insertImage(const QImage &image, int position = -1);
    Q_INVOKABLE void insertText(const QString &text, int position = -1);
    // a link on the selection (or the address itself as text)
    Q_INVOKABLE void setLink(const QString &url);
    Q_INVOKABLE void removeLink();

    // the text as Markdown now
    Q_INVOKABLE QString markdown() const;
    Q_INVOKABLE void save();
    Q_INVOKABLE void reload();
    // tests: where a line's box is (in the TextEdit), what is at a place
    Q_INVOKABLE QPointF markerPoint(int blockNumber) const;
    Q_INVOKABLE QPointF linkPoint(const QString &href) const;
    Q_INVOKABLE int blockCount() const;
    Q_INVOKABLE QString blockText(int blockNumber) const;
    Q_INVOKABLE int imageCount() const;

Q_SIGNALS:
    void storeChanged();
    void noteIdChanged();
    void textItemChanged();
    void linkColorChanged();
    void imageWidthChanged();
    void formatChanged();
    void dirtyChanged();
    void saved();
    void reloaded();
    // a link was clicked (it is opened as well, unless in tests)
    void linkActivated(const QString &url);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private Q_SLOTS:
    void onCursorMoved();

private:
    QTextDocument *doc() const;
    int cursorPosition() const;
    int selectionStart() const;
    int selectionEnd() const;
    void setCursorPosition(int pos);
    QTextCursor selection() const;
    void toggleChar(int property, bool on);
    void mergeAtCursor(const QTextCharFormat &f);
    void updateFormat();
    void onContentsChange(int position, int removed, int added);
    void onContentsChanged();
    void onBodyReplaced(const QString &id);
    void prepareImages();
    void styleLinks(int from, int to);
    void cleanRange(int from, int to);
    QPointF toDocument(const QPointF &itemPoint) const;
    QPointF toItem(const QPointF &docPoint) const;
    int markerHit(const QPointF &docPoint) const;
    QString anchorAt(const QPointF &docPoint) const;
    QString kindOf(const QTextBlock &b) const;
    void moveToList(const QTextBlock &b, int indent);

    QPointer<NoteStore> m_store;
    QString m_noteId;
    QPointer<QQuickItem> m_item;
    QPointer<QTextDocument> m_doc;
    QColor m_linkColor = QColor(0x1f, 0x6f, 0xd1);
    int m_imageWidth = 240;
    bool m_loading = false;
    bool m_dirty = false;
    QString m_lastSaved;
    QTimer m_saveTimer;

    bool m_bold = false, m_italic = false, m_underline = false, m_strike = false;
    QString m_list, m_link;
    // a format chosen without a selection: for the next typed text
    QTextCharFormat m_pending;
    int m_pendingPos = -1;
    // a press on a link: opened on release at the same place
    QString m_pressedLink;
    QPointF m_pressPoint;
};
