/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "document.h"
#include "linelayout.h"
#include "textcodec.h"

#include <KLocalizedString>

#include <QCryptographicHash>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickTextDocument>
#include <QSaveFile>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>

using namespace Qt::StringLiterals;

namespace
{
QPointer<QQmlEngine> s_engine;
qint64 s_highlightLimit = 2 * 1024 * 1024;

QByteArray hashOf(const QByteArray &bytes)
{
    return QCryptographicHash::hash(bytes, QCryptographicHash::Sha1);
}
}

void Document::setEngine(QQmlEngine *engine)
{
    s_engine = engine;
}

qint64 Document::highlightLimit()
{
    return s_highlightLimit;
}

void Document::setHighlightLimit(qint64 bytes)
{
    s_highlightLimit = bytes;
}

Document::Document(QObject *parent)
    : QObject(parent)
{
    // the hidden TextEdit: it only lends its document to the highlighter
    if (s_engine) {
        QQmlComponent c(s_engine);
        c.setData("import QtQuick\nTextEdit { visible: false; textFormat: TextEdit.PlainText }\n", QUrl());
        m_holder = qobject_cast<QQuickItem *>(c.create());
        if (m_holder) {
            QQmlEngine::setObjectOwnership(m_holder, QQmlEngine::CppOwnership);
            m_holder->setParent(this);
            if (auto *td = m_holder->property("textDocument").value<QQuickTextDocument *>()) m_doc = td->textDocument();
        } else {
            qWarning() << "editor: hidden TextEdit:" << c.errorString();
        }
    }
    if (m_doc) {
        // the TextEdit lets go: it would lay out and draw every change
        m_doc->disconnect();
    } else {
        m_doc = new QTextDocument(this);
    }
    m_doc->setDocumentLayout(new LineLayout(m_doc));
    m_doc->setUndoRedoEnabled(true);
    m_doc->setPlainText(QString());
    m_doc->setModified(false);
    connect(m_doc, &QTextDocument::modificationChanged, this, &Document::modifiedChanged);

    m_diskCheck.setSingleShot(true);
    m_diskCheck.setInterval(150);
    connect(&m_diskCheck, &QTimer::timeout, this, &Document::checkDisk);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_diskCheck.start(); });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_diskCheck.start(); });
}

Document::~Document()
{
    // the document belongs to the TextEdit's control; it goes with it
    delete m_holder;
}

QObject *Document::holder() const
{
    return m_holder;
}

QString Document::fileName() const
{
    return QFileInfo(m_path).fileName();
}

QString Document::folder() const
{
    return m_path.isEmpty() ? QString() : QFileInfo(m_path).absolutePath();
}

void Document::setUntitledName(const QString &name)
{
    if (m_untitledName == name) return;
    m_untitledName = name;
    Q_EMIT filePathChanged();
}

QString Document::title() const
{
    return m_path.isEmpty() ? m_untitledName : fileName();
}

bool Document::modified() const
{
    return m_doc->isModified();
}

void Document::setModified(bool m)
{
    m_doc->setModified(m);
}

void Document::setLanguage(const QString &l)
{
    if (m_language == l) return;
    m_language = l;
    Q_EMIT languageChanged();
}

bool Document::large() const
{
    return m_byteSize > s_highlightLimit;
}

void Document::setByteSize(qint64 size)
{
    if (m_byteSize == size) return;
    m_byteSize = size;
    Q_EMIT sizeChanged();
}

void Document::setError(const QString &e)
{
    m_error = e;
    Q_EMIT errorChanged();
}

void Document::setPath(const QString &path)
{
    const QString abs = path.isEmpty() ? QString() : QFileInfo(path).absoluteFilePath();
    const QFileInfo info(abs);
    m_readOnly = info.exists() && !info.isWritable();
    if (m_path == abs) {
        Q_EMIT filePathChanged();
        return;
    }
    m_path = abs;
    watch();
    Q_EMIT filePathChanged();
}

void Document::watch()
{
    if (!m_watcher.files().isEmpty()) m_watcher.removePaths(m_watcher.files());
    if (!m_watcher.directories().isEmpty()) m_watcher.removePaths(m_watcher.directories());
    if (m_path.isEmpty()) return;
    if (QFileInfo::exists(m_path)) m_watcher.addPath(m_path);
    // the folder too: a file saved by replacing it, or made again, is only
    // seen there
    m_watcher.addPath(QFileInfo(m_path).absolutePath());
}

