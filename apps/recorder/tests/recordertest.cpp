/*
    The recorder's logic without a window: levels and peaks, markers and
    waveforms after trimming and cutting, the settings' limits, texts.
    Run it with private XDG folders (recorder.sh test does): it writes a
    settings file.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "editor.h"
#include "library.h"
#include "meter.h"

#include <QTest>

class RecorderTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void peaks()
    {
        QList<qint16> silence(800, 0);
        qreal db = 0;
        QCOMPARE(Meter::peakOf(silence.constData(), silence.size(), &db), uchar(0));
        QCOMPARE(db, -90.0);
        QList<qint16> full(800, 32767);
        QCOMPARE(Meter::peakOf(full.constData(), full.size(), &db), uchar(255));
        QVERIFY(db > -0.01);
        QList<qint16> half(800, -16384);
        Meter::peakOf(half.constData(), half.size(), &db);
        QVERIFY(qAbs(db + 6.02) < 0.05);
    }

    void markersAfterTrim()
    {
        const QList<qint64> m{500, 1500, 4000, 9000};
        QCOMPARE(Editor::trimMarkers(m, 1000, 5000), (QList<qint64>{500, 3000}));
        QCOMPARE(Editor::cutMarkers(m, 1000, 5000), (QList<qint64>{500, 5000}));
    }

    void peaksAfterTrim()
    {
        QByteArray p;
        for (int i = 0; i < 100; ++i) p.append(char(i));
        // 50 ms each: 1 s … 2 s are peaks 20 … 39
        const QByteArray t = Editor::trimPeaks(p, 1000, 2000);
        QCOMPARE(t.size(), 20);
        QCOMPARE(int(uchar(t.at(0))), 20);
        const QByteArray c = Editor::cutPeaks(p, 1000, 2000);
        QCOMPARE(c.size(), 80);
        QCOMPARE(int(uchar(c.at(20))), 40);
    }

    void encoders()
    {
        QCOMPARE(Editor::encoderArgs(QStringLiteral("ogg")).value(1), QStringLiteral("libopus"));
        QCOMPARE(Editor::encoderArgs(QStringLiteral("FLAC")).value(1), QStringLiteral("flac"));
        QCOMPARE(Editor::encoderArgs(QStringLiteral("wav")).value(1), QStringLiteral("pcm_s16le"));
        QCOMPARE(Editor::encoderArgs(QStringLiteral("mp3")).value(1), QStringLiteral("libmp3lame"));
        QVERIFY(Editor::encoderArgs(QStringLiteral("txt")).isEmpty());
    }

    void config()
    {
        Config c;
        c.setFormat(QStringLiteral("nonsense"));
        QCOMPARE(c.format(), QStringLiteral("opus"));
        QCOMPARE(Config::extension(QStringLiteral("opus")), QStringLiteral("ogg"));
        QCOMPARE(Config::extension(QStringLiteral("wav")), QStringLiteral("wav"));
        c.setQuality(9);
        QCOMPARE(c.quality(), 3);
        QCOMPARE(c.bitRate(QStringLiteral("opus"), 1), 48000);
        QCOMPARE(c.bitRate(QStringLiteral("flac"), 3), 0);
        c.setPlaybackRate(5);
        QCOMPARE(c.playbackRate(), 2.0);
        c.setPlaybackRate(0.1);
        QCOMPARE(c.playbackRate(), 0.5);
        QVERIFY(c.folder().endsWith(QStringLiteral("/Recordings")));
    }

    void texts()
    {
        Library l;
        QCOMPARE(l.durationText(-1), QStringLiteral("–"));
        QCOMPARE(l.durationText(65000), QStringLiteral("1:05"));
        QCOMPARE(l.durationText(3723000), QStringLiteral("1:02:03"));
    }
};

QTEST_GUILESS_MAIN(RecorderTest)
#include "recordertest.moc"
