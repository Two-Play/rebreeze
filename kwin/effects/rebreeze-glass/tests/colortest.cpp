/*
    Checks the colour of the glass (glasscolor.h) without a compositor: the
    worst backdrops with the default settings, and what the settings do.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glasscolor.h"

#include <cstdio>

using namespace ReBreezeGlass;

static int failed = 0;

static void check(bool ok, const char *what, double value)
{
    std::printf("%s %s (%.2f)\n", ok ? "ok  " : "FAIL", what, value);
    if (!ok) ++failed;
}

int main()
{
    const QRgb white = qRgb(255, 255, 255), black = qRgb(0, 0, 0);
    // the defaults of the effect (glass.cpp, readLook) with ReBreeze's window colours
    const Look dark = makeLook(true, QColor(20, 20, 22), 55, 70, 160);
    const Look light = makeLook(false, QColor(243, 243, 243), 55, 70, 160);
    const QRgb lightText = qRgb(252, 252, 252), darkText = qRgb(26, 26, 26);

    double c = contrast(apply(dark, white), lightText);
    check(c >= 4.5, "dark glass over a white backdrop: light text readable", c);
    c = contrast(apply(dark, black), lightText);
    check(c >= 4.5, "dark glass over a black backdrop: light text readable", c);
    c = contrast(apply(light, black), darkText);
    check(c >= 4.5, "light glass over a black backdrop: dark text readable", c);
    c = contrast(apply(light, white), darkText);
    check(c >= 4.5, "light glass over a white backdrop: dark text readable", c);

    // a brighter backdrop never gives darker glass
    bool monotonic = true;
    for (int v = 1; v < 256; ++v) {
        monotonic = monotonic && qGray(apply(dark, qRgb(v, v, v))) >= qGray(apply(dark, qRgb(v - 1, v - 1, v - 1)))
            && qGray(apply(light, qRgb(v, v, v))) >= qGray(apply(light, qRgb(v - 1, v - 1, v - 1)));
    }
    check(monotonic, "a brighter backdrop never gives darker glass", monotonic);

    // the settings: no luminosity and no tint leave a grey backdrop alone
    const Look off = makeLook(true, QColor(20, 20, 22), 0, 0, 100);
    check(apply(off, qRgb(200, 200, 200)) == qRgb(200, 200, 200), "luminosity 0 and tint 0 change nothing", qGray(apply(off, qRgb(200, 200, 200))));
    const Look full = makeLook(true, QColor(20, 20, 22), 100, 70, 160);
    check(apply(full, white) == qRgb(20, 20, 22), "tint 100 is the tint colour", qGray(apply(full, white)));
    // saturation 0: grey
    const QRgb grey = apply(makeLook(true, QColor(0, 0, 0), 0, 50, 0), qRgb(255, 0, 0));
    check(qRed(grey) == qGreen(grey) && qGreen(grey) == qBlue(grey), "saturation 0 gives grey", qRed(grey));
    // more luminosity: darker glass over white (dark), lighter over black (light)
    check(qGray(apply(makeLook(true, QColor(20, 20, 22), 55, 90, 160), white)) < qGray(apply(dark, white)), "more luminosity darkens dark glass over white", 0);
    check(qGray(apply(makeLook(false, QColor(243, 243, 243), 55, 90, 160), black)) > qGray(apply(light, black)), "more luminosity lightens light glass over black", 0);

    std::printf("%d failed\n", failed);
    return failed ? 1 : 0;
}