void Document::rememberDiskState()
{
    const QFileInfo info(m_path);
    m_diskTime = info.lastModified();
    m_diskSize = info.exists() ? info.size() : -1;
}

void Document::checkDisk()
{
    if (m_path.isEmpty()) return;
    const QFileInfo info(m_path);
    // a file saved by replacing it is a new file: watch that one
    if (info.exists() && !m_watcher.files().contains(m_path)) m_watcher.addPath(m_path);
    const bool deleted = !info.exists();
    bool changed = false;
    if (!deleted && (info.size() != m_diskSize || info.lastModified() != m_diskTime)) {
        QFile f(m_path);
        if (f.open(QIODevice::ReadOnly) && f.size() <= openLimit) {
            const QByteArray h = hashOf(f.readAll());
            changed = h != m_diskHash;
        }
        // the same bytes (touched only): nothing to ask
        if (!changed) rememberDiskState();
    }
    const bool newChanged = !deleted && (changed || m_changedOnDisk);
    if (deleted != m_deletedOnDisk || newChanged != m_changedOnDisk) {
        m_deletedOnDisk = deleted;
        m_changedOnDisk = newChanged;
        Q_EMIT diskStateChanged();
    }
}

void Document::detectMimeType(const QByteArray &head)
{
    QMimeDatabase db;
    const QMimeType mt = m_path.isEmpty() ? db.mimeTypeForData(head) : db.mimeTypeForFileNameAndData(m_path, head);
    const QString name = mt.isValid() ? mt.name() : u"text/plain"_s;
    if (name == m_mimeType) return;
    m_mimeType = name;
    Q_EMIT mimeTypeChanged();
}

bool Document::load(const QString &path, const QString &encoding)
{
    const QFileInfo info(path);
    if (info.isDir()) {
        setError(i18n("“%1” is a folder.", info.fileName()));
        return false;
    }
    QFile f(path);
    if (!f.exists()) {
        setError(i18n("“%1” does not exist.", info.fileName()));
        return false;
    }
    if (!info.isFile()) {
        setError(i18n("“%1” is not a regular file.", info.fileName()));
        return false;
    }
    if (f.size() > openLimit) {
        setError(i18n("“%1” is too large to open here (%2).", info.fileName(), QLocale().formattedDataSize(f.size())));
        return false;
    }
    if (!f.open(QIODevice::ReadOnly)) {
        setError(i18n("“%1” cannot be read: %2", info.fileName(), f.errorString()));
        return false;
    }
    // never more than the limit, whatever the file claims to be
    const QByteArray bytes = f.read(openLimit + 1);
    if (bytes.size() > openLimit) {
        setError(i18n("“%1” is too large to open here (%2).", info.fileName(), QLocale().formattedDataSize(bytes.size())));
        return false;
    }
    TextCodec::Decoded d = TextCodec::decode(bytes, encoding);
    if (d.binary && encoding.isEmpty()) {
        setError(i18n("“%1” is not a text file. It may be a program, a picture or an archive, which this editor cannot show.", info.fileName()));
        return false;
    }
    setError(QString());
    m_diskHash = hashOf(bytes);
    // the size first: a large file is not highlighted, and the highlighter
    // must know before the text arrives
    setByteSize(bytes.size());
    m_encoding = d.encoding;
    m_lineEnding = d.lineEnding;
    m_mixed = d.mixedLineEndings;
    m_unified = false;
    m_bom = d.hadBom;
    Q_EMIT formatChanged();
    setPath(path);
    detectMimeType(bytes.left(4096));
    Q_EMIT aboutToReload();
    m_doc->setPlainText(d.text);
    m_doc->setModified(false);
    rememberDiskState();
    const bool wasOff = m_changedOnDisk || m_deletedOnDisk;
    m_changedOnDisk = m_deletedOnDisk = false;
    if (wasOff) Q_EMIT diskStateChanged();
    Q_EMIT reloaded();
    return true;
}

