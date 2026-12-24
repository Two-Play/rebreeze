/*
    One open file (or a new, unnamed one): its text as a QTextDocument, the
    encoding and line endings to save it with, whether it was changed, and
    a watch on the file for changes by other programs.

    The QTextDocument belongs to a hidden QML TextEdit, only so that the
    syntax highlighter of KSyntaxHighlighting (whose QML type takes a
    TextEdit) can work on it. The TextEdit is cut off from its document
    right away – it never lays it out or draws it – and the document gets
    the line-by-line layout of plain text editors (QPlainTextDocumentLayout)
    that stays fast with long files. EditorView draws and edits it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QTimer>

class QQmlEngine;
class QQuickItem;
class QTextDocument;

class Document : public QObject
{
    Q_OBJECT
    // the file; empty for a new document
    Q_PROPERTY(QString filePath READ filePath NOTIFY filePathChanged)
    Q_PROPERTY(QString fileName READ fileName NOTIFY filePathChanged)
    // the folder of the file, for "open" and "save as"
    Q_PROPERTY(QString folder READ folder NOTIFY filePathChanged)
    // a new document's name ("new 1"), given by the window
    Q_PROPERTY(QString untitledName READ untitledName WRITE setUntitledName NOTIFY filePathChanged)
    Q_PROPERTY(QString title READ title NOTIFY filePathChanged)
    Q_PROPERTY(bool modified READ modified NOTIFY modifiedChanged)
    Q_PROPERTY(QString encoding READ encoding NOTIFY formatChanged)
    Q_PROPERTY(QString lineEnding READ lineEnding NOTIFY formatChanged)
    Q_PROPERTY(bool mixedLineEndings READ mixedLineEndings NOTIFY formatChanged)
    // the last save made mixed line endings the same: a one-time hint (until acknowledged)
    Q_PROPERTY(bool unifiedLineEndings READ unifiedLineEndings NOTIFY formatChanged)
    // the MIME type from the name and the content, for the language
    Q_PROPERTY(QString mimeType READ mimeType NOTIFY mimeTypeChanged)
    // the language chosen for highlighting (a KSyntaxHighlighting name;
    // empty: chosen from the name and content), kept for the session
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)
    // the hidden TextEdit that holds the text, for the highlighter
    Q_PROPERTY(QObject *holder READ holder CONSTANT)
    // longer than the highlighting limit: shown without colours
    Q_PROPERTY(bool large READ large NOTIFY sizeChanged)
    Q_PROPERTY(qint64 byteSize READ byteSize NOTIFY sizeChanged)
    // the file changed or vanished on disk while open
    Q_PROPERTY(bool changedOnDisk READ changedOnDisk NOTIFY diskStateChanged)
    Q_PROPERTY(bool deletedOnDisk READ deletedOnDisk NOTIFY diskStateChanged)
    // the last error of load or save, readable for people
    Q_PROPERTY(QString errorString READ errorString NOTIFY errorChanged)
    Q_PROPERTY(bool readOnly READ readOnly NOTIFY filePathChanged)

public:
    explicit Document(QObject *parent = nullptr);
    ~Document() override;

    // the highlighting limit in bytes, and the largest file opened at all
    static qint64 highlightLimit();
    static void setHighlightLimit(qint64 bytes);
    static constexpr qint64 openLimit = 256ll * 1024 * 1024;

    QTextDocument *textDocument() const { return m_doc; }
    QString filePath() const { return m_path; }
    QString fileName() const;
    QString folder() const;
    QString untitledName() const { return m_untitledName; }
    void setUntitledName(const QString &name);
    QString title() const;
    bool modified() const;
    QString encoding() const { return m_encoding; }
    QString lineEnding() const { return m_lineEnding; }
    bool mixedLineEndings() const { return m_mixed; }
    bool unifiedLineEndings() const { return m_unified; }
    Q_INVOKABLE void acknowledgeLineEndings();
    QString mimeType() const { return m_mimeType; }
    QString language() const { return m_language; }
    void setLanguage(const QString &l);
    QObject *holder() const;
    bool large() const;
    qint64 byteSize() const { return m_byteSize; }
    bool changedOnDisk() const { return m_changedOnDisk; }
    bool deletedOnDisk() const { return m_deletedOnDisk; }
    QString errorString() const { return m_error; }
    bool readOnly() const { return m_readOnly; }

    // opens a file; false with errorString set if it cannot be read, is
    // not text or too large. encoding: empty to detect it
    Q_INVOKABLE bool load(const QString &path, const QString &encoding = QString());
    // writes the file (in its encoding and line endings)
    Q_INVOKABLE bool save();
    Q_INVOKABLE bool saveAs(const QString &path);
    // reads the file again, dropping the changes (also with another encoding)
    Q_INVOKABLE bool reload(const QString &encoding = QString());
    // the file on disk stays as it is, the open text wins
    Q_INVOKABLE void keepChanges();
    // for the session: the file as it was read or written, and a warning if it changed since
    Q_INVOKABLE QString diskHash() const { return QString::fromLatin1(m_diskHash.toHex()); }
    Q_INVOKABLE void markChangedOnDisk();
    // looks at the file now (the watcher may be late)
    Q_INVOKABLE bool changedOnDiskNow();
    // the encoding and line endings for the next save (the text stays)
    Q_INVOKABLE void setEncoding(const QString &encoding);
    Q_INVOKABLE void setLineEnding(const QString &lineEnding);
    // whether the text can be saved in that encoding
    Q_INVOKABLE bool canEncode(const QString &encoding) const;
    Q_INVOKABLE QStringList encodings() const;
    // the whole text (with \n), and replacing it (undoable)
    Q_INVOKABLE QString text() const;
    Q_INVOKABLE void setText(const QString &text);
    // the text of a restored session: the document counts as changed
    Q_INVOKABLE void restoreText(const QString &text, bool modified);
    Q_INVOKABLE void setModified(bool m);
    Q_INVOKABLE int lineCount() const;

    // for the window: the hidden TextEdit is made with this engine
    static void setEngine(QQmlEngine *engine);

Q_SIGNALS:
    void filePathChanged();
    void modifiedChanged();
    void formatChanged();
    void mimeTypeChanged();
    void languageChanged();
    void sizeChanged();
    void diskStateChanged();
    void errorChanged();
    // the text was replaced as a whole (load, reload)
    void aboutToReload();
    void reloaded();

private:
    void setError(const QString &e);
    void setPath(const QString &path);
    void watch();
    void checkDisk();
    void rememberDiskState();
    void detectMimeType(const QByteArray &head);
    void setByteSize(qint64 size);

    QPointer<QQuickItem> m_holder;
    QTextDocument *m_doc = nullptr;
    QString m_path;
    QString m_untitledName;
    QString m_encoding = QStringLiteral("UTF-8");
    QString m_lineEnding = QStringLiteral("LF");
    bool m_mixed = false;
    bool m_unified = false;
    bool m_bom = true;   // UTF-16: the file had a byte order mark
    QString m_mimeType = QStringLiteral("text/plain");
    QString m_language;
    qint64 m_byteSize = 0;
    bool m_changedOnDisk = false;
    bool m_deletedOnDisk = false;
    bool m_readOnly = false;
    QString m_error;
    // what the file was when last read or written, to tell own saves and
    // touches without changes from real changes
    QDateTime m_diskTime;
    qint64 m_diskSize = -1;
    QByteArray m_diskHash;
    QFileSystemWatcher m_watcher;
    QTimer m_diskCheck;
};
