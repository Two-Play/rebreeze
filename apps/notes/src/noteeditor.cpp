/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "noteeditor.h"
#include "testhooks.h"
#include "markdown.h"
#include "notestore.h"

#include <QAbstractTextDocumentLayout>
#include <QClipboard>
#include <QCursor>
#include <QDesktopServices>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QMimeData>
#include <QMimeDatabase>
#include <QMouseEvent>
#include <QQuickItem>
#include <QQuickTextDocument>
#include <QRegularExpression>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QTextDocumentFragment>
#include <QTextList>

using namespace Qt::StringLiterals;

namespace
{
bool isOrdered(QTextListFormat::Style s)
{
    return s == QTextListFormat::ListDecimal || s == QTextListFormat::ListLowerAlpha || s == QTextListFormat::ListUpperAlpha
        || s == QTextListFormat::ListLowerRoman || s == QTextListFormat::ListUpperRoman;
}

bool testing()
{
    return !TEST_ENV("REBREEZE_NOTES_TEST").isEmpty();
}
}

NoteEditor::NoteEditor(QObject *parent)
    : QObject(parent)
{
    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(500);
    connect(&m_saveTimer, &QTimer::timeout, this, &NoteEditor::save);
}

NoteEditor::~NoteEditor()
{
    if (m_dirty) save();
}

QObject *NoteEditor::store() const
{
    return m_store;
}

void NoteEditor::setStore(QObject *store)
{
    auto *s = qobject_cast<NoteStore *>(store);
    if (s == m_store) return;
    if (m_store) disconnect(m_store, nullptr, this, nullptr);
    m_store = s;
    if (m_store) connect(m_store, &NoteStore::bodyReplaced, this, &NoteEditor::onBodyReplaced);
    Q_EMIT storeChanged();
    reload();
}

void NoteEditor::setNoteId(const QString &id)
{
    if (m_noteId == id) return;
    if (m_dirty) save();
    m_noteId = id;
    Q_EMIT noteIdChanged();
    reload();
}

void NoteEditor::setTextItem(QQuickItem *item)
{
    if (m_item == item) return;
    if (m_item) {
        m_item->removeEventFilter(this);
        disconnect(m_item, nullptr, this, nullptr);
    }
    if (m_doc) disconnect(m_doc, nullptr, this, nullptr);
    m_item = item;
    m_doc = nullptr;
    if (m_item) {
        auto *qdoc = m_item->property("textDocument").value<QQuickTextDocument *>();
        m_doc = qdoc ? qdoc->textDocument() : nullptr;
        m_item->installEventFilter(this);
        m_item->setAcceptHoverEvents(true);
        connect(m_item, SIGNAL(cursorPositionChanged()), this, SLOT(onCursorMoved()));
        connect(m_item, SIGNAL(selectedTextChanged()), this, SLOT(onCursorMoved()));
        QObject::connect(m_item, &QObject::destroyed, this, [this] {
            if (m_dirty && m_doc) save();
        });
    }
    if (m_doc) {
        connect(m_doc, &QTextDocument::contentsChange, this, &NoteEditor::onContentsChange);
        connect(m_doc, &QTextDocument::contentsChanged, this, &NoteEditor::onContentsChanged);
    }
    Q_EMIT textItemChanged();
    reload();
}

void NoteEditor::setLinkColor(const QColor &c)
{
    if (m_linkColor == c) return;
    m_linkColor = c;
    Q_EMIT linkColorChanged();
    if (m_doc && !m_loading) {
        // only the drawing: no undo step, no save
        const bool was = m_loading;
        m_loading = true;
        const bool undo = m_doc->isUndoRedoEnabled();
        m_doc->setUndoRedoEnabled(false);
        styleLinks(0, m_doc->characterCount());
        m_doc->setUndoRedoEnabled(undo);
        m_loading = was;
    }
}

void NoteEditor::setImageWidth(int w)
{
    if (m_imageWidth == w || w <= 0) return;
    m_imageWidth = w;
    Q_EMIT imageWidthChanged();
}

QTextDocument *NoteEditor::doc() const
{
    return m_doc;
}

int NoteEditor::cursorPosition() const
{
    return m_item ? m_item->property("cursorPosition").toInt() : 0;
}

int NoteEditor::selectionStart() const
{
    return m_item ? m_item->property("selectionStart").toInt() : 0;
}

int NoteEditor::selectionEnd() const
{
    return m_item ? m_item->property("selectionEnd").toInt() : 0;
}

