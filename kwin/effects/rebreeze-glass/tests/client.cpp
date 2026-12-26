/*
    The helper of tests/run.sh: the test windows, a screenshot of the nested
    compositor, and what is measured in it. Test content only.

      glass-test-client backdrop white|black|split|photo
            an opaque window that fills the screen
      glass-test-client backdrop anim <seconds>
            the same, moving; prints the frames per second it was shown
      glass-test-client glass dark|light
            a see-through window that asks for blur behind all of it, with
            text in the scheme's text colour, a patch of that colour and
            two markers in its corners (so that it is found again scaled)
      glass-test-client shot <file.png>
            a picture of the whole (nested) workspace from KWin
      glass-test-client probe <file.png> [x y width height]
            finds the glass window by its markers (inside the given part)
            and prints what is measured, as name=value lines

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glasscolor.h"

#include <KWindowEffects>

#include <QApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusUnixFileDescriptor>
#include <QElapsedTimer>
#include <QFile>
#include <QImage>
#include <QPainter>
#include <QRandomGenerator>
#include <QTextStream>
#include <QTimer>
#include <QWidget>

#include <cstdio>
#include <fcntl.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
const QColor kMarkerA(255, 0, 255); // top left
const QColor kMarkerB(0, 255, 0); // bottom right
const int kMarker = 48;
const QSize kGlassSize(640, 400);

// where things are in the glass window, as parts of its size
const QRectF kClear(0.25, 0.62, 0.5, 0.22); // nothing but glass
const QRectF kClearTop(0.25, 0.16, 0.5, 0.08);
const QRectF kClearBottom(0.62, 0.86, 0.22, 0.08); // beside the icon the overview lays over a window
const QRectF kInk(0.06, 0.44, 0.1, 0.14); // a patch in the text colour

QRect part(const QRect &window, const QRectF &rel)
{
    return QRect(window.x() + qRound(rel.x() * window.width()), window.y() + qRound(rel.y() * window.height()),
                 qRound(rel.width() * window.width()), qRound(rel.height() * window.height()));
}

class Backdrop : public QWidget
{
public:
    explicit Backdrop(const QString &kind, int seconds = 0)
        : m_kind(kind)
        , m_seconds(seconds)
    {
        setWindowTitle(u"glass-backdrop"_s);
        setWindowFlag(Qt::FramelessWindowHint);
        setAttribute(Qt::WA_OpaquePaintEvent);
        if (kind == u"anim"_s) {
            m_clock.start();
        }
    }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        const QRect r = rect();
        if (m_kind == u"white"_s) {
            p.fillRect(r, Qt::white);
        } else if (m_kind == u"black"_s) {
            p.fillRect(r, Qt::black);
        } else if (m_kind == u"split"_s) {
            // the upper half white, the lower one black: which way up?
            p.fillRect(r, Qt::black);
            p.fillRect(QRect(0, 0, r.width(), r.height() / 2), Qt::white);
        } else if (m_kind == u"anim"_s) {
            p.fillRect(r, QColor(40, 90, 160));
            const int x = int(m_clock.elapsed() * 0.6) % qMax(1, r.width());
            p.fillRect(QRect(x, 0, 160, r.height()), Qt::white);
            ++m_frames;
            if (m_clock.elapsed() >= m_seconds * 1000) {
                std::printf("fps=%.1f\n", m_frames * 1000.0 / m_clock.elapsed());
                std::fflush(stdout);
                QCoreApplication::quit();
                return;
            }
            update();
        } else {
            // like a photo: sky, a sun, hills, and many coloured patches
            QLinearGradient sky(0, 0, 0, r.height());
            sky.setColorAt(0, QColor(90, 160, 235));
            sky.setColorAt(0.55, QColor(240, 245, 250));
            sky.setColorAt(0.56, QColor(60, 110, 50));
            sky.setColorAt(1, QColor(20, 40, 20));
            p.fillRect(r, sky);
            p.setPen(Qt::NoPen);
            p.setBrush(Qt::white);
            p.drawEllipse(QPoint(r.width() * 0.7, r.height() * 0.3), 90, 90);
            QRandomGenerator random(7);
            for (int i = 0; i < 160; ++i) {
                p.setBrush(QColor::fromHsv(random.bounded(360), 120 + random.bounded(135), 80 + random.bounded(175)));
                p.drawRect(random.bounded(r.width()), random.bounded(r.height()), 20 + random.bounded(90), 12 + random.bounded(60));
            }
            p.setBrush(Qt::white);
            p.drawRect(r.width() * 0.3, r.height() * 0.42, r.width() * 0.25, r.height() * 0.2);
        }
    }

private:
    QString m_kind;
    int m_seconds;
    QElapsedTimer m_clock;
    int m_frames = 0;
};

class Glass : public QWidget
{
public:
    explicit Glass(bool dark)
        : m_text(dark ? QColor(252, 252, 252) : QColor(26, 26, 26))
    {
        setWindowTitle(u"glass-window"_s);
        setWindowFlag(Qt::FramelessWindowHint);
        setAttribute(Qt::WA_TranslucentBackground);
        setFixedSize(kGlassSize);
    }

protected:
    void showEvent(QShowEvent *) override
    {
        // behind the whole window, as the ReBreeze windows and panels ask
        QTimer::singleShot(0, this, [this] {
            KWindowEffects::enableBlurBehind(windowHandle(), true);
        });
    }

    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        // nothing of its own behind the text: the glass alone has to carry it
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(rect(), Qt::transparent);
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);
        p.fillRect(QRect(0, 0, kMarker, kMarker), kMarkerA);
        p.fillRect(QRect(width() - kMarker, height() - kMarker, kMarker, kMarker), kMarkerB);
        p.fillRect(part(rect(), kInk), m_text);
        p.setPen(m_text);
        QFont f = font();
        f.setPixelSize(30);
        p.setFont(f);
        p.drawText(QRect(width() * 0.22, height() * 0.26, width() * 0.7, 44), Qt::AlignLeft | Qt::AlignVCenter, u"Glass test window"_s);
        f.setPixelSize(15);
        p.setFont(f);
        p.drawText(QRect(width() * 0.22, height() * 0.38, width() * 0.7, 60), Qt::AlignLeft | Qt::TextWordWrap,
                   u"Normal text has to stay readable whatever is behind the window."_s);
    }

private:
    QColor m_text;
};

int shot(const QString &file)
{
    int fds[2];
    if (pipe2(fds, O_CLOEXEC) != 0) {
        return 1;
    }
    QVariantMap info;
    {
        // in a block: the message keeps a copy of the pipe's writing end
        // open, and the picture only ends when all of them are closed
        QDBusMessage call = QDBusMessage::createMethodCall(u"org.kde.KWin.ScreenShot2"_s, u"/org/kde/KWin/ScreenShot2"_s,
                                                          u"org.kde.KWin.ScreenShot2"_s, u"CaptureWorkspace"_s);
        call << QVariantMap{{u"native-resolution"_s, true}} << QVariant::fromValue(QDBusUnixFileDescriptor(fds[1]));
        const QDBusReply<QVariantMap> reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 20000);
        if (!reply.isValid()) {
            std::fprintf(stderr, "screenshot failed: %s\n", qPrintable(reply.error().message()));
            close(fds[0]);
            close(fds[1]);
            return 1;
        }
        info = reply.value();
    }
    close(fds[1]);
    const int width = info.value(u"width"_s).toInt(), height = info.value(u"height"_s).toInt();
    const int stride = info.value(u"stride"_s).toInt();
    const auto format = QImage::Format(info.value(u"format"_s).toInt());
    QByteArray data;
    data.reserve(stride * height);
    char buffer[65536];
    ssize_t n;
    while ((n = read(fds[0], buffer, sizeof buffer)) > 0) {
        data.append(buffer, n);
    }
    close(fds[0]);
    if (width <= 0 || height <= 0 || data.size() < qsizetype(stride) * height) {
        std::fprintf(stderr, "screenshot failed: %lld bytes for %dx%d\n", static_cast<long long>(data.size()), width, height);
        return 1;
    }
    const QImage image(reinterpret_cast<const uchar *>(data.constData()), width, height, stride, format);
    return image.convertToFormat(QImage::Format_RGB32).save(file) ? 0 : 1;
}

bool like(QRgb pixel, const QColor &c)
{
    return qAbs(qRed(pixel) - c.red()) < 40 && qAbs(qGreen(pixel) - c.green()) < 40 && qAbs(qBlue(pixel) - c.blue()) < 40;
}

// the pixels of that colour inside the area
QRect find(const QImage &image, const QRect &area, const QColor &colour)
{
    int left = INT_MAX, top = INT_MAX, right = -1, bottom = -1;
    for (int y = area.top(); y <= area.bottom(); ++y) {
        const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
        for (int x = area.left(); x <= area.right(); ++x) {
            if (like(line[x], colour)) {
                left = qMin(left, x);
                right = qMax(right, x);
                top = qMin(top, y);
                bottom = qMax(bottom, y);
            }
        }
    }
    return right < 0 ? QRect() : QRect(QPoint(left, top), QPoint(right, bottom));
}

struct Stats
{
    double grey = 0; // mean, 0 … 255
    int min = 255, max = 0;
    QRgb darkest = 0, brightest = 0;
    bool valid = false;
};

Stats stats(const QImage &image, QRect area)
{
    Stats s;
    area &= image.rect();
    if (area.isEmpty()) {
        return s;
    }
    double sum = 0;
    for (int y = area.top(); y <= area.bottom(); ++y) {
        const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
        for (int x = area.left(); x <= area.right(); ++x) {
            const int g = qGray(line[x]);
            sum += g;
            if (g <= s.min) {
                s.min = g;
                s.darkest = line[x];
            }
            if (g >= s.max) {
                s.max = g;
                s.brightest = line[x];
            }
        }
    }
    s.grey = sum / (double(area.width()) * area.height());
    s.valid = true;
    return s;
}

int probe(const QString &file, QRect area)
{
    const QImage image = QImage(file).convertToFormat(QImage::Format_RGB32);
    if (image.isNull()) {
        std::fprintf(stderr, "cannot read %s\n", qPrintable(file));
        return 1;
    }
    area = area.isValid() ? (area & image.rect()) : image.rect();
    const QRect a = find(image, area, kMarkerA), b = find(image, area, kMarkerB);
    if (!a.isValid() || !b.isValid() || b.right() <= a.left() || b.bottom() <= a.top()) {
        std::printf("found=0\n");
        return 0;
    }
    const QRect window(a.topLeft(), b.bottomRight());
    const Stats clear = stats(image, part(window, kClear));
    const Stats top = stats(image, part(window, kClearTop)), bottom = stats(image, part(window, kClearBottom));
    // the middle of the patch: its edge is blended when the window is scaled
    const QRect inkRect = part(window, kInk);
    const Stats ink = stats(image, inkRect.adjusted(inkRect.width() / 4, inkRect.height() / 4, -inkRect.width() / 4, -inkRect.height() / 4));
    // what is beside the window (to the left, or to the right at the screen's edge)
    QRect outside(window.left() - window.width() / 8 - 8, window.top() + window.height() / 2, window.width() / 16 + 4, window.height() / 4);
    if (outside.left() < 0) {
        outside.moveLeft(window.right() + window.width() / 16 + 8);
    }
    const Stats beside = stats(image, outside);
    const QRgb inkColour = qRgb(qRound((qRed(ink.darkest) + qRed(ink.brightest)) / 2.0), qRound((qGreen(ink.darkest) + qGreen(ink.brightest)) / 2.0),
                                qRound((qBlue(ink.darkest) + qBlue(ink.brightest)) / 2.0));
    // the worst pixel of the glass for that text
    const double worst = qMin(ReBreezeGlass::contrast(inkColour, clear.darkest), ReBreezeGlass::contrast(inkColour, clear.brightest));
    std::printf("found=1\nx=%d\ny=%d\nwidth=%d\nheight=%d\n", window.x(), window.y(), window.width(), window.height());
    std::printf("glass=%.1f\nglass_min=%d\nglass_max=%d\n", clear.grey, clear.min, clear.max);
    std::printf("glass_top=%.1f\nglass_bottom=%.1f\n", top.grey, bottom.grey);
    std::printf("ink=%.1f\ncontrast=%.2f\n", ink.grey, worst);
    // the same for the strip at the top alone, which the overview leaves free
    std::printf("glass_top_min=%d\nglass_top_max=%d\ncontrast_top=%.2f\n", top.min, top.max,
                qMin(ReBreezeGlass::contrast(inkColour, top.darkest), ReBreezeGlass::contrast(inkColour, top.brightest)));
    std::printf("beside=%.1f\n", beside.valid ? beside.grey : -1.0);
    return 0;
}
}

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    const QStringList args = app.arguments();
    const QString command = args.value(1);
    if (command == u"backdrop"_s && args.size() >= 3) {
        auto *window = new Backdrop(args[2], args.value(3, u"5"_s).toInt());
        window->showFullScreen();
        return app.exec();
    }
    if (command == u"glass"_s && args.size() >= 3) {
        auto *window = new Glass(args[2] == u"dark"_s);
        window->show();
        return app.exec();
    }
    if (command == u"shot"_s && args.size() >= 3) {
        return shot(args[2]);
    }
    if (command == u"probe"_s && args.size() >= 3) {
        QRect area;
        if (args.size() >= 7) {
            area = QRect(args[3].toInt(), args[4].toInt(), args[5].toInt(), args[6].toInt());
        }
        return probe(args[2], area);
    }
    std::fprintf(stderr, "usage: see the top of tests/client.cpp\n");
    return 2;
}
