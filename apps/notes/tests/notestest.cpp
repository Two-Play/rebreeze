/*
    The notes' logic without windows: the Markdown of a note and back
    (formats, lists, check lists, links, pictures, escaping, empty
    lines), the front matter, the store (create, edit, colour, place and
    size across a restart, search, delete, restore, 30 days, changes from
    other programs) and the imports (Markdown files, KNotes' notes).

    Runs in a temporary folder with a private data folder
   : never on the user's notes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "markdown.h"
#include "notestore.h"

#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QTextList>

using namespace Qt::StringLiterals;

class NotesTest : public QObject
{
    Q_OBJECT

private:
    QTemporaryDir m_tmp;
    QString m_dir;

    static QString roundTrip(const QString &md)
    {
        QTextDocument doc;
        Markdown::toDocument(&doc, md);
        return Markdown::fromDocument(&doc);
    }
    static void write(const QString &path, const QString &text)
    {
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
        f.write(text.toUtf8());
    }
    static QString read(const QString &path)
    {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly)) return {};
        return QString::fromUtf8(f.readAll());
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_tmp.isValid());
        // a home and data folder of its own: never the user's notes, never
        // the user's KNotes
        qputenv("HOME", (m_tmp.path() + u"/home"_s).toUtf8());
        qputenv("XDG_DATA_HOME", (m_tmp.path() + u"/data"_s).toUtf8());
        qputenv("XDG_CONFIG_HOME", (m_tmp.path() + u"/config"_s).toUtf8());
        QDir().mkpath(m_tmp.path() + u"/home"_s);
        QVERIFY(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation).startsWith(m_tmp.path()));
        m_dir = m_tmp.path() + u"/notes"_s;
    }

    // ---- Markdown ----------------------------------------------------------------------------

    void markdownRoundTrip_data()
    {
        QTest::addColumn<QString>("md");
        QTest::newRow("plain") << u"Shopping\n\nmilk and bread\n"_s;
        QTest::newRow("formats") << u"Some **bold**, *italic*, <u>underlined</u> and ~~struck~~ text\n"_s;
        QTest::newRow("nested formats") << u"**bold *and italic***\n"_s;
        QTest::newRow("check list") << u"Todo\n\n- [ ] milk\n- [x] **bread**\n- [ ] eggs\n"_s;
        QTest::newRow("bullets") << u"- one\n- two\n  - nested\n- three\n"_s;
        QTest::newRow("numbers") << u"1. first\n2. second\n"_s;
        QTest::newRow("link") << u"See [the site](https://example.org/a_b) now\n"_s;
        QTest::newRow("picture") << u"Look:\n\n![picture](images/note-1-abc.png)\n"_s;
        QTest::newRow("escaped") << u"5 \\* 3 \\[not a link\\] \\<b> snake_case # no heading\n"_s;
        QTest::newRow("empty lines") << u"a\n\n&nbsp;\n\n&nbsp;\n\nb\n"_s;
        QTest::newRow("heading") << u"# Title\n\ntext\n"_s;
        QTest::newRow("hard break") << u"line one\n\nline two\n"_s;
        QTest::newRow("unicode") << u"Grüße 😀 — ok\n"_s;
    }
    void markdownRoundTrip()
    {
        QFETCH(QString, md);
        QCOMPARE(roundTrip(md), md);
        // and stable
        QCOMPARE(roundTrip(roundTrip(md)), md);
    }

    void documentToMarkdown()
    {
        // built as the editor builds it
        QTextDocument doc;
        QTextCursor c(&doc);
        c.insertText(u"Title"_s);
        c.insertBlock();
        QTextCharFormat bold;
        bold.setFontWeight(QFont::Bold);
        c.insertText(u"bold"_s, bold);
        QTextCharFormat plain;
        c.insertText(u" and "_s, plain);
        QTextCharFormat under;
        under.setFontUnderline(true);
        c.insertText(u"under"_s, under);
        c.insertText(u" "_s, plain);
        QTextCharFormat strike;
        strike.setFontStrikeOut(true);
        strike.setFontWeight(QFont::Bold);
        c.insertText(u"both"_s, strike);
        c.insertBlock();
        QTextListFormat lf;
        lf.setStyle(QTextListFormat::ListDisc);
        c.createList(lf);
        QTextBlockFormat bf = c.blockFormat();
        bf.setMarker(QTextBlockFormat::MarkerType::Unchecked);
        c.setBlockFormat(bf);
        c.insertText(u"todo"_s, plain);
        c.insertBlock();
        bf = c.blockFormat();
        bf.setMarker(QTextBlockFormat::MarkerType::Checked);
        c.setBlockFormat(bf);
        c.insertText(u"done"_s);
        QCOMPARE(Markdown::fromDocument(&doc), u"Title\n\n**bold** and <u>under</u> **~~both~~**\n\n- [ ] todo\n- [x] done\n"_s);
    }

    void whitespaceOutsideMarks()
    {
        QTextDocument doc;
        QTextCursor c(&doc);
        QTextCharFormat bold;
        bold.setFontWeight(QFont::Bold);
        c.insertText(u"a"_s);
        c.insertText(u" bold "_s, bold);
        c.insertText(u"b"_s, QTextCharFormat());
        const QString md = Markdown::fromDocument(&doc);
        QCOMPARE(md, u"a **bold** b\n"_s);
        QCOMPARE(roundTrip(md), md);
    }

    void emptyListItems()
    {
        QTextDocument doc;
        Markdown::toDocument(&doc, u"- [ ] &nbsp;\n- [ ] b\n"_s);
        QCOMPARE(doc.begin().text(), QString());
        QCOMPARE(doc.begin().blockFormat().marker(), QTextBlockFormat::MarkerType::Unchecked);
        QCOMPARE(Markdown::fromDocument(&doc), u"- [ ] &nbsp;\n- [ ] b\n"_s);
    }

    void noColoursFromText()
    {
        QTextDocument doc;
        Markdown::toDocument(&doc, u"[a link](https://example.org)\n"_s);
        for (auto it = doc.begin().begin(); !it.atEnd(); ++it) QVERIFY(!it.fragment().charFormat().hasProperty(QTextFormat::ForegroundBrush));
        QCOMPARE(doc.begin().blockFormat().bottomMargin(), 0.0);
    }

    void overview()
    {
        const QString md = u"**Shopping** list\n\n- [ ] milk\n- [x] bread\n\nend\n"_s;
        QCOMPARE(Markdown::titleOf(md), u"Shopping list"_s);
        QCOMPARE(Markdown::plainText(md), u"☐ milk\n☑ bread\nend"_s);
        QCOMPARE(Markdown::progress(md), u"1/2"_s);
        QCOMPARE(Markdown::progress(u"no list"_s), QString());
        QCOMPARE(Markdown::images(u"a ![picture](images/x.png) b ![x](<y z.png>)"_s), QStringList({u"images/x.png"_s, u"y z.png"_s}));
    }

    void frontMatter()
    {
        const QString text = u"---\ncolor: blue\nx: 10\ntags: [a, b]\ntitle: \"Quoted\"\n---\nBody\n"_s;
        Markdown::File f = Markdown::parse(text);
        QVERIFY(f.hasFrontMatter);
        QCOMPARE(f.value(u"color"_s), u"blue"_s);
        QCOMPARE(f.value(u"title"_s), u"Quoted"_s);
        QCOMPARE(f.body, u"Body\n"_s);
        // others' keys stay, in their order
        QCOMPARE(Markdown::write(f), text);
        f.setValue(u"color"_s, u"green"_s);
        QVERIFY(Markdown::write(f).contains(u"color: green\nx: 10\ntags: [a, b]"_s));
        // no front matter
        const Markdown::File g = Markdown::parse(u"Just text\n---\nmore"_s);
        QVERIFY(!g.hasFrontMatter);
        QCOMPARE(g.body, u"Just text\n---\nmore"_s);
        // Windows line ends
        QCOMPARE(Markdown::parse(u"---\r\ncolor: pink\r\n---\r\nHi\r\n"_s).value(u"color"_s), u"pink"_s);
    }

    // ---- the store ---------------------------------------------------------------------------

    void createEditRestart()
    {
        QString id;
        {
            NoteStore store(m_dir);
            QCOMPARE(store.rowCount(), 0);
            id = store.create(u"blue"_s);
            QVERIFY(QFile::exists(m_dir + u'/' + id + u".md"_s));
            store.setMarkdown(id, u"Groceries\n\n- [ ] milk\n"_s);
            store.setColor(id, u"pink"_s);
            store.setPosition(id, 120, 80);
            store.setSize(id, 300, 260);
            store.setAbove(id, true);
            store.setPinned(id, true);
            QCOMPARE(store.get(id).value(u"noteTitle"_s).toString(), u"Groceries"_s);
            // autosave: written a moment later
            QSignalSpy wait(&store, &NoteStore::countsChanged);
            QTest::qWait(700);
        }
        const QString file = read(m_dir + u'/' + id + u".md"_s);
        QVERIFY2(file.startsWith(u"---\ncolor: pink\nx: 120\ny: 80\nwidth: 300\nheight: 260\nopen: true\n"_s), qPrintable(file));
        QVERIFY(file.contains(u"on-top: true\n"_s));
        QVERIFY(file.contains(u"pinned: true\n"_s));
        QVERIFY(file.contains(u"created: 20"_s) && file.contains(u"modified: 20"_s));
        QVERIFY(file.endsWith(u"---\nGroceries\n\n- [ ] milk\n"_s));
        // a restart: everything is back
        NoteStore again(m_dir);
        QCOMPARE(again.rowCount(), 1);
        const QVariantMap n = again.get(id);
        QCOMPARE(n.value(u"noteColor"_s).toString(), u"pink"_s);
        QCOMPARE(n.value(u"noteX"_s).toInt(), 120);
        QCOMPARE(n.value(u"noteY"_s).toInt(), 80);
        QCOMPARE(n.value(u"noteWidth"_s).toInt(), 300);
        QCOMPARE(n.value(u"noteHeight"_s).toInt(), 260);
        QCOMPARE(n.value(u"above"_s).toBool(), true);
        QCOMPARE(n.value(u"pinned"_s).toBool(), true);
        QCOMPARE(n.value(u"open"_s).toBool(), true);
        QCOMPARE(n.value(u"progress"_s).toString(), u"0/1"_s);
        again.purge(id);
    }

    void searchAndFilter()
    {
        NoteStore store(m_dir);
        const QString a = store.create(u"yellow"_s, u"Holiday packing\n\n- [ ] passport\n"_s);
        const QString b = store.create(u"green"_s, u"Garden\n\nwater the tomatoes\n"_s);
        const QString c = store.create(u"green"_s, u"Recipe\n\ntomato soup\n"_s);
        store.setArchived(c, true);
        NoteFilter f;
        f.setStore(&store);
        QCOMPARE(f.count(), 2);
        f.setSearch(u"TOMATO"_s);
        QCOMPARE(f.ids(), QStringList({b}));
        f.setSearch(u"passport holiday"_s);
        QCOMPARE(f.ids(), QStringList({a}));
        f.setSearch(QString());
        f.setColor(u"green"_s);
        QCOMPARE(f.ids(), QStringList({b}));
        f.setMode(u"archive"_s);
        QCOMPARE(f.ids(), QStringList({c}));
        f.setColor(QString());
        // pinned first, then the newest
        f.setMode(u"notes"_s);
        store.setPinned(a, true);
        QCOMPARE(f.idAt(0), a);
        // the desktop: the open ones
        NoteFilter desk;
        desk.setStore(&store);
        desk.setMode(u"desktop"_s);
        QCOMPARE(desk.count(), 2);
        store.hideAll();
        QCOMPARE(desk.count(), 0);
        QCOMPARE(store.openCount(), 0);
        store.showAll();
        QCOMPARE(desk.count(), 2);  // not the archived one
        for (const QString &id : {a, b, c}) store.purge(id);
    }

    void deleteAndRestore()
    {
        NoteStore store(m_dir);
        const QString id = store.create(u"yellow"_s, u"To delete\n"_s);
        NoteFilter trash;
        trash.setStore(&store);
        trash.setMode(u"trash"_s);
        store.remove(id);
        QVERIFY(!QFile::exists(m_dir + u'/' + id + u".md"_s));
        QVERIFY(QFile::exists(m_dir + u"/.trash/"_s + id + u".md"_s));
        QVERIFY(read(m_dir + u"/.trash/"_s + id + u".md"_s).contains(u"deleted: 20"_s));
        QCOMPARE(trash.ids(), QStringList({id}));
        QCOMPARE(store.daysLeft(id), 30);
        QCOMPARE(store.get(id).value(u"open"_s).toBool(), false);
        // still there after a restart
        {
            NoteStore again(m_dir);
            QVERIFY(again.get(id).value(u"deleted"_s).toLongLong() > 0);
        }
        store.restore(id);
        QVERIFY(QFile::exists(m_dir + u'/' + id + u".md"_s));
        QVERIFY(!QFile::exists(m_dir + u"/.trash/"_s + id + u".md"_s));
        QVERIFY(!read(m_dir + u'/' + id + u".md"_s).contains(u"deleted:"_s));
        QCOMPARE(trash.count(), 0);
        QCOMPARE(store.get(id).value(u"open"_s).toBool(), true);
        store.purge(id);
        QVERIFY(!QFile::exists(m_dir + u'/' + id + u".md"_s));
    }

    void oldDeletedNotesGo()
    {
        QDir().mkpath(m_dir + u"/.trash"_s);
        QDir().mkpath(m_dir + u"/images"_s);
        QImage(4, 4, QImage::Format_RGB32).save(m_dir + u"/images/old-1.png"_s);
        const QString old = QDateTime::currentDateTime().addDays(-31).toString(Qt::ISODate);
        const QString recent = QDateTime::currentDateTime().addDays(-29).toString(Qt::ISODate);
        write(m_dir + u"/.trash/old.md"_s, u"---\ncolor: grey\ndeleted: "_s + old + u"\n---\nOld\n\n![picture](images/old-1.png)\n"_s);
        write(m_dir + u"/.trash/recent.md"_s, u"---\ncolor: grey\ndeleted: "_s + recent + u"\n---\nRecent\n"_s);
        NoteStore store(m_dir);
        QVERIFY(!store.exists(u"old"_s));
        QVERIFY(!QFile::exists(m_dir + u"/.trash/old.md"_s));
        QVERIFY(!QFile::exists(m_dir + u"/images/old-1.png"_s));
        QVERIFY(store.exists(u"recent"_s));
        QCOMPARE(store.daysLeft(u"recent"_s), 1);
        store.purge(u"recent"_s);
    }

    void outsideEdits()
    {
        NoteStore store(m_dir);
        const QString id = store.create(u"yellow"_s, u"Before\n"_s);
        store.flush();
        QSignalSpy replaced(&store, &NoteStore::bodyReplaced);
        QSignalSpy added(&store, &NoteStore::added);
        const QString path = m_dir + u'/' + id + u".md"_s;
        // another editor changes the text and the colour
        QString text = read(path);
        text.replace(u"color: yellow"_s, u"color: teal"_s).replace(u"Before"_s, u"After, from elsewhere"_s);
        QTest::qWait(1100);  // a new modification time
        write(path, text);
        QTRY_COMPARE_WITH_TIMEOUT(replaced.count(), 1, 5000);
        QCOMPARE(replaced.first().first().toString(), id);
        QCOMPARE(store.markdown(id), u"After, from elsewhere\n"_s);
        QCOMPARE(store.get(id).value(u"noteColor"_s).toString(), u"teal"_s);
        // a sync folder brings a new note without front matter
        write(m_dir + u"/from-phone.md"_s, u"From the phone\n\n- [x] done\n"_s);
        QTRY_COMPARE_WITH_TIMEOUT(added.count(), 1, 5000);
        QVERIFY(store.exists(u"from-phone"_s));
        QCOMPARE(store.get(u"from-phone"_s).value(u"open"_s).toBool(), true);
        QCOMPARE(store.title(u"from-phone"_s), u"From the phone"_s);
        // and removes one
        QFile::remove(m_dir + u"/from-phone.md"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!store.exists(u"from-phone"_s), 5000);
        // own writes are no outside change
        replaced.clear();
        store.setMarkdown(id, u"Mine\n"_s);
        store.flush();
        QTest::qWait(600);
        QCOMPARE(replaced.count(), 0);
        store.purge(id);
    }

    void exportImport()
    {
        NoteStore store(m_dir);
        const QString id = store.create(u"purple"_s);
        QImage img(20, 10, QImage::Format_RGB32);
        img.fill(Qt::red);
        const QString name = store.saveImage(id, img);
        QVERIFY(name.startsWith(u"images/"_s + id));
        store.setMarkdown(id, u"Trip\n\n![picture](" + name + u")\n\n- [ ] tickets\n"_s);
        const QString out = m_tmp.path() + u"/export/Trip.md"_s;
        QDir().mkpath(m_tmp.path() + u"/export"_s);
        QVERIFY(store.exportNote(id, QUrl::fromLocalFile(out)));
        const QString exported = read(out);
        QVERIFY2(exported.contains(u"color: purple"_s), qPrintable(exported));
        QVERIFY(exported.contains(u"![picture](Trip-images/"_s));
        QVERIFY(QFile::exists(m_tmp.path() + u"/export/Trip-images/"_s + QFileInfo(name).fileName()));
        // and back as a new note, with its own copy of the picture
        const QString back = store.importFile(QUrl::fromLocalFile(out));
        QVERIFY(!back.isEmpty() && back != id);
        QCOMPARE(store.get(back).value(u"noteColor"_s).toString(), u"purple"_s);
        const QString md = store.markdown(back);
        QVERIFY2(md.contains(u"![picture](images/"_s + back), qPrintable(md));
        QVERIFY(md.contains(u"- [ ] tickets"_s));
        QCOMPARE(Markdown::images(md).size(), 1);
        QVERIFY(QFile::exists(store.imagePath(Markdown::images(md).first())));
        // a text file
        write(m_tmp.path() + u"/export/plain.txt"_s, u"Call *Anna*\nat 5"_s);
        const QString txt = store.importFile(QUrl::fromLocalFile(m_tmp.path() + u"/export/plain.txt"_s));
        QCOMPARE(store.markdown(txt), u"Call \\*Anna\\*\n\nat 5\n"_s);
        for (const QString &n : {id, back, txt}) store.purge(n);
    }

    void knotesImport()
    {
        // KNotes' notes in Akonadi's mail folder, as a test copy
        const QString data = qEnvironmentVariable("XDG_DATA_HOME");
        const QString mails = data + u"/notes/abc123/cur"_s;
        QDir().mkpath(mails);
        write(mails + u"/1.mail"_s,
              u"Subject: =?utf-8?q?Gr=C3=BC=C3=9Fe?=\nContent-Type: text/plain; charset=\"utf-8\"\nContent-Transfer-Encoding: quoted-printable\n\nHallo =\nWelt\nzweite Zeile\n"_s);
        write(mails + u"/2.mail"_s,
              u"Subject: Rich\nContent-Type: text/html; charset=utf-8\n\n<html><body><p><b>Bold</b> text</p></body></html>\n"_s);
        NoteStore store(m_dir);
        QVERIFY(store.knotesAvailable());
        QCOMPARE(store.importKNotes(), 2);
        // not twice
        QCOMPARE(store.importKNotes(), 0);
        QStringList titles;
        for (int r = 0; r < store.rowCount(); ++r) titles << store.data(store.index(r), NoteStore::TitleRole).toString();
        titles.sort();
        QCOMPARE(titles, QStringList({u"Grüße"_s, u"Rich"_s}));
        for (int r = 0; r < store.rowCount(); ++r) {
            const QString md = store.data(store.index(r), NoteStore::MarkdownRole).toString();
            if (md.startsWith(u"Grüße"_s)) QCOMPARE(md, u"Grüße\n\nHallo Welt\n\nzweite Zeile\n"_s);
            else QCOMPARE(md, u"Rich\n\n**Bold** text\n"_s);
            // they wait in the overview, not on the desktop
            QVERIFY(!store.data(store.index(r), NoteStore::OpenRole).toBool());
        }
        QDir(data + u"/notes"_s).removeRecursively();
        while (store.rowCount() > 0) store.purge(store.data(store.index(0), NoteStore::IdRole).toString());
    }
};

QTEST_MAIN(NotesTest)
#include "notestest.moc"