void NoteEditor::setCursorPosition(int pos)
{
    if (m_item) m_item->setProperty("cursorPosition", pos);
}

QTextCursor NoteEditor::selection() const
{
    QTextCursor c(m_doc);
    const int a = selectionStart(), b = selectionEnd();
    const int max = m_doc->characterCount() - 1;
    if (a != b) {
        c.setPosition(std::clamp(a, 0, max));
        c.setPosition(std::clamp(b, 0, max), QTextCursor::KeepAnchor);
    } else {
        c.setPosition(std::clamp(cursorPosition(), 0, max));
    }
    return c;
}

// ---- loading and saving -----------------------------------------------------------------

void NoteEditor::reload()
{
    if (!m_doc || !m_store || m_noteId.isEmpty()) return;
    const QString md = m_store->markdown(m_noteId);
    const int pos = m_item ? cursorPosition() : 0;
    m_loading = true;
    m_saveTimer.stop();
    m_doc->setUndoRedoEnabled(false);
    Markdown::toDocument(m_doc, md);
    prepareImages();
    styleLinks(0, m_doc->characterCount());
    m_doc->setUndoRedoEnabled(true);
    m_doc->clearUndoRedoStacks();
    m_lastSaved = md;
    m_loading = false;
    if (m_dirty) {
        m_dirty = false;
        Q_EMIT dirtyChanged();
    }
    setCursorPosition(std::clamp(pos, 0, m_doc->characterCount() - 1));
    updateFormat();
    Q_EMIT reloaded();
}

void NoteEditor::save()
{
    m_saveTimer.stop();
    if (!m_doc || !m_store || m_noteId.isEmpty()) return;
    const QString md = Markdown::fromDocument(m_doc);
    m_lastSaved = md;
    m_store->setMarkdown(m_noteId, md);
    if (m_dirty) {
        m_dirty = false;
        Q_EMIT dirtyChanged();
    }
    Q_EMIT saved();
}

QString NoteEditor::markdown() const
{
    return m_doc ? Markdown::fromDocument(m_doc) : QString();
}

void NoteEditor::onContentsChanged()
{
    if (m_loading) return;
    if (!m_dirty) {
        m_dirty = true;
        Q_EMIT dirtyChanged();
    }
    m_saveTimer.start();
    QMetaObject::invokeMethod(this, &NoteEditor::updateFormat, Qt::QueuedConnection);
}

void NoteEditor::onContentsChange(int position, int removed, int added)
{
    Q_UNUSED(removed)
    if (m_loading || m_pendingPos < 0 || added <= 0) return;
    if (position != m_pendingPos) return;
    // typed text after a format was chosen without a selection: it gets
    // that format (once the TextEdit is done with the change)
    const QTextCharFormat f = m_pending;
    m_pendingPos = -1;
    m_pending = QTextCharFormat();
    QMetaObject::invokeMethod(
        this,
        [this, f, position, added] {
            if (!m_doc) return;
            QTextCursor c(m_doc);
            c.joinPreviousEditBlock();
            c.setPosition(position);
            c.setPosition(std::min(position + added, m_doc->characterCount() - 1), QTextCursor::KeepAnchor);
            c.mergeCharFormat(f);
            c.endEditBlock();
            updateFormat();
        },
        Qt::QueuedConnection);
}

void NoteEditor::onBodyReplaced(const QString &id)
{
    if (id != m_noteId || !m_store) return;
    // own changes still to be written win over the file
    if (m_dirty) return;
    if (m_store->markdown(id) == m_lastSaved) return;
    reload();
}

// pictures: from the note folder, made smaller to the note's width
void NoteEditor::prepareImages()
{
    if (!m_store) return;
    for (QTextBlock b = m_doc->begin(); b.isValid(); b = b.next()) {
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment f = it.fragment();
            if (!f.charFormat().isImageFormat()) continue;
            QTextImageFormat img = f.charFormat().toImageFormat();
            const QString name = img.name();
            QImage image(m_store->imagePath(name));
            if (image.isNull()) continue;
            m_doc->addResource(QTextDocument::ImageResource, QUrl(name), image);
            const qreal scale = image.width() > m_imageWidth ? qreal(m_imageWidth) / image.width() : 1.0;
            img.setWidth(image.width() * scale);
            img.setHeight(image.height() * scale);
            QTextCursor c(m_doc);
            c.setPosition(f.position());
            c.setPosition(f.position() + f.length(), QTextCursor::KeepAnchor);
            c.setCharFormat(img);
        }
    }
}