bool Document::reload(const QString &encoding)
{
    if (m_path.isEmpty()) return false;
    return load(m_path, encoding);
}

void Document::markChangedOnDisk()
{
    if (m_changedOnDisk) return;
    m_changedOnDisk = true;
    Q_EMIT diskStateChanged();
}

bool Document::changedOnDiskNow()
{
    checkDisk();
    return m_changedOnDisk;
}

void Document::keepChanges()
{
    // the text in the editor is what counts now; it differs from the file
    QFile f(m_path);
    if (f.open(QIODevice::ReadOnly)) m_diskHash = hashOf(f.readAll());
    rememberDiskState();
    m_changedOnDisk = false;
    m_deletedOnDisk = false;
    m_doc->setModified(true);
    Q_EMIT diskStateChanged();
}

bool Document::save()
{
    if (m_path.isEmpty()) {
        setError(i18n("The document has no file name yet."));
        return false;
    }
    const QString text = this->text();
    if (!TextCodec::canEncode(text, m_encoding)) {
        setError(i18n("Some characters cannot be written in %1. Choose another encoding, such as UTF-8.", m_encoding));
        return false;
    }
    const QByteArray bytes = TextCodec::encode(text, m_encoding, m_lineEnding, nullptr, m_bom);
    // the watcher sees our own writing too; what is written is known
    const QByteArray oldHash = m_diskHash;
    m_diskHash = hashOf(bytes);
    QSaveFile f(m_path);
    // a file in a folder that cannot be written to, but is itself writable
    f.setDirectWriteFallback(true);
    if (!f.open(QIODevice::WriteOnly) || f.write(bytes) != bytes.size() || !f.commit()) {
        setError(i18n("“%1” could not be saved: %2", fileName(), f.errorString()));
        m_diskHash = oldHash;
        return false;
    }
    setError(QString());
    setByteSize(bytes.size());
    m_doc->setModified(false);
    // saving writes one kind of line ending: say so once, if there were several
    if (m_mixed) m_unified = true;
    m_mixed = false;
    Q_EMIT formatChanged();
    rememberDiskState();
    watch();
    if (m_changedOnDisk || m_deletedOnDisk) {
        m_changedOnDisk = m_deletedOnDisk = false;
        Q_EMIT diskStateChanged();
    }
    return true;
}

bool Document::saveAs(const QString &path)
{
    const QString old = m_path;
    setPath(path);
    if (!save()) {
        setPath(old);
        return false;
    }
    detectMimeType(TextCodec::encode(text().left(4096), u"UTF-8"_s, u"LF"_s));
    return true;
}

void Document::setEncoding(const QString &encoding)
{
    if (m_encoding == encoding || !TextCodec::encodings().contains(encoding)) return;
    m_encoding = encoding;
    m_bom = true;   // a chosen encoding gets its mark
    m_doc->setModified(true);
    Q_EMIT formatChanged();
}

void Document::acknowledgeLineEndings()
{
    if (!m_unified) return;
    m_unified = false;
    Q_EMIT formatChanged();
}

void Document::setLineEnding(const QString &lineEnding)
{
    if (m_lineEnding == lineEnding && !m_mixed) return;
    m_lineEnding = lineEnding;
    m_mixed = false;
    m_unified = false;
    m_doc->setModified(true);
    Q_EMIT formatChanged();
}

bool Document::canEncode(const QString &encoding) const
{
    return TextCodec::canEncode(text(), encoding);
}

QStringList Document::encodings() const
{
    return TextCodec::encodings();
}

QString Document::text() const
{
    // not toPlainText(): that turns a no-break space into a plain one
    return m_doc->toRawText().replace(QChar::ParagraphSeparator, u'\n').replace(QChar::LineSeparator, u'\n');
}

void Document::setText(const QString &text)
{
    QTextCursor c(m_doc);
    c.select(QTextCursor::Document);
    c.insertText(text);
}

void Document::restoreText(const QString &text, bool modified)
{
    setByteSize(text.toUtf8().size());
    Q_EMIT aboutToReload();
    m_doc->setPlainText(text);
    m_doc->setModified(modified);
    Q_EMIT reloaded();
}

int Document::lineCount() const
{
    return m_doc->blockCount();
}
