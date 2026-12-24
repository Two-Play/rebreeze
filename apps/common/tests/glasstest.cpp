/*
    The Mica logic of ReBreeze.Ui without a compositor: which wallpaper
    Glass reads from Plasma's configuration, what it does with the window
    positions the KWin script reports, and the shared switch. The way from
    KWin to the window is tested in apps/files/tests.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"

#include <QApplication>
#include <QDir>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
QString root;

void write(const QString &path, const QByteArray &data)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
    f.write(data);
}

QByteArray desktop(int id, int screen, const char *activity, const QString &image,
                   const char *plugin = "org.kde.plasma.folder", const char *wallpaperPlugin = "org.kde.image")
{
    const QString c = u"[Containments][%1]"_s.arg(id);
    return u"%1\nactivityId=%2\nlastScreen=%3\nplugin=%4\nwallpaperplugin=%5\n\n"
           "%1[Wallpaper][org.kde.image][General]\nImage=%6\n\n"_s
        .arg(c, QLatin1String(activity)).arg(screen).arg(QLatin1String(plugin), QLatin1String(wallpaperPlugin), image)
        .toUtf8();
}

QString appletsrc()
{
    return root + u"/config/plasma-org.kde.plasma.desktop-appletsrc"_s;
}

QUrl file(const QString &name)
{
    return QUrl::fromLocalFile(root + u'/' + name);
}
}

class GlassTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void wallpaperOfScreenAndActivity()
    {
        Glass *g = Glass::self();
        QCOMPARE(g->wallpaper(0, u"work"_s), file(u"a.png"_s));
        QCOMPARE(g->wallpaper(0, u"home"_s), file(u"b.png"_s));
        // an unknown activity: any desktop of that screen
        QVERIFY(!g->wallpaper(0, u"other"_s).isEmpty());
    }

    void largestPictureOfAPackage()
    {
        QCOMPARE(Glass::self()->wallpaper(1, u"work"_s), file(u"package/contents/images/3840x2160.png"_s));
    }

    void noPictureNoWallpaper()
    {
        // another wallpaper plugin, a missing file, a panel
        QVERIFY(Glass::self()->wallpaper(2, u"work"_s).isEmpty());
        QVERIFY(Glass::self()->wallpaper(3, u"work"_s).isEmpty());
        QVERIFY(Glass::self()->wallpaper(4, u"work"_s).isEmpty());
    }

    void placeGivesMica()
    {
        QWindow window;
        window.resize(800, 600);
        window.show();
        WindowGlass glass;
        glass.setWindow(&window);
        QVERIFY(!glass.mica());

        QSignalSpy moved(&glass, &WindowGlass::placeChanged);
        // x y width height screen ox oy owidth oheight activity
        Glass::self()->place(u"2020 140 800 600 1 1920 0 2560 1440 work"_s);
        QCOMPARE(moved.count(), 1);
        QVERIFY(glass.mica());
        QCOMPARE(glass.offset(), QPoint(100, 140));
        QCOMPARE(glass.screenSize(), QSize(2560, 1440));
        QCOMPARE(glass.wallpaper(), file(u"package/contents/images/3840x2160.png"_s));

        // onto a screen without a picture: KWin's blur again
        Glass::self()->place(u"0 0 800 600 2 0 0 1920 1080 work"_s);
        QVERIFY(!glass.mica());
    }

    void windowsMatchedBySize()
    {
        QWindow big, small;
        big.resize(1000, 700);
        small.resize(400, 300);
        big.show();
        small.show();
        WindowGlass bigGlass, smallGlass;
        bigGlass.setWindow(&big);
        smallGlass.setWindow(&small);
        Glass::self()->place(u"50 60 400 300 0 0 0 1920 1080 work\n500 200 1000 700 0 0 0 1920 1080 work"_s);
        QCOMPARE(smallGlass.offset(), QPoint(50, 60));
        QCOMPARE(bigGlass.offset(), QPoint(500, 200));
    }

    void brokenLinesIgnored()
    {
        QWindow window;
        window.resize(800, 600);
        window.show();
        WindowGlass glass;
        glass.setWindow(&window);
        Glass::self()->place(u""_s);
        Glass::self()->place(u"1 2 3"_s);
        QVERIFY(!glass.mica());
    }

    void switchTurnsMicaOff()
    {
        QWindow window;
        window.resize(800, 600);
        window.show();
        WindowGlass glass;
        glass.setWindow(&window);
        Glass::self()->place(u"10 10 800 600 0 0 0 1920 1080 work"_s);
        QVERIFY(glass.mica());
        Glass::self()->setEnabled(false);
        QVERIFY(!glass.mica());
        Glass::self()->setEnabled(true);
        QVERIFY(glass.mica());
        glass.setEnabled(false);
        QVERIFY(!glass.mica());
    }

    // last: changes the configuration the others read
    void blurStrengthIsKeptInRange()
    {
        Glass *glass = Glass::self();
        QCOMPARE(glass->blurStrength(), 67);
        QSignalSpy changed(glass, &Glass::changed);
        glass->setBlurStrength(250);
        QCOMPARE(glass->blurStrength(), 100);
        glass->setBlurStrength(-3);
        QCOMPARE(glass->blurStrength(), 0);
        glass->setBlurStrength(0);
        QCOMPARE(changed.count(), 2);
        glass->setBlurStrength(67);
    }

    void newWallpaperIsFollowed()
    {
        QWindow window;
        window.resize(800, 600);
        window.show();
        WindowGlass glass;
        glass.setWindow(&window);
        Glass::self()->place(u"10 10 800 600 0 0 0 1920 1080 work"_s);
        QCOMPARE(glass.wallpaper(), file(u"a.png"_s));
        // twice: Plasma replaces the file, the watch must survive that
        for (const QString &name : {u"b.png"_s, u"a.png"_s}) {
            const QString tmp = appletsrc() + u".new"_s;
            write(tmp, desktop(1, 0, "work", file(name).toString()));
            QVERIFY(QFile::remove(appletsrc()));
            QVERIFY(QFile::rename(tmp, appletsrc()));
            QTRY_COMPARE(glass.wallpaper(), file(name));
        }
    }
};

int runAsyncTests(int argc, char **argv); // asynctest.cpp

int main(int argc, char **argv)
{
    QTemporaryDir dir;
    root = dir.path();
    // nothing of the real session: own configuration, no bus, no screen
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(root + u"/config"_s));
    qputenv("DBUS_SESSION_BUS_ADDRESS", "unix:path=/nonexistent");
    qputenv("QT_QPA_PLATFORM", "offscreen");

    for (const char *name : {"a.png", "b.png", "package/contents/images/800x600.png",
                             "package/contents/images/3840x2160.png"}) {
        write(root + u'/' + QLatin1String(name), "x");
    }
    write(appletsrc(),
          desktop(1, 0, "work", file(u"a.png"_s).toString())
          + desktop(2, 0, "home", root + u"/b.png"_s)
          + desktop(3, 1, "work", root + u"/package"_s)
          + desktop(4, 2, "work", root + u"/a.png"_s, "org.kde.plasma.folder", "org.kde.color")
          + desktop(5, 3, "work", root + u"/missing.png"_s)
          + desktop(6, 4, "work", root + u"/a.png"_s, "org.kde.panel"));

    QApplication app(argc, argv);
    GlassTest test;
    const int glassFailed = QTest::qExec(&test, argc, argv);
    return glassFailed + runAsyncTests(argc, argv);
}

#include "glasstest.moc"