void NoteEditor::styleLinks(int from, int to)
{
    for (QTextBlock b = m_doc->findBlock(from); b.isValid() && b.position() <= to; b = b.next()) {
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment f = it.fragment();
            const QTextCharFormat cf = f.charFormat();
            if (!cf.isAnchor() || cf.anchorHref().isEmpty() || cf.isImageFormat()) continue;
            QTextCharFormat m;
            m.setForeground(m_linkColor);
            m.setFontUnderline(true);
            QTextCursor c(m_doc);
            c.setPosition(f.position());
            c.setPosition(f.position() + f.length(), QTextCursor::KeepAnchor);
            c.mergeCharFormat(m);
        }
    }
}

// pasted text: no colours, fonts or spacing of its own
void NoteEditor::cleanRange(int from, int to)
{
    QTextCursor c(m_doc);
    for (QTextBlock b = m_doc->findBlock(from); b.isValid() && b.position() <= to; b = b.next()) {
        QTextBlockFormat bf = b.blockFormat();
        bf.setTopMargin(0);
        bf.setBottomMargin(0);
        QTextCursor bc(b);
        bc.setBlockFormat(bf);
    }
    c.setPosition(from);
    c.setPosition(to, QTextCursor::KeepAnchor);
    QTextCharFormat f;
    f.clearForeground();
    // fonts: the note's own
    for (QTextBlock b = m_doc->findBlock(from); b.isValid() && b.position() <= to; b = b.next()) {
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment fr = it.fragment();
            if (fr.position() + fr.length() < from || fr.position() > to) continue;
            QTextCharFormat cf = fr.charFormat();
            cf.clearForeground();
            cf.clearBackground();
            cf.clearProperty(QTextFormat::FontFamilies);
            cf.clearProperty(QTextFormat::FontPointSize);
            cf.clearProperty(QTextFormat::FontPixelSize);
            QTextCursor fc(m_doc);
            fc.setPosition(std::max(from, fr.position()));
            fc.setPosition(std::min(to, fr.position() + fr.length()), QTextCursor::KeepAnchor);
            fc.setCharFormat(cf);
        }
    }
    styleLinks(from, to);
}

// ---- the format at the cursor -------------------------------------------------------------

void NoteEditor::onCursorMoved()
{
    updateFormat();
}

void NoteEditor::updateFormat()
{
    if (!m_doc) return;
    QTextCursor c = selection();
    // with a selection: its last character; else the one before the cursor
    QTextCharFormat f = c.charFormat();
    if (m_pendingPos >= 0 && m_pendingPos == cursorPosition()) f.merge(m_pending);
    else if (m_pendingPos >= 0) {
        m_pendingPos = -1;
        m_pending = QTextCharFormat();
    }
    const bool b = f.fontWeight() >= QFont::DemiBold;
    const bool i = f.fontItalic();
    const bool u = f.fontUnderline() && !(f.isAnchor() && !f.anchorHref().isEmpty());
    const bool s = f.fontStrikeOut();
    const QString l = kindOf(c.block());
    const QString href = f.isAnchor() ? f.anchorHref() : QString();
    if (b != m_bold || i != m_italic || u != m_underline || s != m_strike || l != m_list || href != m_link) {
        m_bold = b;
        m_italic = i;
        m_underline = u;
        m_strike = s;
        m_list = l;
        m_link = href;
        Q_EMIT formatChanged();
    }
}

QString NoteEditor::kindOf(const QTextBlock &b) const
{
    if (b.blockFormat().marker() != QTextBlockFormat::MarkerType::NoMarker) return u"check"_s;
    if (const QTextList *l = b.textList()) return isOrdered(l->format().style()) ? u"number"_s : u"bullet"_s;
    return QString();
}

// ---- character formats --------------------------------------------------------------------

void NoteEditor::mergeAtCursor(const QTextCharFormat &f)
{
    QTextCursor c = selection();
    if (c.hasSelection()) {
        c.mergeCharFormat(f);
        updateFormat();
        return;
    }
    // inside a word: the whole word, as in most editors
    QTextCursor w = c;
    w.select(QTextCursor::WordUnderCursor);
    const int pos = c.position();
    if (w.hasSelection() && w.selectionStart() < pos && w.selectionEnd() > pos) {
        w.mergeCharFormat(f);
        updateFormat();
        return;
    }
    // else for what is typed next
    if (m_pendingPos != pos) m_pending = QTextCharFormat();
    m_pending.merge(f);
    m_pendingPos = pos;
    updateFormat();
}

