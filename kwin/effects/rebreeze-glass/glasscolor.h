/*
    The colour of the glass: what the effect does to the blurred backdrop,
    once here for the CPU (the stand-in plate, the tests) and once in
    shaders/onscreen.frag for the GPU. Keep the two in step.

      1. luminance: the backdrop's range 0 … 1 is squeezed into
         lumMin … lumMax, so a white window behind dark glass stays dark and
         a black one behind light glass stays light
      2. saturation: the colour that is left after that is weakened or
         strengthened
      3. tint: the result is mixed with the theme's glass colour

    All in the encoding of the frame buffer (sRGB values, not linear light).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QColor>
#include <QVector3D>

#include <algorithm>
#include <cmath>

namespace ReBreezeGlass
{

struct Look
{
    QVector3D tint{0.08f, 0.08f, 0.09f};
    float tintStrength = 0.55f;
    float lumMin = 0.0f;
    float lumMax = 0.45f;
    float saturation = 1.6f;
};

// the settings as the user sees them (kwinrc, 0 … 100) for one scheme
// luminosity: how strongly a bright backdrop is darkened (dark scheme) or a
// dark one lightened (light scheme); 0 leaves the backdrop's range alone
inline Look makeLook(bool dark, const QColor &tint, int tintStrength, int luminosity, int saturation)
{
    const float l = std::clamp(luminosity, 0, 100) / 100.0f;
    Look look;
    look.tint = QVector3D(tint.redF(), tint.greenF(), tint.blueF());
    look.tintStrength = std::clamp(tintStrength, 0, 100) / 100.0f;
    // at full strength the range that is left is a fifth of the whole
    if (dark) {
        look.lumMin = 0.0f;
        look.lumMax = 1.0f - 0.8f * l;
    } else {
        look.lumMin = 0.8f * l;
        look.lumMax = 1.0f;
    }
    look.saturation = std::clamp(saturation, 0, 300) / 100.0f;
    return look;
}

inline QVector3D apply(const Look &look, QVector3D c)
{
    const float y = 0.2126f * c.x() + 0.7152f * c.y() + 0.0722f * c.z();
    const float range = look.lumMax - look.lumMin;
    const float y2 = look.lumMin + y * range;
    c = QVector3D(y2, y2, y2) + (c - QVector3D(y, y, y)) * look.saturation * range;
    c = QVector3D(std::clamp(c.x(), 0.0f, 1.0f), std::clamp(c.y(), 0.0f, 1.0f), std::clamp(c.z(), 0.0f, 1.0f));
    return c * (1.0f - look.tintStrength) + look.tint * look.tintStrength;
}

inline QRgb apply(const Look &look, QRgb pixel)
{
    const QVector3D c = apply(look, QVector3D(qRed(pixel) / 255.0f, qGreen(pixel) / 255.0f, qBlue(pixel) / 255.0f));
    return qRgb(std::lround(c.x() * 255), std::lround(c.y() * 255), std::lround(c.z() * 255));
}

// WCAG 2: relative luminance of an sRGB colour and the contrast of two
inline double relativeLuminance(QRgb pixel)
{
    const auto linear = [](int v) {
        const double s = v / 255.0;
        return s <= 0.04045 ? s / 12.92 : std::pow((s + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * linear(qRed(pixel)) + 0.7152 * linear(qGreen(pixel)) + 0.0722 * linear(qBlue(pixel));
}

inline double contrast(QRgb a, QRgb b)
{
    const double la = relativeLuminance(a), lb = relativeLuminance(b);
    return (std::max(la, lb) + 0.05) / (std::min(la, lb) + 0.05);
}

} // namespace ReBreezeGlass
