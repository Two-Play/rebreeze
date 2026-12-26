/*
    The terminal emulation without a window: what common escape sequences
    do to the screen.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "emulator.h"

#include <QSignalSpy>
#include <QTest>

class EmulatorTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void text()
    {
        Emulator e(20, 5);
        e.feed("hello\r\nworld");
        QCOMPARE(e.screenText(), QStringLiteral("hello\nworld"));
        QCOMPARE(e.cursorX(), 5);
        QCOMPARE(e.cursorY(), 1);
    }
    void utf8()
    {
        Emulator e(20, 3);
        // split in the middle of a character
        e.feed("Gr\xc3");
        e.feed("\xbc\xc3\x9f" "e");
        QCOMPARE(e.screenText(), QStringLiteral("Grüße"));
    }
    void wide()
    {
        Emulator e(10, 3);
        e.feed("a\xe4\xb8\xad" "b"); // a 中 b
        QCOMPARE(e.cursorX(), 4);
        QVERIFY(e.line(0).cells[1].attrs & Cell::Wide);
        QVERIFY(e.line(0).cells[2].attrs & Cell::WideTail);
        QCOMPARE(e.screenText(), QStringLiteral("a中b"));
    }
    void wrapAndScroll()
    {
        Emulator e(5, 2);
        e.feed("abcdefgh\r\nxy");
        QCOMPARE(e.scrollbackSize(), 1);
        QCOMPARE(e.line(0).text(), QStringLiteral("abcde"));
        QVERIFY(e.line(0).wrapped);
        QCOMPARE(e.screenText(), QStringLiteral("fgh\nxy"));
    }
    void cursorAndErase()
    {
        Emulator e(10, 3);
        e.feed("1234567890\x1b[1;4H\x1b[K");
        QCOMPARE(e.screenText(), QStringLiteral("123"));
        e.feed("\x1b[2J\x1b[3;2Hx");
        QCOMPARE(e.screenText(), QStringLiteral("\n\n x"));
        e.feed("\x1b[H\x1b[2@");
        QCOMPARE(e.cursorX(), 0);
    }
    void colours()
    {
        Emulator e(20, 2);
        e.feed("\x1b[1;31mr\x1b[38;5;200mx\x1b[38;2;1;2;3;48;5;4my\x1b[0mz");
        const Line &l = e.line(0);
        QCOMPARE(l.cells[0].fg, Cell::Indexed | 1);
        QVERIFY(l.cells[0].attrs & Cell::Bold);
        QCOMPARE(l.cells[1].fg, Cell::Indexed | 200);
        QCOMPARE(l.cells[2].fg, Cell::Rgb | 0x010203);
        QCOMPARE(l.cells[2].bg, Cell::Indexed | 4);
        QCOMPARE(l.cells[3].fg, Cell::Default);
        QCOMPARE(l.cells[3].attrs, quint16(0));
    }
    void scrollRegion()
    {
        Emulator e(5, 4);
        e.feed("a\r\nb\r\nc\r\nd\x1b[2;3r\x1b[3;1H\n");
        QCOMPARE(e.screenText(), QStringLiteral("a\nc\n\nd"));
        QCOMPARE(e.scrollbackSize(), 0); // a region does not fill the scrollback
    }
    void altScreen()
    {
        Emulator e(10, 3);
        e.feed("shell");
        e.feed("\x1b[?1049h\x1b[Hvim");
        QVERIFY(e.altScreen());
        QCOMPARE(e.screenText(), QStringLiteral("vim"));
        e.feed("\x1b[?1049l");
        QVERIFY(!e.altScreen());
        QCOMPARE(e.screenText(), QStringLiteral("shell"));
        QCOMPARE(e.cursorX(), 5);
    }
    void lineDrawing()
    {
        Emulator e(10, 2);
        e.feed("\x1b(0lqk\x1b(B");
        QCOMPARE(e.screenText(), QStringLiteral("┌─┐"));
    }
    void replies()
    {
        Emulator e(10, 5);
        QSignalSpy spy(&e, &Emulator::reply);
        e.feed("\x1b[3;4H\x1b[6n\x1b[c");
        QCOMPARE(spy.count(), 2);
        QCOMPARE(spy.at(0).at(0).toByteArray(), QByteArray("\x1b[3;4R"));
    }
    void titleAndFolder()
    {
        Emulator e(10, 2);
        e.feed("\x1b]0;my title\x07\x1b]7;file://host/tmp/x\x1b\\");
        QCOMPARE(e.title(), QStringLiteral("my title"));
        QCOMPARE(e.workingDirectory(), QStringLiteral("/tmp/x"));
    }
    void titleStripsControls()
    {
        // X-02: a program may not smuggle control or direction-changing characters into the title
        Emulator e(10, 2);
        e.feed("\x1b]0;a\x01" "b\x07");
        QCOMPARE(e.title(), QStringLiteral("ab"));
        e.feed("\x1b]2;x\x7f<b>y</b>\xc2\x85z\xe2\x80\xae" "end\xe2\x80\xac\xe2\x81\xa6" "q\x07");
        QCOMPARE(e.title(), QStringLiteral("x<b>y</b>zendq"));
        // long titles are cut
        e.feed("\x1b]0;" + QByteArray(1000, 'w') + "\x07");
        QCOMPARE(e.title().size(), 256);
    }
    void pasteNestedEndMarker()
    {
        // "ESC[20" + "ESC[201~" + "1~": removing the inner marker once would
        // leave a real end marker behind
        const QString evil = QStringLiteral("a\x1b[20\x1b[201~1~b\x1b[201~rm -rf x");
        QByteArray p = Emulator::pastePayload(evil, true);
        QVERIFY(p.startsWith("\x1b[200~"));
        QVERIFY(p.endsWith("\x1b[201~"));
        const QByteArray inner = p.mid(6, p.size() - 12);
        QVERIFY(!inner.contains('\x1b'));
        QVERIFY(!inner.contains("\x1b[201~"));
        // without the mode nothing raw goes through either
        p = Emulator::pastePayload(QStringLiteral("x\x1b[31m\x03y\tz\r\nw\x7f"), false);
        QCOMPARE(p, QByteArray("x[31my\tz\rw"));
    }
    void resizeKeepsText()
    {
        Emulator e(10, 4);
        e.feed("1\r\n2\r\n3\r\n4");
        e.resize(10, 2);
        QCOMPARE(e.screenText(), QStringLiteral("3\n4"));
        QCOMPARE(e.scrollbackSize(), 2);
        e.resize(10, 4);
        QCOMPARE(e.screenText(), QStringLiteral("1\n2\n3\n4"));
        QCOMPARE(e.cursorY(), 3);
    }
    void narrowKeepsScrollback()
    {
        // the scrollback is not cut when the window gets narrower
        Emulator e(10, 2);
        e.feed("abcdefghij\r\n2\r\n3");
        QCOMPARE(e.scrollbackSize(), 1);
        e.resize(4, 2);
        QCOMPARE(e.line(0).text().trimmed(), QStringLiteral("abcdefghij"));
        e.resize(10, 2);
        QCOMPARE(e.line(0).text().trimmed(), QStringLiteral("abcdefghij"));
    }
    void parserLimits()
    {
        Emulator e(10, 2);
        // overlong forms ("/" as two bytes, NUL as three), a surrogate, past Unicode
        e.feed("\xc0\xaf" "\xe0\x80\x80" "\xed\xa0\x80" "\xf4\x90\x80\x80" "ok");
        QCOMPARE(e.line(0).text().trimmed(), QStringLiteral("\ufffd\ufffd\ufffd\ufffdok"));
        // an endless parameter list and a huge repeat neither hang nor crash
        Emulator f(10, 2);
        f.feed("\x1b[" + QByteArray(100000, ';') + "m" + "x\x1b[60000b");
        QCOMPARE(f.line(f.lineCount() - 1).text().trimmed().right(1), QStringLiteral("x"));
        QVERIFY(f.scrollbackSize() <= 20);
    }
    void scrollbackLimit()
    {
        Emulator e(5, 2);
        e.setScrollbackLimit(3);
        for (int i = 0; i < 10; ++i) e.feed("x\r\n");
        QCOMPARE(e.scrollbackSize(), 3);
        QCOMPARE(e.dropped(), 6);
    }
};

QTEST_GUILESS_MAIN(EmulatorTest)
#include "emulatortest.moc"