void NoteEditor::toggleChar(int property, bool on)
{
    QTextCharFormat f;
    switch (property) {
    case QTextFormat::FontWeight: f.setFontWeight(on ? QFont::Bold : QFont::Normal); break;
    case QTextFormat::FontItalic: f.setFontItalic(on); break;
    case QTextFormat::TextUnderlineStyle: f.setFontUnderline(on); break;
    case QTextFormat::FontStrikeOut: f.setFontStrikeOut(on); break;
    }
    mergeAtCursor(f);
}

void NoteEditor::toggleBold() { toggleChar(QTextFormat::FontWeight, !m_bold); }
void NoteEditor::toggleItalic() { toggleChar(QTextFormat::FontItalic, !m_italic); }
void NoteEditor::toggleUnderline() { toggleChar(QTextFormat::TextUnderlineStyle, !m_underline); }
void NoteEditor::toggleStrike() { toggleChar(QTextFormat::FontStrikeOut, !m_strike); }

// ---- lists --------------------------------------------------------------------------------

void NoteEditor::setList(const QString &kind)
{
    if (!m_doc) return;
    QTextCursor sel = selection();
    QList<QTextBlock> blocks;
    for (QTextBlock b = m_doc->findBlock(sel.selectionStart()); b.isValid() && b.position() <= sel.selectionEnd(); b = b.next()) blocks << b;
    if (blocks.isEmpty()) return;
    QTextCursor c(m_doc);
    c.beginEditBlock();
    const bool off = kindOf(blocks.first()) == kind;
    if (off) {
        for (const QTextBlock &b : blocks) {
            if (QTextList *l = b.textList()) l->remove(b);
            QTextBlockFormat bf = b.blockFormat();
            bf.setIndent(0);
            bf.setMarker(QTextBlockFormat::MarkerType::NoMarker);
            bf.setObjectIndex(-1);
            QTextCursor(b).setBlockFormat(bf);
        }
    } else {
        QTextListFormat lf;
        lf.setStyle(kind == u"number" ? QTextListFormat::ListDecimal : QTextListFormat::ListDisc);
        lf.setIndent(1);
        QTextList *target = nullptr;
        for (const QTextBlock &b : blocks) {
            QTextList *l = b.textList();
            if (l) {
                // keep its level, change its kind
                QTextListFormat f = l->format();
                f.setStyle(lf.style());
                l->setFormat(f);
                if (!target) target = l;
            } else if (!target) {
                QTextCursor bc(b);
                target = bc.createList(lf);
            } else {
                target->add(b);
            }
        }
        for (const QTextBlock &b : blocks) {
            QTextBlockFormat bf = b.blockFormat();
            if (kind == u"check") {
                if (bf.marker() == QTextBlockFormat::MarkerType::NoMarker) bf.setMarker(QTextBlockFormat::MarkerType::Unchecked);
            } else {
                bf.setMarker(QTextBlockFormat::MarkerType::NoMarker);
            }
            QTextCursor(b).setBlockFormat(bf);
        }
    }
    c.endEditBlock();
    updateFormat();
}

void NoteEditor::toggleCheck()
{
    if (!m_doc) return;
    const QTextBlock b = selection().block();
    if (b.blockFormat().marker() == QTextBlockFormat::MarkerType::NoMarker) {
        setList(u"check"_s);
        return;
    }
    toggleCheckAt(b.blockNumber());
}

void NoteEditor::toggleCheckAt(int blockNumber)
{
    if (!m_doc) return;
    const QTextBlock b = m_doc->findBlockByNumber(blockNumber);
    if (!b.isValid()) return;
    QTextBlockFormat bf = b.blockFormat();
    const auto m = bf.marker();
    if (m == QTextBlockFormat::MarkerType::NoMarker) return;
    bf.setMarker(m == QTextBlockFormat::MarkerType::Checked ? QTextBlockFormat::MarkerType::Unchecked : QTextBlockFormat::MarkerType::Checked);
    QTextCursor(b).setBlockFormat(bf);
    updateFormat();
}

bool NoteEditor::isChecked(int blockNumber) const
{
    if (!m_doc) return false;
    return m_doc->findBlockByNumber(blockNumber).blockFormat().marker() == QTextBlockFormat::MarkerType::Checked;
}

