/*
    ReBreeze Glass: blurs and tints what is behind see-through windows.

    Based on KWin's blur effect (src/plugins/blur, KWin 6.8):
    SPDX-FileCopyrightText: 2010 Fredrik Höglund <fredrik@kde.org>
    SPDX-FileCopyrightText: 2018 Alex Nemeth <alex.nemeth329@gmail.com>

    What is different from KWin's blur:

      - the blurred backdrop is pulled towards the theme's glass colour
        (luminance range, saturation, tint; see glasscolor.h), with values
        of their own for the dark and the light colour scheme, so a white
        window behind dark glass no longer shines through as white
      - where KWin's blur gives up and leaves the window see-through, a
        stand-in is drawn that is always opaque:
          * a window painted transformed through the effect chain (an
            animation that does not ask for blur, a thumbnail of an effect)
            gets its last blurred backdrop, or the plain glass colour,
            drawn at the transformed place
          * while a full-screen effect (overview, desktop grid, present
            windows) or the window switcher is open, every glass window
            carries a plate, an item below its contents with a picture of
            its last blurred backdrop: these effects render the windows
            without asking any effect

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include "glasscolor.h"

#include "effect/effect.h"
#include "opengl/glutils.h"
#include "scene/item.h"

#include <QList>
#include <QTimer>

#include <unordered_map>

namespace KWin
{

class BackgroundEffectItem;
class ImageItem;

struct GlassRenderData
{
    /// Render targets of the dual Kawase blur; the first texture holds the
    /// backdrop behind the window as it is, the second one the blurred result
    std::vector<std::unique_ptr<GLTexture>> textures;
    std::vector<std::unique_ptr<GLFramebuffer>> framebuffers;
};

struct GlassWindowData
{
    /// The region that should be blurred behind the window
    std::optional<RegionF> content;

    /// The region that should be blurred behind the frame
    std::optional<RegionF> frame;

    /// Per render view: they can have different colour spaces and windows
    std::unordered_map<RenderView *, GlassRenderData> render;

    /// Expands the repaints around the window (as KWin's blur does)
    std::unique_ptr<BackgroundEffectItem> blurItem;

    /// The opaque stand-in while windows are rendered without the effects
    std::unique_ptr<ImageItem> plate;
};

class GlassEffect : public KWin::Effect
{
    Q_OBJECT

public:
    GlassEffect();
    ~GlassEffect() override;

    static bool supported();

    void reconfigure(ReconfigureFlags flags) override;
    void prePaintScreen(ScreenPrePaintData &data) override;
    bool drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data) override;

    bool provides(Feature feature) override;
    bool isActive() const override;

    int requestedEffectChainPosition() const override
    {
        return 20;
    }

    bool eventFilter(QObject *watched, QEvent *event) override;

    bool blocksDirectScanout() const override;

public Q_SLOTS:
    void slotWindowAdded(KWin::EffectWindow *w);
    void slotWindowDeleted(KWin::EffectWindow *w);
    void slotViewRemoved(KWin::RenderView *view);
#if KWIN_BUILD_X11
    void slotPropertyNotify(KWin::EffectWindow *w, long atom);
#endif
    void setupDecorationConnections(EffectWindow *w);
    // the colour scheme changed (org.kde.KGlobalSettings)
    void slotGlobalSettingsChanged(int type, int arg);

private:
    enum class Mode {
        None, ///< nothing to draw (a desktop, or the plate is shown)
        Blur, ///< the backdrop, blurred now
        StandIn, ///< the last blurred backdrop or the glass colour, opaque
    };

    void initBlurStrengthValues();
    void readLook();
    void takeOver();
    RegionF blurRegion(EffectWindow *w) const;
    RegionF decorationBlurRegion(const EffectWindow *w) const;
    bool decorationSupportsBlurBehind(const EffectWindow *w) const;
    Mode mode(const EffectWindow *w, const GlassWindowData &glass, int mask, const WindowPaintData &data) const;
    void updateBlurRegion(EffectWindow *w);
    void paintGlass(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, GlassWindowData &glass, bool live, const Region &deviceRegion, WindowPaintData &data);
    GLTexture *ensureNoiseTexture();
    GLTexture *ensureFlatTexture();

    // ---- the plate ----
    bool plateMode() const;
    void schedulePlates();
    void updatePlates();
    void updatePlate(EffectWindow *w, GlassWindowData &glass);
    QImage plateImage(EffectWindow *w, GlassWindowData &glass, const RectF &bounds);

private:
    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int offsetLocation;
        int halfpixelLocation;
        int tintLocation;
        int tintStrengthLocation;
        int lumRangeLocation;
        int saturationLocation;
        int boxLocation;
        int cornerRadiusLocation;
        int roundedLocation;
        int opacityLocation;
    } m_onscreenPass;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int offsetLocation;
        int halfpixelLocation;
    } m_downsamplePass;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int offsetLocation;
        int halfpixelLocation;
    } m_upsamplePass;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int noiseTextureSizeLocation;

        std::unique_ptr<GLTexture> noiseTexture;
        qreal noiseTextureScale = 1.0;
        int noiseTextureStength = 0;
    } m_noisePass;

    /// a grey pixel: the backdrop of a window that was never blurred
    std::unique_ptr<GLTexture> m_flatTexture;

    bool m_valid = false;
#if KWIN_BUILD_X11
    long net_wm_blur_region = 0;
#endif
    RenderView *m_currentView = nullptr;

    ReBreezeGlass::Look m_look;
    bool m_dark = true;
    size_t m_iterationCount; // number of times the texture will be downsized to half size
    int m_offset;
    int m_expandSize;
    int m_noiseStrength;

    bool m_tabBoxOpen = false;
    QTimer m_plateTimer;

    struct OffsetStruct
    {
        float minOffset;
        float maxOffset;
        int expandSize;
    };

    QList<OffsetStruct> blurOffsets;

    struct BlurValuesStruct
    {
        int iteration;
        float offset;
    };

    QList<BlurValuesStruct> blurStrengthValues;

    QMap<EffectWindow *, QMetaObject::Connection> windowBlurChangedConnections;
    std::unordered_map<EffectWindow *, GlassWindowData> m_windows;
};

inline bool GlassEffect::provides(Effect::Feature feature)
{
    if (feature == Blur) {
        return true;
    }
    return KWin::Effect::provides(feature);
}

} // namespace KWin
