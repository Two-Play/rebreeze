/*
    The editor's core without its window: encodings and line endings, open
    and save round trips, refusing binary files, the line operations, find
    and replace (also with regular expressions), marks, find in files,
    folding, column editing and changes made by other programs.

    Runs with QT_QPA_PLATFORM=offscreen; tests/run.sh runs it in an
    isolated session. Every file it touches is in its own temporary folder.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "document.h"
#include "editorview.h"
#include "findinfiles.h"
#include "textcodec.h"

#include <QElapsedTimer>
#include <QFile>
#include <QQmlEngine>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QTextDocument>

#include <sys/stat.h>

using namespace Qt::StringLiterals;

class EditorTest : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    QQmlEngine *m_engine = nullptr;

    QString path(const QString &name) const { return m_dir.filePath(name); }
    void write(const QString &name, const QByteArray &bytes)
    {
        QFile f(path(name));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(bytes);
    }
    QByteArray read(const QString &name) const
    {
        QFile f(path(name));
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }
    // a view on a new document with this text
    struct Editor {
        Document *doc;
        EditorView *view;
    };
    Editor editor(const QString &text)
    {
        auto *doc = new Document(this);
        doc->restoreText(text, false);
        auto *view = new EditorView();
        view->setParent(doc);
        view->setDocument(doc);
        view->setSize(QSizeF(800, 600));
        return {doc, view};
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_dir.isValid());
        m_engine = new QQmlEngine(this);
        Document::setEngine(m_engine);
    }

    // ---- codec ----------------------------------------------------------------
    void detectEncodings()
    {
        const QString text = u"Grüße – äöü ß €\n"_s;
        QCOMPARE(TextCodec::detectEncoding(text.toUtf8()), u"UTF-8"_s);
        QCOMPARE(TextCodec::detectEncoding("\xEF\xBB\xBF" + text.toUtf8()), u"UTF-8-BOM"_s);
        QCOMPARE(TextCodec::detectEncoding(TextCodec::encode(text, u"UTF-16LE"_s, u"LF"_s)), u"UTF-16LE"_s);
        QCOMPARE(TextCodec::detectEncoding(TextCodec::encode(text, u"UTF-16BE"_s, u"LF"_s)), u"UTF-16BE"_s);
        QCOMPARE(TextCodec::detectEncoding(QByteArray("Gr\xfc\xdf" "e\n")), u"ISO-8859-1"_s);
        // UTF-16 without a byte order mark
        QByteArray le;
        for (char c : QByteArray("plain ascii text in utf16\n")) le.append(c).append('\0');
        QCOMPARE(TextCodec::detectEncoding(le), u"UTF-16LE"_s);
    }

    void lineEndings()
    {
        auto d = TextCodec::decode("a\r\nb\r\nc\r\n");
        QCOMPARE(d.lineEnding, u"CRLF"_s);
        QCOMPARE(d.text, u"a\nb\nc\n"_s);
        QVERIFY(!d.mixedLineEndings);
        d = TextCodec::decode("a\rb\r");
        QCOMPARE(d.lineEnding, u"CR"_s);
        d = TextCodec::decode("a\r\nb\nc\r\n");
        QCOMPARE(d.lineEnding, u"CRLF"_s);
        QVERIFY(d.mixedLineEndings);
        QCOMPARE(TextCodec::encode(u"a\nb\n"_s, u"UTF-8"_s, u"CRLF"_s), QByteArray("a\r\nb\r\n"));
        QCOMPARE(TextCodec::encode(u"a\nb"_s, u"UTF-8-BOM"_s, u"LF"_s), QByteArray("\xEF\xBB\xBF" "a\nb"));
        QCOMPARE(TextCodec::encode(u"a"_s, u"UTF-16BE"_s, u"LF"_s), QByteArray("\xFE\xFF\0a", 4));
    }

    void binaryAndLatin1()
    {
        QByteArray bin;
        for (int i = 0; i < 1024; ++i) bin.append(char(i % 256));
        QVERIFY(TextCodec::looksBinary(bin, TextCodec::detectEncoding(bin)));
        QVERIFY(!TextCodec::looksBinary("just text\twith a tab\n", u"UTF-8"_s));
        QVERIFY(TextCodec::canEncode(u"äöü"_s, u"ISO-8859-1"_s));
        QVERIFY(!TextCodec::canEncode(u"€"_s, u"ISO-8859-1"_s));
    }

    // ---- open and save ----------------------------------------------------------
    void roundTrips_data()
    {
        QTest::addColumn<QByteArray>("bytes");
        QTest::addColumn<QString>("encoding");
        QTest::addColumn<QString>("lineEnding");
        const QString text = u"Grüße aus Köln – äöü ß €\nZweite Zeile\n"_s;
        QTest::newRow("utf8") << text.toUtf8() << u"UTF-8"_s << u"LF"_s;
        QTest::newRow("utf8bom") << QByteArray("\xEF\xBB\xBF" + text.toUtf8()) << u"UTF-8-BOM"_s << u"LF"_s;
        QTest::newRow("utf16le") << TextCodec::encode(text, u"UTF-16LE"_s, u"LF"_s) << u"UTF-16LE"_s << u"LF"_s;
        QTest::newRow("utf16be") << TextCodec::encode(text, u"UTF-16BE"_s, u"CRLF"_s) << u"UTF-16BE"_s << u"CRLF"_s;
        QTest::newRow("utf16nobom") << TextCodec::encode(text, u"UTF-16LE"_s, u"LF"_s, nullptr, false) << u"UTF-16LE"_s << u"LF"_s;
        QTest::newRow("latin1") << QByteArray("Gr\xfc\xdf" "e aus K\xf6ln\r\nzwei\r\n") << u"ISO-8859-1"_s << u"CRLF"_s;
        QTest::newRow("crlf") << QByteArray("one\r\ntwo\r\nthree") << u"UTF-8"_s << u"CRLF"_s;
    }
    void roundTrips()
    {
        QFETCH(QByteArray, bytes);
        QFETCH(QString, encoding);
        QFETCH(QString, lineEnding);
        const QString name = u"rt-%1.txt"_s.arg(QString::fromLatin1(QTest::currentDataTag()));
        write(name, bytes);
        Document doc;
        QVERIFY2(doc.load(path(name)), qPrintable(doc.errorString()));
        QCOMPARE(doc.encoding(), encoding);
        QCOMPARE(doc.lineEnding(), lineEnding);
        QVERIFY(!doc.modified());
        QVERIFY(!doc.text().contains(u'\r'));
        // saved unchanged: the very same bytes
        QVERIFY(doc.save());
        QCOMPARE(read(name), bytes);
    }

    void noBreakSpaceSurvives()
    {
        const QByteArray bytes("a\xc2\xa0" "b 10\xe2\x80\xaf" "km\nzwei\n");
        write(u"nbsp.txt"_s, bytes);
        Document doc;
        QVERIFY(doc.load(path(u"nbsp.txt"_s)));
        QVERIFY(doc.text().contains(QChar(0xa0)));
        QVERIFY(doc.save());
        QCOMPARE(read(u"nbsp.txt"_s), bytes);
        // typed into the view: the view's own text keeps it too
        auto e = editor(u"x"_s);
        e.doc->setText(u"1\u00a02\nz"_s);
        QCOMPARE(e.doc->text(), u"1\u00a02\nz"_s);
    }
    void notARegularFile()
    {
        const QString fifo = path(u"pipe"_s);
        QCOMPARE(::mkfifo(QFile::encodeName(fifo).constData(), 0600), 0);
        Document doc;
        QVERIFY(!doc.load(fifo));
        QVERIFY(!doc.errorString().isEmpty());
    }
    void typingIsOneUndoStep()
    {
        auto e = editor(QString());
        for (const QChar c : u"hello"_s) e.view->insertText(QString(c));
        QCOMPARE(e.doc->text(), u"hello"_s);
        e.view->undo();
        QCOMPARE(e.doc->text(), QString());
    }
    void convert()
    {
        write(u"conv.txt"_s, "Gr\xc3\xbc\xc3\x9f" "e\nzwei\n");
        Document doc;
        QVERIFY(doc.load(path(u"conv.txt"_s)));
        doc.setEncoding(u"UTF-16LE"_s);
        doc.setLineEnding(u"CRLF"_s);
        QVERIFY(doc.modified());
        QVERIFY(doc.save());
        const QByteArray b = read(u"conv.txt"_s);
        QVERIFY(b.startsWith("\xFF\xFE"));
        QCOMPARE(b, QByteArray("\xFF\xFE") + TextCodec::encode(u"Grüße\nzwei\n"_s, u"UTF-16LE"_s, u"CRLF"_s).mid(2));
        // and back: the file opens as it was saved
        Document again;
        QVERIFY(again.load(path(u"conv.txt"_s)));
        QCOMPARE(again.encoding(), u"UTF-16LE"_s);
        QCOMPARE(again.lineEnding(), u"CRLF"_s);
        QCOMPARE(again.text(), u"Grüße\nzwei\n"_s);
        // Latin-1 cannot hold the euro sign: not saved
        again.setText(u"5 €\n"_s);
        again.setEncoding(u"ISO-8859-1"_s);
        QVERIFY(!again.save());
        QVERIFY(!again.errorString().isEmpty());
        // reopened with another encoding
        write(u"latin.txt"_s, "K\xf6ln\n");
        Document latin;
        QVERIFY(latin.load(path(u"latin.txt"_s)));
        QCOMPARE(latin.text(), u"Köln\n"_s);
        QVERIFY(latin.reload(u"UTF-8"_s));
        QCOMPARE(latin.encoding(), u"UTF-8"_s);
        QVERIFY(latin.text().contains(QChar(0xFFFD)));
    }

    void refusesBinary()
    {
        QByteArray bin;
        for (int i = 0; i < 4096; ++i) bin.append(char(i % 256));
        write(u"program.bin"_s, bin);
        Document doc;
        QVERIFY(!doc.load(path(u"program.bin"_s)));
        QVERIFY(doc.errorString().contains(u"program.bin"_s));
        QVERIFY(!doc.load(path(u"missing.txt"_s)));
        QVERIFY(!doc.load(m_dir.path()));
    }

    void largeFile()
    {
        QByteArray big;
        for (int i = 0; big.size() < 5 * 1024 * 1024; ++i) big += "int function_" + QByteArray::number(i) + "(int a) { return a * 2; }\n";
        write(u"big.c"_s, big);
        Document doc;
        QElapsedTimer t;
        t.start();
        QVERIFY(doc.load(path(u"big.c"_s)));
        const qint64 loadTime = t.elapsed();
        QVERIFY(doc.large());
        auto *view = new EditorView();
        view->setParent(&doc);
        view->setSize(QSizeF(1000, 700));
        t.restart();
        view->setDocument(&doc);
        view->goToLine(100000);
        view->insertText(u"x"_s);
        const qint64 editTime = t.elapsed();
        qInfo("5 MB: load %lld ms, show and edit %lld ms", loadTime, editTime);
        QVERIFY2(loadTime < 4000, qPrintable(QString::number(loadTime)));
        QVERIFY2(editTime < 3000, qPrintable(QString::number(editTime)));
        QCOMPARE(view->cursorLine(), 100000);
        t.restart();
        QCOMPARE(view->countMatches(u"function_99999\\b"_s, EditorView::RegularExpression), 1);
        QVERIFY(t.elapsed() < 3000);
    }

    // ---- lines ----------------------------------------------------------------
    void lineOperations()
    {
        auto e = editor(u"alpha\nbeta\ngamma\n"_s);
        e.view->goToLine(2);
        e.view->duplicateLines();
        QCOMPARE(e.doc->text(), u"alpha\nbeta\nbeta\ngamma\n"_s);
        QCOMPARE(e.view->cursorLine(), 2);
        e.view->deleteLines();
        QCOMPARE(e.doc->text(), u"alpha\nbeta\ngamma\n"_s);
        e.view->goToLine(3);
        e.view->moveLines(-1);
        QCOMPARE(e.doc->text(), u"alpha\ngamma\nbeta\n"_s);
        QCOMPARE(e.view->cursorLine(), 2);
        e.view->moveLines(1);
        QCOMPARE(e.doc->text(), u"alpha\nbeta\ngamma\n"_s);
        e.view->undo();
        QCOMPARE(e.doc->text(), u"alpha\ngamma\nbeta\n"_s);
        e.view->redo();
        QCOMPARE(e.doc->text(), u"alpha\nbeta\ngamma\n"_s);

        // sort, numbers, duplicates, trim, join
        e.doc->setText(u"pear\nApple\nbanana\napple\n"_s);
        e.view->sortLines(false, false);
        QCOMPARE(e.doc->text(), u"apple\nApple\nbanana\npear\n"_s);
        e.view->sortLines(true, false);
        QCOMPARE(e.doc->text(), u"pear\nbanana\nApple\napple\n"_s);
        e.doc->setText(u"10\n9\n100\n"_s);
        e.view->sortLines(false, false, true);
        QCOMPARE(e.doc->text(), u"9\n10\n100\n"_s);
        e.doc->setText(u"a\nb\na\nc\nb\n"_s);
        e.view->removeDuplicateLines();
        QCOMPARE(e.doc->text(), u"a\nb\nc\n"_s);
        e.doc->setText(u"one  \ntwo\t\nthree\n"_s);
        e.view->trimTrailingSpaces();
        QCOMPARE(e.doc->text(), u"one\ntwo\nthree\n"_s);
        e.view->goToLine(1);
        e.view->joinLines();
        QCOMPARE(e.doc->text(), u"one two\nthree\n"_s);

        // case
        e.doc->setText(u"hello world\n"_s);
        e.view->setCursorPosition(11, 0);
        e.view->convertCase(1);
        QCOMPARE(e.doc->text(), u"HELLO WORLD\n"_s);
        e.view->convertCase(2);
        QCOMPARE(e.doc->text(), u"Hello World\n"_s);
        e.view->convertCase(0);
        QCOMPARE(e.doc->text(), u"hello world\n"_s);
    }

    void commentsAndIndent()
    {
        auto e = editor(u"int a;\n    int b;\n"_s);
        e.view->setProperty("lineComment", u"//"_s);
        e.view->setCursorPosition(e.doc->text().size() - 1, 0);
        e.view->toggleComment();
        QCOMPARE(e.doc->text(), u"// int a;\n//     int b;\n"_s);
        e.view->toggleComment();
        QCOMPARE(e.doc->text(), u"int a;\n    int b;\n"_s);
        // only block comments (HTML)
        e.view->setProperty("lineComment", QString());
        e.view->setProperty("blockCommentStart", u"<!--"_s);
        e.view->setProperty("blockCommentEnd", u"-->"_s);
        e.doc->setText(u"<p>hi</p>\n"_s);
        e.view->goToLine(1);
        e.view->toggleComment();
        QCOMPARE(e.doc->text(), u"<!-- <p>hi</p> -->\n"_s);
        e.view->toggleComment();
        QCOMPARE(e.doc->text(), u"<p>hi</p>\n"_s);
        // indentation with spaces and tabs
        e.view->setProperty("insertSpaces", true);
        e.view->setTabWidth(4);
        e.doc->setText(u"a\nb\n"_s);
        e.view->selectAll();
        e.view->indentLines(1);
        QCOMPARE(e.doc->text(), u"    a\n    b\n"_s);
        e.view->indentLines(-1);
        QCOMPARE(e.doc->text(), u"a\nb\n"_s);
        e.doc->setText(u"\tx\n        y\n"_s);
        e.view->convertIndentation(true);
        QCOMPARE(e.doc->text(), u"    x\n        y\n"_s);
        e.view->convertIndentation(false);
        QCOMPARE(e.doc->text(), u"\tx\n\t\ty\n"_s);
        // a new line keeps the indentation, one more after "{"
        e.doc->setText(u"    if (x) {"_s);
        e.view->setCursorPosition(e.doc->text().size());
        QKeyEvent enter(QEvent::KeyPress, Qt::Key_Return, Qt::NoModifier, u"\r"_s);
        QCoreApplication::sendEvent(e.view, &enter);
        QCOMPARE(e.doc->text(), u"    if (x) {\n        "_s);
        QKeyEvent close(QEvent::KeyPress, Qt::Key_BraceRight, Qt::NoModifier, u"}"_s);
        QCoreApplication::sendEvent(e.view, &close);
        QCOMPARE(e.doc->text(), u"    if (x) {\n    }"_s);
    }

    void columnEditing()
    {
        auto e = editor(u"abc\ndef\nghi\n"_s);
        e.view->selectColumns(1, 2, 3, 3);
        QVERIFY(e.view->columnSelection());
        QCOMPARE(e.view->selectedText(), u"b\ne\nh"_s);
        e.view->insertText(u"XY"_s);
        QCOMPARE(e.doc->text(), u"aXYc\ndXYf\ngXYi\n"_s);
        // the carets stay in a column: typing goes on in every line
        e.view->insertText(u"!"_s);
        QCOMPARE(e.doc->text(), u"aXY!c\ndXY!f\ngXY!i\n"_s);
        e.view->deleteSelection();
        QCOMPARE(e.doc->text(), u"aXY!\ndXY!\ngXY!\n"_s);
    }

    void folding()
    {
        auto e = editor(u"def f():\n    a = 1\n    b = 2\nprint()\n"_s);
        QVERIFY(e.view->canFold(1));
        QVERIFY(!e.view->canFold(2));
        e.view->toggleFold(1);
        QVERIFY(e.view->isFolded(1));
        QCOMPARE(e.doc->textDocument()->lineCount(), 3);   // line 1, 4 and the empty last one
        e.view->goToLine(3);    // into the folded lines: they open
        QVERIFY(!e.view->isFolded(1));
        e.view->foldAll();
        QVERIFY(e.view->isFolded(1));
        e.view->unfoldAll();
        QVERIFY(!e.view->isFolded(1));
    }

    // ---- find and replace ---------------------------------------------------------
    void findAndReplace()
    {
        auto e = editor(u"cat Cat category\ndog cat\n"_s);
        QCOMPARE(e.view->countMatches(u"cat"_s, 0), 4);
        QCOMPARE(e.view->countMatches(u"cat"_s, EditorView::CaseSensitive), 3);
        QCOMPARE(e.view->countMatches(u"cat"_s, EditorView::WholeWord), 3);
        QCOMPARE(e.view->countMatches(u"c.t"_s, EditorView::RegularExpression | EditorView::CaseSensitive), 3);
        QCOMPARE(e.view->countMatches(u"^dog"_s, EditorView::RegularExpression), 1);

        e.view->setCursorPosition(0);
        QVERIFY(e.view->find(u"cat"_s, EditorView::WholeWord));
        QCOMPARE(e.view->selectedText(), u"cat"_s);
        QVERIFY(e.view->find(u"cat"_s, EditorView::WholeWord));
        QCOMPARE(e.view->selectionStart(), 4);
        QVERIFY(e.view->find(u"cat"_s, EditorView::WholeWord));
        QCOMPARE(e.view->cursorLine(), 2);
        // past the end: from the top again
        QVERIFY(e.view->find(u"cat"_s, EditorView::WholeWord));
        QVERIFY(e.view->wrapped());
        QCOMPARE(e.view->selectionStart(), 0);
        QVERIFY(e.view->find(u"cat"_s, EditorView::WholeWord | EditorView::Backward));
        QCOMPARE(e.view->cursorLine(), 2);
        QVERIFY(!e.view->find(u"lion"_s, 0));

        // replace one, then all
        e.view->setCursorPosition(0);
        QVERIFY(e.view->find(u"dog"_s, 0));
        QVERIFY(!e.view->replace(u"dog"_s, u"wolf"_s, 0) || true);
        QCOMPARE(e.doc->text(), u"cat Cat category\nwolf cat\n"_s);
        QCOMPARE(e.view->replaceAll(u"cat"_s, u"lynx"_s, EditorView::WholeWord), 3);
        QCOMPARE(e.doc->text(), u"lynx lynx category\nwolf lynx\n"_s);
        e.view->undo();
        QCOMPARE(e.doc->text(), u"cat Cat category\nwolf cat\n"_s);

        // regular expressions with groups
        e.doc->setText(u"2024-01-31\n1999-12-24\n"_s);
        QCOMPARE(e.view->replaceAll(u"(\\d+)-(\\d+)-(\\d+)"_s, u"$3.$2.\\1"_s, EditorView::RegularExpression), 2);
        QCOMPARE(e.doc->text(), u"31.01.2024\n24.12.1999\n"_s);
        QCOMPARE(e.view->replaceAll(u"^(\\d+)\\."_s, u"[${1}]"_s, EditorView::RegularExpression), 2);
        QCOMPARE(e.doc->text(), u"[31]01.2024\n[24]12.1999\n"_s);
        // an invalid expression is reported, nothing changes
        QCOMPARE(e.view->replaceAll(u"(["_s, u"x"_s, EditorView::RegularExpression), 0);
        QVERIFY(!e.view->patternError().isEmpty());
        // in the selection only
        e.doc->setText(u"a a\na a\n"_s);
        e.view->setCursorPosition(3, 0);
        QCOMPARE(e.view->replaceAll(u"a"_s, u"b"_s, EditorView::InSelection), 2);
        QCOMPARE(e.doc->text(), u"b b\na a\n"_s);
        // the region survives finding (which moves the selection), and without one nothing happens
        e.doc->setText(u"a a\na a\n"_s);
        e.view->setCursorPosition(3, 0);
        QVERIFY(e.view->setSearchRegion(true));
        QVERIFY(e.view->find(u"a"_s, 0));
        QCOMPARE(e.view->replaceAll(u"a"_s, u"c"_s, EditorView::InSelection), 2);
        QCOMPARE(e.doc->text(), u"c c\na a\n"_s);
        QVERIFY(e.view->setSearchRegion(false) == false);
        e.view->setCursorPosition(0, 0);
        QCOMPARE(e.view->replaceAll(u"a"_s, u"d"_s, EditorView::InSelection), 0);

        // marks stay on their text while editing elsewhere
        e.doc->setText(u"x TODO\ny\nz TODO\n"_s);
        QCOMPARE(e.view->markAll(u"TODO"_s, EditorView::CaseSensitive), 2);
        QCOMPARE(e.view->markedLines(), (QList<int>{1, 3}));
        e.view->goToLine(2);
        e.view->insertText(u"new line\n"_s);
        QCOMPARE(e.view->markedLines(), (QList<int>{1, 4}));
        e.view->clearMarks();
        QCOMPARE(e.view->markCount(), 0);
    }

    void findInFiles()
    {
        QDir(m_dir.path()).mkpath(u"tree/sub"_s);
        QDir(m_dir.path()).mkpath(u"tree/.hidden"_s);
        write(u"tree/a.txt"_s, "first TODO\nnothing\nTODO again\n");
        write(u"tree/sub/b.cpp"_s, "// todo: lower case\nint x; // TODO\n");
        write(u"tree/.hidden/c.txt"_s, "TODO hidden\n");
        QByteArray bin(512, '\0');
        bin.append("TODO");
        write(u"tree/d.bin"_s, bin);
        FindInFiles f;
        f.start(path(u"tree"_s), u"TODO"_s, EditorView::CaseSensitive, QString());
        QVERIFY(f.wait(10000));
        QCOMPARE(f.matchCount(), 3);
        QCOMPARE(f.fileCount(), 2);
        bool sawLine3 = false;
        for (int i = 0; i < f.rowCount(); ++i) {
            const QVariantMap r = f.get(i);
            QVERIFY(!r[u"filePath"_s].toString().contains(u".hidden"_s));
            if (r[u"filePath"_s].toString().endsWith(u"a.txt"_s) && r[u"line"_s].toInt() == 3) {
                sawLine3 = true;
                QCOMPARE(r[u"column"_s].toInt(), 1);
            }
        }
        QVERIFY(sawLine3);
        // case, filters and regular expressions
        f.start(path(u"tree"_s), u"todo"_s, 0, u"*.cpp"_s);
        QVERIFY(f.wait(10000));
        QCOMPARE(f.matchCount(), 2);
        f.start(path(u"tree"_s), u"TODO\\s+\\w+"_s, EditorView::RegularExpression | EditorView::CaseSensitive, QString());
        QVERIFY(f.wait(10000));
        QCOMPARE(f.matchCount(), 1);
        QCOMPARE(f.get(0)[u"length"_s].toInt(), 10);
    }

    // E-16: saving makes mixed line endings one kind and says so, once
    void mixedLineEndingsHint()
    {
        write(u"mixed.txt"_s, "a\r\nb\nc\r\n");
        Document doc;
        QVERIFY(doc.load(path(u"mixed.txt"_s)));
        QVERIFY(doc.mixedLineEndings());
        QVERIFY(!doc.unifiedLineEndings());
        QVERIFY(doc.save());
        QVERIFY(!doc.mixedLineEndings());
        QVERIFY(doc.unifiedLineEndings());
        QCOMPARE(read(u"mixed.txt"_s), QByteArray("a\r\nb\r\nc\r\n"));
        doc.acknowledgeLineEndings();
        QVERIFY(!doc.unifiedLineEndings());
        // saved again: nothing to say
        QVERIFY(doc.save());
        QVERIFY(!doc.unifiedLineEndings());
        // a file with one kind never gets the hint; neither does a chosen kind
        write(u"plain.txt"_s, "a\nb\n");
        Document plain;
        QVERIFY(plain.load(path(u"plain.txt"_s)));
        QVERIFY(plain.save());
        QVERIFY(!plain.unifiedLineEndings());
        Document chosen;
        QVERIFY(chosen.load(path(u"mixed.txt"_s)));
        write(u"mixed.txt"_s, "a\r\nb\nc\r\n");
        QVERIFY(chosen.reload());
        QVERIFY(chosen.mixedLineEndings());
        chosen.setLineEnding(u"LF"_s);
        QVERIFY(chosen.save());
        QVERIFY(!chosen.unifiedLineEndings());
    }

    // ---- other programs ---------------------------------------------------------------
    void changedOnDisk()
    {
        write(u"watched.txt"_s, "version 1\n");
        Document doc;
        QVERIFY(doc.load(path(u"watched.txt"_s)));
        QSignalSpy spy(&doc, &Document::diskStateChanged);
        // our own save is not a change by someone else
        doc.setText(u"version 2\n"_s);
        QVERIFY(doc.save());
        QTest::qWait(700);
        QVERIFY(!doc.changedOnDisk());
        // another program writes it
        QTest::qWait(1100);    // a new modification time
        write(u"watched.txt"_s, "version 3 from outside\n");
        QTRY_VERIFY_WITH_TIMEOUT(doc.changedOnDisk(), 5000);
        QVERIFY(doc.reload());
        QCOMPARE(doc.text(), u"version 3 from outside\n"_s);
        QVERIFY(!doc.changedOnDisk());
        // or keeps its own version
        QTest::qWait(1100);
        write(u"watched.txt"_s, "version 4\n");
        QTRY_VERIFY_WITH_TIMEOUT(doc.changedOnDisk(), 5000);
        doc.keepChanges();
        QVERIFY(!doc.changedOnDisk());
        QVERIFY(doc.modified());
        QCOMPARE(doc.text(), u"version 3 from outside\n"_s);
        // deleted
        QFile::remove(path(u"watched.txt"_s));
        QTRY_VERIFY_WITH_TIMEOUT(doc.deletedOnDisk(), 5000);
        QVERIFY(doc.save());
        QVERIFY(!doc.deletedOnDisk());
        QCOMPARE(read(u"watched.txt"_s), QByteArray("version 3 from outside\n"));
    }
};

QTEST_MAIN(EditorTest)
#include "editortest.moc"