// a block into the list of its level next to it, or a new one
void NoteEditor::moveToList(const QTextBlock &b, int indent)
{
    QTextList *old = b.textList();
    if (!old) return;
    QTextListFormat f = old->format();
    const QTextBlockFormat keep = b.blockFormat();
    old->remove(b);
    if (indent < 1) {
        QTextBlockFormat bf = b.blockFormat();
        bf.setIndent(0);
        bf.setMarker(QTextBlockFormat::MarkerType::NoMarker);
        bf.setObjectIndex(-1);
        QTextCursor(b).setBlockFormat(bf);
        return;
    }
    f.setIndent(indent);
    QTextList *target = nullptr;
    for (QTextBlock p = b.previous(); p.isValid(); p = p.previous()) {
        QTextList *pl = p.textList();
        if (!pl) break;
        if (pl->format().indent() == indent) {
            target = pl;
            break;
        }
        if (pl->format().indent() < indent) break;
    }
    if (target) {
        target->add(b);
    } else {
        QTextCursor bc(b);
        bc.createList(f);
    }
    QTextBlockFormat bf = b.blockFormat();
    bf.setMarker(keep.marker());
    QTextCursor(b).setBlockFormat(bf);
}

void NoteEditor::indent()
{
    if (!m_doc) return;
    QTextCursor sel = selection();
    QTextCursor c(m_doc);
    c.beginEditBlock();
    for (QTextBlock b = m_doc->findBlock(sel.selectionStart()); b.isValid() && b.position() <= sel.selectionEnd(); b = b.next())
        if (QTextList *l = b.textList()) moveToList(b, std::min(l->format().indent() + 1, 6));
    c.endEditBlock();
    updateFormat();
}

void NoteEditor::outdent()
{
    if (!m_doc) return;
    QTextCursor sel = selection();
    QTextCursor c(m_doc);
    c.beginEditBlock();
    for (QTextBlock b = m_doc->findBlock(sel.selectionStart()); b.isValid() && b.position() <= sel.selectionEnd(); b = b.next())
        if (QTextList *l = b.textList()) moveToList(b, l->format().indent() - 1);
    c.endEditBlock();
    updateFormat();
}

bool NoteEditor::handleReturn()
{
    if (!m_doc || selectionStart() != selectionEnd()) return false;
    QTextCursor c = selection();
    const QTextBlock b = c.block();
    QTextList *l = b.textList();
    const auto marker = b.blockFormat().marker();
    if (!l && marker == QTextBlockFormat::MarkerType::NoMarker) return false;
    if (b.text().isEmpty()) {
        // an empty item: one level up, or out of the list
        QTextCursor e(m_doc);
        e.beginEditBlock();
        if (l) moveToList(b, l->format().indent() - 1);
        QTextBlockFormat bf = m_doc->findBlockByNumber(b.blockNumber()).blockFormat();
        if (!m_doc->findBlockByNumber(b.blockNumber()).textList()) {
            bf.setMarker(QTextBlockFormat::MarkerType::NoMarker);
            QTextCursor(m_doc->findBlockByNumber(b.blockNumber())).setBlockFormat(bf);
        }
        e.endEditBlock();
        updateFormat();
        return true;
    }
    c.beginEditBlock();
    QTextBlockFormat bf = b.blockFormat();
    if (marker != QTextBlockFormat::MarkerType::NoMarker) bf.setMarker(QTextBlockFormat::MarkerType::Unchecked);
    QTextCharFormat cf = c.charFormat();
    cf.setAnchor(false);
    cf.setAnchorHref(QString());
    cf.clearForeground();
    if (!cf.isImageFormat()) c.insertBlock(bf, cf);
    else c.insertBlock(bf);
    c.endEditBlock();
    setCursorPosition(c.position());
    updateFormat();
    return true;
}

bool NoteEditor::handleSpace()
{
    if (!m_doc || selectionStart() != selectionEnd()) return false;
    QTextCursor c = selection();
    const QTextBlock b = c.block();
    if (b.textList() || b.blockFormat().marker() != QTextBlockFormat::MarkerType::NoMarker) return false;
    const QString before = b.text().left(c.position() - b.position());
    QString kind;
    if (before == u"-" || before == u"*" || before == u"•") kind = u"bullet"_s;
    else if (before == u"1." || before == u"1)") kind = u"number"_s;
    else if (before == u"[]" || before == u"[ ]" || before == u"-[]" || before == u"- [ ]" || before == u"-[ ]") kind = u"check"_s;
    else if (before == u"[x]" || before == u"- [x]") kind = u"done"_s;
    if (kind.isEmpty()) return false;
    c.beginEditBlock();
    c.setPosition(b.position());
    c.setPosition(b.position() + before.size(), QTextCursor::KeepAnchor);
    c.removeSelectedText();
    c.endEditBlock();
    setCursorPosition(b.position());
    // the list joins the same edit step
    setList(kind == u"done" ? u"check"_s : kind);
    if (kind == u"done") toggleCheckAt(b.blockNumber());
    return true;
}

bool NoteEditor::handleTab(bool back)
{
    if (!m_doc) return false;
    if (!selection().block().textList()) return false;
    if (back) outdent();
    else indent();
    return true;
}

// ---- pasting, pictures, links -------------------------------------------------------------

bool NoteEditor::paste()
{
    if (!m_doc) return false;
    const QMimeData *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime) return false;
    if (mime->hasImage()) {
        const QImage image = qvariant_cast<QImage>(mime->imageData());
        if (!image.isNull()) return insertImage(image);
    }
    if (mime->hasUrls()) {
        bool any = false;
        for (const QUrl &u : mime->urls())
            if (u.isLocalFile()) any = insertFile(u) || any;
        if (any) return true;
    }
    QTextCursor c = selection();
    if (mime->hasHtml()) {
        QTextDocument tmp;
        tmp.setHtml(mime->html());
        const QString md = Markdown::fromDocument(&tmp);
        c.beginEditBlock();
        c.removeSelectedText();
        const int from = c.position();
        const QTextDocumentFragment frag = QTextDocumentFragment::fromMarkdown(md.trimmed(), QTextDocument::MarkdownDialectGitHub);
        c.insertFragment(frag);
        const int to = c.position();
        cleanRange(from, to);
        c.endEditBlock();
        setCursorPosition(to);
        return true;
    }
    // an address alone becomes a link
    const QString text = mime->text().trimmed();
    static const QRegularExpression url(u"^(https?|ftp|mailto|file):[^\\s]+$"_s);
    if (url.match(text).hasMatch()) {
        if (c.hasSelection()) setLink(text);
        else insertText(QString(), -1), setLink(text);
        return true;
    }
    return false;
}

bool NoteEditor::insertImage(const QImage &image, int position)
{
    if (!m_doc || !m_store || image.isNull()) return false;
    const QString name = m_store->saveImage(m_noteId, image);
    if (name.isEmpty()) return false;
    m_doc->addResource(QTextDocument::ImageResource, QUrl(name), image);
    QTextImageFormat f;
    f.setName(name);
    const qreal scale = image.width() > m_imageWidth ? qreal(m_imageWidth) / image.width() : 1.0;
    f.setWidth(image.width() * scale);
    f.setHeight(image.height() * scale);
    QTextCursor c = selection();
    if (position >= 0) c.setPosition(std::clamp(position, 0, m_doc->characterCount() - 1));
    c.beginEditBlock();
    c.removeSelectedText();
    c.insertImage(f);
    c.endEditBlock();
    setCursorPosition(c.position());
    return true;
}

bool NoteEditor::insertFile(const QUrl &url, int position)
{
    if (!url.isLocalFile()) {
        if (url.isValid() && !url.scheme().isEmpty()) {
            insertText(QString(), position);
            setLink(url.toString());
            return true;
        }
        return false;
    }
    const QString path = url.toLocalFile();
    const QString type = QMimeDatabase().mimeTypeForFile(path).name();
    if (type.startsWith(u"image/"_s)) {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QImage image = reader.read();
        if (!image.isNull()) return insertImage(image, position);
    }
    if (!QFileInfo::exists(path)) return false;
    // another file: a link to it with its name
    QTextCursor c = selection();
    if (position >= 0) c.setPosition(std::clamp(position, 0, m_doc->characterCount() - 1));
    QTextCharFormat f = c.charFormat();
    f.setAnchor(true);
    f.setAnchorHref(url.toString());
    f.setFontUnderline(true);
    f.setForeground(m_linkColor);
    c.beginEditBlock();
    c.insertText(QFileInfo(path).fileName(), f);
    QTextCharFormat plain = f;
    plain.setAnchor(false);
    plain.setAnchorHref(QString());
    plain.setFontUnderline(false);
    plain.clearForeground();
    c.insertText(u" "_s, plain);
    c.endEditBlock();
    setCursorPosition(c.position());
    return true;
}

void NoteEditor::insertText(const QString &text, int position)
{
    if (!m_doc) return;
    QTextCursor c = selection();
    if (position >= 0) c.setPosition(std::clamp(position, 0, m_doc->characterCount() - 1));
    if (!text.isEmpty()) {
        c.insertText(text);
        setCursorPosition(c.position());
    } else {
        setCursorPosition(c.position());
    }
}

void NoteEditor::setLink(const QString &address)
{
    if (!m_doc) return;
    QString url = address.trimmed();
    if (url.isEmpty()) {
        removeLink();
        return;
    }
    // "example.org" is meant as a web address
    if (!url.contains(u':') && url.contains(u'.')) url.prepend(u"https://"_s);
    QTextCursor c = selection();
    QTextCharFormat f;
    f.setAnchor(true);
    f.setAnchorHref(url);
    f.setFontUnderline(true);
    f.setForeground(m_linkColor);
    if (!c.hasSelection()) {
        // inside a link: change its address
        const QTextBlock b = c.block();
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment fr = it.fragment();
            if (fr.position() <= c.position() && fr.position() + fr.length() >= c.position() && fr.charFormat().isAnchor()
                && !fr.charFormat().anchorHref().isEmpty()) {
                QTextCursor lc(m_doc);
                lc.setPosition(fr.position());
                lc.setPosition(fr.position() + fr.length(), QTextCursor::KeepAnchor);
                lc.mergeCharFormat(f);
                updateFormat();
                return;
            }
        }
        // else the address itself as the text
        c.beginEditBlock();
        QTextCharFormat base = c.charFormat();
        base.merge(f);
        c.insertText(address.trimmed(), base);
        QTextCharFormat plain = base;
        plain.setAnchor(false);
        plain.setAnchorHref(QString());
        plain.setFontUnderline(false);
        plain.clearForeground();
        c.insertText(u" "_s, plain);
        c.endEditBlock();
        setCursorPosition(c.position());
        updateFormat();
        return;
    }
    c.mergeCharFormat(f);
    updateFormat();
}

void NoteEditor::removeLink()
{
    if (!m_doc) return;
    QTextCursor c = selection();
    if (!c.hasSelection()) {
        const QTextBlock b = c.block();
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment fr = it.fragment();
            if (fr.position() <= c.position() && fr.position() + fr.length() >= c.position() && fr.charFormat().isAnchor()) {
                c.setPosition(fr.position());
                c.setPosition(fr.position() + fr.length(), QTextCursor::KeepAnchor);
                break;
            }
        }
    }
    if (!c.hasSelection()) return;
    QTextCharFormat f;
    f.setAnchor(false);
    f.setAnchorHref(QString());
    f.setFontUnderline(false);
    c.beginEditBlock();
    c.mergeCharFormat(f);
    // the link colour goes with it
    const int a = c.selectionStart(), e = c.selectionEnd();
    for (int p = a; p < e;) {
        QTextCursor fc(m_doc);
        fc.setPosition(p);
        fc.setPosition(p + 1, QTextCursor::KeepAnchor);
        QTextCharFormat cf = fc.charFormat();
        cf.clearForeground();
        fc.setCharFormat(cf);
        ++p;
    }
    c.endEditBlock();
    updateFormat();
}

// ---- mouse: boxes and links ---------------------------------------------------------------

QPointF NoteEditor::toDocument(const QPointF &p) const
{
    if (!m_item) return p;
    return p - QPointF(m_item->property("leftPadding").toReal(), m_item->property("topPadding").toReal());
}

QPointF NoteEditor::toItem(const QPointF &p) const
{
    if (!m_item) return p;
    return p + QPointF(m_item->property("leftPadding").toReal(), m_item->property("topPadding").toReal());
}

// the block whose box is at this place, -1 if none
int NoteEditor::markerHit(const QPointF &p) const
{
    if (!m_doc) return -1;
    for (QTextBlock b = m_doc->begin(); b.isValid(); b = b.next()) {
        if (b.blockFormat().marker() == QTextBlockFormat::MarkerType::NoMarker) continue;
        const QTextLayout *tl = b.layout();
        if (!tl || tl->lineCount() == 0) continue;
        const QTextLine line = tl->lineAt(0);
        const QPointF origin = tl->position();
        const qreal textX = origin.x() + line.cursorToX(0);
        const qreal top = origin.y() + line.y();
        const qreal h = line.height();
        if (p.y() >= top && p.y() < top + h && p.x() < textX + 1 && p.x() >= textX - h * 1.9) return b.blockNumber();
    }
    return -1;
}

QString NoteEditor::anchorAt(const QPointF &p) const
{
    if (!m_doc || !m_doc->documentLayout()) return {};
    // the character under the point: its line, then the place in it
    for (QTextBlock b = m_doc->begin(); b.isValid(); b = b.next()) {
        const QTextLayout *tl = b.layout();
        if (!tl) continue;
        const QPointF local = p - tl->position();
        for (int i = 0; i < tl->lineCount(); ++i) {
            const QTextLine line = tl->lineAt(i);
            if (local.y() < line.y() || local.y() >= line.y() + line.height()) continue;
            if (local.x() < line.x() || local.x() > line.x() + line.naturalTextWidth()) return {};
            int rel = line.xToCursor(local.x(), QTextLine::CursorOnCharacter);
            QTextCursor c(m_doc);
            c.setPosition(b.position() + rel + 1 <= b.position() + b.length() - 1 ? b.position() + rel + 1 : b.position() + rel);
            const QTextCharFormat f = c.charFormat();
            return f.isAnchor() ? f.anchorHref() : QString();
        }
    }
    return {};
}

QPointF NoteEditor::markerPoint(int blockNumber) const
{
    if (!m_doc) return {};
    const QTextBlock b = m_doc->findBlockByNumber(blockNumber);
    const QTextLayout *tl = b.isValid() ? b.layout() : nullptr;
    if (!tl || tl->lineCount() == 0) return {};
    const QTextLine line = tl->lineAt(0);
    const QPointF origin = tl->position();
    return toItem(QPointF(origin.x() + line.cursorToX(0) - line.height() * 0.7, origin.y() + line.y() + line.height() / 2));
}

QPointF NoteEditor::linkPoint(const QString &href) const
{
    if (!m_doc) return {};
    for (QTextBlock b = m_doc->begin(); b.isValid(); b = b.next()) {
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment f = it.fragment();
            if (f.charFormat().anchorHref() != href) continue;
            const QTextLayout *tl = b.layout();
            const int rel = f.position() - b.position() + f.length() / 2;
            const QTextLine line = tl->lineForTextPosition(rel);
            if (!line.isValid()) continue;
            return toItem(tl->position() + QPointF(line.cursorToX(rel), line.y() + line.height() / 2));
        }
    }
    return {};
}

int NoteEditor::blockCount() const
{
    return m_doc ? m_doc->blockCount() : 0;
}

QString NoteEditor::blockText(int blockNumber) const
{
    return m_doc ? m_doc->findBlockByNumber(blockNumber).text() : QString();
}

int NoteEditor::imageCount() const
{
    if (!m_doc) return 0;
    int n = 0;
    for (QTextBlock b = m_doc->begin(); b.isValid(); b = b.next())
        for (auto it = b.begin(); !it.atEnd(); ++it)
            if (it.fragment().charFormat().isImageFormat()) ++n;
    return n;
}

bool NoteEditor::eventFilter(QObject *watched, QEvent *event)
{
    if (watched != m_item) return false;
    switch (event->type()) {
    case QEvent::MouseButtonPress: {
        auto *e = static_cast<QMouseEvent *>(event);
        if (e->button() != Qt::LeftButton) return false;
        const QPointF p = toDocument(e->position());
        const int block = markerHit(p);
        if (block >= 0) {
            toggleCheckAt(block);
            return true;
        }
        m_pressedLink = anchorAt(p);
        m_pressPoint = e->position();
        return false;
    }
    case QEvent::MouseButtonRelease: {
        auto *e = static_cast<QMouseEvent *>(event);
        if (e->button() != Qt::LeftButton || m_pressedLink.isEmpty()) return false;
        const QString link = m_pressedLink;
        m_pressedLink.clear();
        const bool still = (e->position() - m_pressPoint).manhattanLength() < 6;
        if (still && anchorAt(toDocument(e->position())) == link) {
            Q_EMIT linkActivated(link);
            if (!testing()) QDesktopServices::openUrl(QUrl(link));
        }
        return false;
    }
    case QEvent::HoverMove: {
        auto *e = static_cast<QHoverEvent *>(event);
        const QPointF p = toDocument(e->position());
        const bool hand = markerHit(p) >= 0 || !anchorAt(p).isEmpty();
        QPointer<QQuickItem> item = m_item;
        QMetaObject::invokeMethod(
            this,
            [item, hand] {
                if (item) item->setCursor(hand ? Qt::PointingHandCursor : Qt::IBeamCursor);
            },
            Qt::QueuedConnection);
        return false;
    }
    default:
        return false;
    }
}
