/*
    ReBreeze Glass, see glass.h.

    Based on KWin's blur effect (src/plugins/blur, KWin 6.8):
    SPDX-FileCopyrightText: 2010 Fredrik Höglund <fredrik@kde.org>
    SPDX-FileCopyrightText: 2011 Philipp Knechtges <philipp-dev@knechtges.com>
    SPDX-FileCopyrightText: 2018 Alex Nemeth <alex.nemeth329@gmail.com>

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "glass.h"

#include "core/rendertarget.h"
#include "core/renderviewport.h"
#include "effect/effecthandler.h"
#include "opengl/glplatform.h"
#include "scene/backgroundeffectitem.h"
#include "scene/decorationitem.h"
#include "scene/imageitem.h"
#include "scene/scene.h"
#include "scene/surfaceitem.h"
#include "scene/windowitem.h"
#include "wayland/backgroundeffect_v1.h"
#include "wayland/display.h"
#include "wayland/surface.h"
#include "wayland_server.h"
#include "window.h"

#if KWIN_BUILD_X11
#include "utils/xcbutils.h"
#include "x11window.h"
#endif

#include <QDBusConnection>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QMatrix4x4>
#include <QPainter>
#include <QPainterPath>
#include <QScreen>
#include <QTime>
#include <QTimer>
#include <QWindow>
#include <cmath> // for ceil()
#include <cstdlib>

#include <KConfigGroup>
#include <KSharedConfig>

#include <KDecoration3/Decoration>

Q_LOGGING_CATEGORY(REBREEZE_GLASS, "kwin_effect_rebreezeglass", QtWarningMsg)

using namespace Qt::StringLiterals;

static void ensureResources()
{
    Q_INIT_RESOURCE(glass);
}

namespace KWin
{

static const QByteArray s_blurAtomName = QByteArrayLiteral("_KDE_NET_WM_BLUR_BEHIND_REGION");
static const QString s_stockBlur = u"blur"_s;
static const char *s_group = "Effect-rebreezeglass";

GlassEffect::GlassEffect()
{
    ensureResources();

    m_onscreenPass.shader = ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture,
                                                                              QStringLiteral(":/effects/rebreezeglass/shaders/onscreen.vert"),
                                                                              QStringLiteral(":/effects/rebreezeglass/shaders/onscreen.frag"));
    if (!m_onscreenPass.shader) {
        qCWarning(REBREEZE_GLASS) << "Failed to load onscreen pass shader";
        return;
    } else {
        m_onscreenPass.mvpMatrixLocation = m_onscreenPass.shader->uniformLocation("modelViewProjectionMatrix");
        m_onscreenPass.offsetLocation = m_onscreenPass.shader->uniformLocation("offset");
        m_onscreenPass.halfpixelLocation = m_onscreenPass.shader->uniformLocation("halfpixel");
        m_onscreenPass.tintLocation = m_onscreenPass.shader->uniformLocation("tint");
        m_onscreenPass.tintStrengthLocation = m_onscreenPass.shader->uniformLocation("tintStrength");
        m_onscreenPass.lumRangeLocation = m_onscreenPass.shader->uniformLocation("lumRange");
        m_onscreenPass.saturationLocation = m_onscreenPass.shader->uniformLocation("saturation");
        m_onscreenPass.boxLocation = m_onscreenPass.shader->uniformLocation("box");
        m_onscreenPass.cornerRadiusLocation = m_onscreenPass.shader->uniformLocation("cornerRadius");
        m_onscreenPass.roundedLocation = m_onscreenPass.shader->uniformLocation("rounded");
        m_onscreenPass.opacityLocation = m_onscreenPass.shader->uniformLocation("opacity");
    }

    m_downsamplePass.shader = ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture,
                                                                                QStringLiteral(":/effects/rebreezeglass/shaders/vertex.vert"),
                                                                                QStringLiteral(":/effects/rebreezeglass/shaders/downsample.frag"));
    if (!m_downsamplePass.shader) {
        qCWarning(REBREEZE_GLASS) << "Failed to load downsampling pass shader";
        return;
    } else {
        m_downsamplePass.mvpMatrixLocation = m_downsamplePass.shader->uniformLocation("modelViewProjectionMatrix");
        m_downsamplePass.offsetLocation = m_downsamplePass.shader->uniformLocation("offset");
        m_downsamplePass.halfpixelLocation = m_downsamplePass.shader->uniformLocation("halfpixel");
    }

    m_upsamplePass.shader = ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture,
                                                                              QStringLiteral(":/effects/rebreezeglass/shaders/vertex.vert"),
                                                                              QStringLiteral(":/effects/rebreezeglass/shaders/upsample.frag"));
    if (!m_upsamplePass.shader) {
        qCWarning(REBREEZE_GLASS) << "Failed to load upsampling pass shader";
        return;
    } else {
        m_upsamplePass.mvpMatrixLocation = m_upsamplePass.shader->uniformLocation("modelViewProjectionMatrix");
        m_upsamplePass.offsetLocation = m_upsamplePass.shader->uniformLocation("offset");
        m_upsamplePass.halfpixelLocation = m_upsamplePass.shader->uniformLocation("halfpixel");
    }

    m_noisePass.shader = ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture,
                                                                           QStringLiteral(":/effects/rebreezeglass/shaders/vertex.vert"),
                                                                           QStringLiteral(":/effects/rebreezeglass/shaders/noise.frag"));
    if (!m_noisePass.shader) {
        qCWarning(REBREEZE_GLASS) << "Failed to load noise pass shader";
        return;
    } else {
        m_noisePass.mvpMatrixLocation = m_noisePass.shader->uniformLocation("modelViewProjectionMatrix");
        m_noisePass.noiseTextureSizeLocation = m_noisePass.shader->uniformLocation("noiseTextureSize");
    }

    // plates are made and removed outside of painting, all at once
    m_plateTimer.setSingleShot(true);
    m_plateTimer.setInterval(0);
    connect(&m_plateTimer, &QTimer::timeout, this, &GlassEffect::updatePlates);

    initBlurStrengthValues();
    reconfigure(ReconfigureAll);

#if KWIN_BUILD_X11
    if (effects->xcbConnection()) {
        net_wm_blur_region = effects->announceSupportProperty(s_blurAtomName, this);
    }
#endif

    waylandServer()->backgroundEffectManager()->addBlurCapability();

    connect(effects, &EffectsHandler::windowAdded, this, &GlassEffect::slotWindowAdded);
    connect(effects, &EffectsHandler::windowDeleted, this, &GlassEffect::slotWindowDeleted);
    connect(effects, &EffectsHandler::viewRemoved, this, &GlassEffect::slotViewRemoved);
#if KWIN_BUILD_X11
    connect(effects, &EffectsHandler::propertyNotify, this, &GlassEffect::slotPropertyNotify);
    connect(effects, &EffectsHandler::xcbConnectionChanged, this, [this]() {
        net_wm_blur_region = effects->announceSupportProperty(s_blurAtomName, this);
    });
#endif

    // the effects that render windows without asking any effect
    connect(effects, &EffectsHandler::activeFullScreenEffectChanged, this, &GlassEffect::schedulePlates);
    connect(effects, &EffectsHandler::tabBoxAdded, this, [this]() {
        m_tabBoxOpen = true;
        schedulePlates();
    });
    connect(effects, &EffectsHandler::tabBoxClosed, this, [this]() {
        m_tabBoxOpen = false;
        schedulePlates();
    });
    connect(effects, &EffectsHandler::windowDataChanged, this, [this](EffectWindow *w, int role) {
        if (role == WindowForceBlurRole && plateMode() && m_windows.contains(w)) {
            schedulePlates();
        }
    });

    // a new colour scheme: the glass follows
    QDBusConnection::sessionBus().connect(QString(), u"/KGlobalSettings"_s, u"org.kde.KGlobalSettings"_s, u"notifyChange"_s,
                                          this, SLOT(slotGlobalSettingsChanged(int, int)));

    // Fetch the blur regions for all windows
    const auto stackingOrder = effects->stackingOrder();
    for (EffectWindow *window : stackingOrder) {
        slotWindowAdded(window);
    }

    m_valid = true;

    // KWin's own blur would blur the same windows a second time: it goes.
    // Once now (it may be loaded already) and once when all effects of the
    // session have been loaded.
    QTimer::singleShot(0, this, &GlassEffect::takeOver);
    QTimer::singleShot(3000, this, &GlassEffect::takeOver);
}

GlassEffect::~GlassEffect()
{
    // the plates and the repaint helpers are items of the scene
    if (!m_windows.empty()) {
        effects->makeOpenGLContextCurrent();
        m_windows.clear();
    }
    waylandServer()->backgroundEffectManager()->removeBlurCapability();
}

void GlassEffect::takeOver()
{
    if (!effects->isEffectLoaded(s_stockBlur)) {
        return;
    }
    qCInfo(REBREEZE_GLASS) << "unloading KWin's blur effect: ReBreeze Glass blurs in its place";
    effects->unloadEffect(s_stockBlur);
    // the blur effect took the capability with it; clients must keep it
    waylandServer()->backgroundEffectManager()->addBlurCapability();
    effects->addRepaintFull();
}

void GlassEffect::initBlurStrengthValues()
{
    // This function creates an array of blur strength values that are evenly distributed

    // The range of the slider on the blur settings UI
    int numOfBlurSteps = 15;
    int remainingSteps = numOfBlurSteps;

    /*
     * Explanation for these numbers:
     *
     * The texture blur amount depends on the downsampling iterations and the offset value.
     * By changing the offset we can alter the blur amount without relying on further downsampling.
     * But there is a minimum and maximum value of offset per downsample iteration before we
     * get artifacts.
     *
     * The minOffset variable is the minimum offset value for an iteration before we
     * get blocky artifacts because of the downsampling.
     *
     * The maxOffset value is the maximum offset value for an iteration before we
     * get diagonal line artifacts because of the nature of the dual kawase blur algorithm.
     *
     * The expandSize value is the minimum value for an iteration before we reach the end
     * of a texture in the shader and sample outside of the area that was copied into the
     * texture from the screen.
     */

    // {minOffset, maxOffset, expandSize}
    blurOffsets.append({1.0, 2.0, 10}); // Down sample size / 2
    blurOffsets.append({2.0, 3.0, 20}); // Down sample size / 4
    blurOffsets.append({2.0, 5.0, 50}); // Down sample size / 8
    blurOffsets.append({3.0, 8.0, 150}); // Down sample size / 16
    // blurOffsets.append({5.0, 10.0, 400}); // Down sample size / 32
    // blurOffsets.append({7.0, ?.0});       // Down sample size / 64

    float offsetSum = 0;

    for (int i = 0; i < blurOffsets.size(); i++) {
        offsetSum += blurOffsets[i].maxOffset - blurOffsets[i].minOffset;
    }

    for (int i = 0; i < blurOffsets.size(); i++) {
        int iterationNumber = std::ceil((blurOffsets[i].maxOffset - blurOffsets[i].minOffset) / offsetSum * numOfBlurSteps);
        remainingSteps -= iterationNumber;

        if (remainingSteps < 0) {
            iterationNumber += remainingSteps;
        }

        float offsetDifference = blurOffsets[i].maxOffset - blurOffsets[i].minOffset;

        for (int j = 1; j <= iterationNumber; j++) {
            // {iteration, offset}
            blurStrengthValues.append({i + 1, blurOffsets[i].minOffset + (offsetDifference / iterationNumber) * j});
        }
    }
}

void GlassEffect::readLook()
{
    // the colour scheme: dark or light, and its window colour as the tint
    KSharedConfig::Ptr globals = KSharedConfig::openConfig(u"kdeglobals"_s);
    globals->reparseConfiguration();
    const QColor window = globals->group(u"Colors:Window"_s).readEntry("BackgroundNormal", QColor(239, 240, 241));
    const bool schemeDark = qGray(window.rgb()) < 128;

    const KConfigGroup config = effects->config()->group(QLatin1String(s_group));
    const QString scheme = config.readEntry("Scheme", u"auto"_s);
    m_dark = scheme == u"dark"_s || (scheme != u"light"_s && schemeDark);

    const char *suffix = m_dark ? "Dark" : "Light";
    const auto key = [suffix](const char *name) {
        return QByteArray(name) + suffix;
    };
    // an own tint, or the window colour of the scheme (when the scheme is
    // of the kind that is used), or ReBreeze's
    QColor tint(config.readEntry(key("Tint").constData(), QString()));
    if (!tint.isValid()) {
        tint = m_dark == schemeDark ? window : (m_dark ? QColor(20, 20, 22) : QColor(243, 243, 243));
    }
    m_look = ReBreezeGlass::makeLook(m_dark, tint,
                                     config.readEntry(key("TintStrength").constData(), 55),
                                     config.readEntry(key("Luminosity").constData(), 70),
                                     config.readEntry(key("Saturation").constData(), 160));
}

void GlassEffect::reconfigure(ReconfigureFlags flags)
{
    effects->config()->reparseConfiguration();
    const KConfigGroup config = effects->config()->group(QLatin1String(s_group));

    const int blurStrength = std::clamp(config.readEntry("BlurStrength", 12), 1, int(blurStrengthValues.size())) - 1;
    m_iterationCount = blurStrengthValues[blurStrength].iteration;
    m_offset = blurStrengthValues[blurStrength].offset;
    m_expandSize = blurOffsets[m_iterationCount - 1].expandSize;
    m_noiseStrength = std::clamp(config.readEntry("NoiseStrength", 3), 0, 14);
    readLook();
    for (auto &[window, data] : m_windows) {
        data.blurItem->setPixelsToExpandRepaintsBelowOpaqueRegions(m_expandSize);
    }
    schedulePlates();

    // switched on again in the system settings while this one runs
    if (m_valid) {
        QTimer::singleShot(0, this, &GlassEffect::takeOver);
    }

    // Update all windows for the blur to take effect
    effects->addRepaintFull();
}

void GlassEffect::slotGlobalSettingsChanged(int type, int arg)
{
    // 0: the palette, 2: the settings (KGlobalSettings::ChangeType)
    if (type == 0 || type == 2) {
        readLook();
        schedulePlates();
        effects->addRepaintFull();
    }
}

void GlassEffect::updateBlurRegion(EffectWindow *w)
{
    std::optional<RegionF> content;
    std::optional<RegionF> frame;

#if KWIN_BUILD_X11
    if (net_wm_blur_region != XCB_ATOM_NONE) {
        if (const auto x11Window = qobject_cast<X11Window *>(w->window())) {
            Xcb::Property wmBlurRegionProperty(false, x11Window->window(), net_wm_blur_region, XCB_ATOM_CARDINAL, 0, 32768);
            if (const auto cardinals = wmBlurRegionProperty.array<uint32_t>()) {
                if (cardinals->size() == 0 || cardinals->size() == 1) {
                    // It means blur background behind whole window.
                    content = RegionF();
                } else if (cardinals->size() % 4 == 0) {
                    RegionF region;
                    for (uint i = 0; i < cardinals->size();) {
                        const int x = (*cardinals)[i++];
                        const int y = (*cardinals)[i++];
                        const int w = (*cardinals)[i++];
                        const int h = (*cardinals)[i++];
                        region += Xcb::fromXNative(Rect(x, y, w, h));
                    }
                    content = region;
                }
            }
        }
    }
#endif

    if (SurfaceInterface *surface = w->surface()) {
        if (!surface->blurRegion().isEmpty()) {
            content = surface->blurRegion();
        }
    }

    if (auto internal = w->internalWindow()) {
        const auto property = internal->property("kwin_blur");
        if (property.isValid()) {
            content = property.value<RegionF>();
        }
    }

    if (w->decorationHasAlpha() && decorationSupportsBlurBehind(w)) {
        frame = decorationBlurRegion(w);
    }

    if (content.has_value() || frame.has_value()) {
        GlassWindowData &data = m_windows[w];
        data.content = content;
        data.frame = frame;
        if (!data.blurItem) {
            data.blurItem = std::make_unique<BackgroundEffectItem>(w->windowItem());
        }
        data.blurItem->setPixelsToExpandRepaintsBelowOpaqueRegions(m_expandSize);
        data.blurItem->setEffectBoundingRect(blurRegion(w).boundingRect());
        if (plateMode() || data.plate) {
            schedulePlates();
        }
    } else {
        if (auto it = m_windows.find(w); it != m_windows.end()) {
            effects->makeOpenGLContextCurrent();
            m_windows.erase(it);
        }
    }
}

void GlassEffect::slotWindowAdded(EffectWindow *w)
{
    SurfaceInterface *surf = w->surface();

    if (surf) {
        windowBlurChangedConnections[w] = connect(surf, &SurfaceInterface::blurChanged, this, [this, w]() {
            if (w) {
                updateBlurRegion(w);
            }
        });
    }
    if (auto internal = w->internalWindow()) {
        internal->installEventFilter(this);
    }

    setupDecorationConnections(w);
    connect(w, &EffectWindow::windowDecorationChanged, this, [this, w]() {
        setupDecorationConnections(w);
        updateBlurRegion(w);
    });

    // a blur region for the whole window grows and shrinks with it
    connect(w, &EffectWindow::windowFrameGeometryChanged, this, [this, w]() {
        if (auto it = m_windows.find(w); it != m_windows.end()) {
            it->second.blurItem->setEffectBoundingRect(blurRegion(w).boundingRect());
            if (it->second.plate) {
                schedulePlates();
            }
        }
    });

    updateBlurRegion(w);
}

void GlassEffect::slotWindowDeleted(EffectWindow *w)
{
    if (auto it = m_windows.find(w); it != m_windows.end()) {
        effects->makeOpenGLContextCurrent();
        m_windows.erase(it);
    }
    if (auto it = windowBlurChangedConnections.find(w); it != windowBlurChangedConnections.end()) {
        disconnect(*it);
        windowBlurChangedConnections.erase(it);
    }
}

void GlassEffect::slotViewRemoved(KWin::RenderView *view)
{
    for (auto &[window, data] : m_windows) {
        if (auto it = data.render.find(view); it != data.render.end()) {
            effects->makeOpenGLContextCurrent();
            data.render.erase(it);
        }
    }
}

#if KWIN_BUILD_X11
void GlassEffect::slotPropertyNotify(EffectWindow *w, long atom)
{
    if (w && atom == net_wm_blur_region && net_wm_blur_region != XCB_ATOM_NONE) {
        updateBlurRegion(w);
    }
}
#endif

void GlassEffect::setupDecorationConnections(EffectWindow *w)
{
    if (!w->decoration()) {
        return;
    }

    connect(w->decoration(), &KDecoration3::Decoration::blurRegionChanged, this, [this, w]() {
        updateBlurRegion(w);
    });
}

bool GlassEffect::eventFilter(QObject *watched, QEvent *event)
{
    auto internal = qobject_cast<QWindow *>(watched);
    if (internal && event->type() == QEvent::DynamicPropertyChange) {
        QDynamicPropertyChangeEvent *pe = static_cast<QDynamicPropertyChangeEvent *>(event);
        if (pe->propertyName() == "kwin_blur") {
            if (auto w = effects->findWindow(internal)) {
                updateBlurRegion(w);
            }
        }
    }
    return false;
}

bool GlassEffect::supported()
{
    return effects->isOpenGLCompositing();
}

bool GlassEffect::decorationSupportsBlurBehind(const EffectWindow *w) const
{
    return w->decoration() && !w->decoration()->blurRegion().isNull();
}

RegionF GlassEffect::decorationBlurRegion(const EffectWindow *w) const
{
    if (!decorationSupportsBlurBehind(w)) {
        return RegionF();
    }

    RegionF decorationRegion = RegionF(w->decoration()->rect()) - w->contentsRect();
    //! we return only blurred regions that belong to decoration region
    return decorationRegion.intersected(RegionF(w->decoration()->blurRegion()));
}

RegionF GlassEffect::blurRegion(EffectWindow *w) const
{
    RegionF region;

    if (auto it = m_windows.find(w); it != m_windows.end()) {
        const std::optional<RegionF> &content = it->second.content;
        const std::optional<RegionF> &frame = it->second.frame;
        if (content.has_value()) {
            if (content->isEmpty()) {
                // An empty region means that the blur effect should be enabled
                // for the whole window.
                region = w->contentsRect();
            } else if (w->decoration()) {
                region = content->translated(w->contentsRect().topLeft()) & w->contentsRect();
            } else {
                region = *content & w->contentsRect();
            }
            if (frame.has_value()) {
                region += frame.value();
            }
        } else if (frame.has_value()) {
            region = frame.value();
        }
    }

    return region;
}

void GlassEffect::prePaintScreen(ScreenPrePaintData &data)
{
    m_currentView = data.view;

    effects->prePaintScreen(data);
}

GlassEffect::Mode GlassEffect::mode(const EffectWindow *w, const GlassWindowData &glass, int mask, const WindowPaintData &data) const
{
    if (w->isDesktop()) {
        return Mode::None;
    }
    // the plate is part of the window: it is painted with it
    if (glass.plate) {
        return Mode::None;
    }

    // an effect that asks for blur gets it, also at a transformed place
    // (sliding popups, the open and close animations)
    if (w->data(WindowForceBlurRole).toBool()) {
        return Mode::Blur;
    }

    // from here on KWin's blur gives up and the window is see-through.
    // What is behind the window is not known then (the window is painted
    // somewhere else, into a texture, or under an effect that covers the
    // screen): it gets its last blurred backdrop, opaque.
    if (effects->activeFullScreenEffect()) {
        return Mode::StandIn;
    }

    const bool scaled = !qFuzzyCompare(data.xScale(), 1.0) && !qFuzzyCompare(data.yScale(), 1.0);
    const bool translated = data.xTranslation() || data.yTranslation();
    if (scaled || translated || (mask & PAINT_WINDOW_TRANSFORMED)) {
        return Mode::StandIn;
    }

    return Mode::Blur;
}

bool GlassEffect::drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data)
{
    if (auto it = m_windows.find(w); it != m_windows.end()) {
        const Mode how = mode(w, it->second, mask, data);
        if (how != Mode::None) {
            paintGlass(renderTarget, viewport, w, it->second, how == Mode::Blur, deviceRegion, data);
        }
    }

    // Draw the window over the glass
    return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
}

GLTexture *GlassEffect::ensureNoiseTexture()
{
    if (m_noiseStrength == 0) {
        return nullptr;
    }

    const qreal scale = std::max(1.0, QGuiApplication::primaryScreen()->logicalDotsPerInch() / 96.0);
    if (!m_noisePass.noiseTexture || m_noisePass.noiseTextureScale != scale || m_noisePass.noiseTextureStength != m_noiseStrength) {
        // Init randomness based on time
        std::srand((uint)QTime::currentTime().msec());

        QImage noiseImage(QSize(256, 256), QImage::Format_Grayscale8);

        for (int y = 0; y < noiseImage.height(); y++) {
            uint8_t *noiseImageLine = (uint8_t *)noiseImage.scanLine(y);

            for (int x = 0; x < noiseImage.width(); x++) {
                noiseImageLine[x] = std::rand() % m_noiseStrength;
            }
        }

        noiseImage = noiseImage.scaled(noiseImage.size() * scale);

        m_noisePass.noiseTexture = GLTexture::upload(noiseImage);
        if (!m_noisePass.noiseTexture) {
            return nullptr;
        }
        m_noisePass.noiseTexture->setFilter(GL_NEAREST);
        m_noisePass.noiseTexture->setWrapMode(GL_REPEAT);
        m_noisePass.noiseTextureScale = scale;
        m_noisePass.noiseTextureStength = m_noiseStrength;
    }

    return m_noisePass.noiseTexture.get();
}

GLTexture *GlassEffect::ensureFlatTexture()
{
    if (!m_flatTexture) {
        QImage grey(1, 1, QImage::Format_RGB32);
        grey.fill(qRgb(128, 128, 128));
        m_flatTexture = GLTexture::upload(grey);
        if (m_flatTexture) {
            m_flatTexture->setFilter(GL_LINEAR);
            m_flatTexture->setWrapMode(GL_CLAMP_TO_EDGE);
        }
    }
    return m_flatTexture.get();
}

void GlassEffect::paintGlass(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, GlassWindowData &blurInfo, bool live, const Region &deviceRegion, WindowPaintData &data)
{
    GlassRenderData &renderInfo = blurInfo.render[m_currentView];
    // Compute the effective blur shape. Note that if the window is transformed, so will be the blur shape.
    RegionF blurShape = blurRegion(w);
    if (data.xScale() != 1 || data.yScale() != 1) {
        blurShape.scale(data.xScale(), data.yScale());
    }
    if (data.xTranslation() || data.yTranslation()) {
        blurShape.translate(data.xTranslation(), data.yTranslation());
    }

    blurShape.translate(w->pos());

    const Rect backgroundRect = blurShape.boundingRect().rounded();
    const Rect scaledBackgroundRect = backgroundRect.scaled(viewport.scale()).rounded();
    const Rect deviceBackgroundRect = viewport.mapToDeviceCoordinates(backgroundRect).rounded();
    const auto opacity = w->opacity() * data.opacity();

    // Get the effective shape that will be actually blurred. It's possible that all of it will be clipped.
    QList<RectF> effectiveShape;
    effectiveShape.reserve(blurShape.rects().size());
    if (deviceRegion != Region::infinite()) {
        for (const Rect &clipRect : deviceRegion.rects()) {
            const RectF deviceClipRect = clipRect.translated(-deviceBackgroundRect.topLeft());
            for (const RectF &shapeRect : blurShape.rects()) {
                const RectF deviceShapeRect = shapeRect.translated(-backgroundRect.topLeft()).scaled(viewport.scale()).rounded();
                if (const RectF intersected = deviceClipRect.intersected(deviceShapeRect); !intersected.isEmpty()) {
                    effectiveShape.append(intersected);
                }
            }
        }
    } else {
        for (const RectF &rect : blurShape.rects()) {
            effectiveShape.append(rect.translated(-backgroundRect.topLeft()).scaled(viewport.scale()).rounded());
        }
    }
    if (effectiveShape.isEmpty()) {
        return;
    }

    if (live) {
        // Maybe reallocate offscreen render targets. Keep in mind that the first one contains
        // original background behind the window, it's not blurred.
        GLenum textureFormat = GL_RGBA8;
        if (renderTarget.texture()) {
            textureFormat = renderTarget.texture()->internalFormat();
        }

        if (renderInfo.framebuffers.size() != (m_iterationCount + 1) || renderInfo.textures[0]->size() != backgroundRect.size() || renderInfo.textures[0]->internalFormat() != textureFormat) {
            renderInfo.framebuffers.clear();
            renderInfo.textures.clear();

            glClearColor(0, 0, 0, 0);
            for (size_t i = 0; i <= m_iterationCount; ++i) {
                auto texture = GLTexture::allocate(textureFormat, backgroundRect.size() / (1 << i));
                if (!texture) {
                    qCWarning(REBREEZE_GLASS) << "Failed to allocate an offscreen texture";
                    return;
                }
                texture->setFilter(GL_LINEAR);
                texture->setWrapMode(GL_CLAMP_TO_EDGE);

                auto framebuffer = std::make_unique<GLFramebuffer>(texture.get());
                if (!framebuffer->valid()) {
                    qCWarning(REBREEZE_GLASS) << "Failed to create an offscreen framebuffer";
                    return;
                }
                EglContext::currentContext()->pushFramebuffer(framebuffer.get());
                glClear(GL_COLOR_BUFFER_BIT);
                EglContext::currentContext()->popFramebuffer();
                renderInfo.textures.push_back(std::move(texture));
                renderInfo.framebuffers.push_back(std::move(framebuffer));
            }
        }

        // Fetch the pixels behind the shape that is going to be blurred.
        const Region dirtyRegion = viewport.mapFromDeviceCoordinatesContained(deviceRegion) & backgroundRect;
        for (const Rect &dirtyRect : dirtyRegion.rects()) {
            renderInfo.framebuffers[0]->blitFromRenderTarget(renderTarget, viewport, dirtyRect, dirtyRect.translated(-backgroundRect.topLeft()));
        }

    }

    // Upload the geometry: the first 6 vertices are used when downsampling and upsampling offscreen,
    // the remaining vertices are used when rendering on the screen.
    GLVertexBuffer *vbo = GLVertexBuffer::streamingBuffer();
    vbo->reset();
    vbo->setAttribLayout(std::span(GLVertexBuffer::GLVertex2DLayout), sizeof(GLVertex2D));

    const int vertexCount = effectiveShape.size() * 6;
    if (auto result = vbo->map<GLVertex2D>(6 + vertexCount)) {
        auto map = *result;

        size_t vboIndex = 0;

        // The geometry that will be blurred offscreen, in logical pixels.
        {
            const RectF localRect = RectF(0, 0, backgroundRect.width(), backgroundRect.height());

            const float x0 = localRect.left();
            const float y0 = localRect.top();
            const float x1 = localRect.right();
            const float y1 = localRect.bottom();

            const float u0 = x0 / backgroundRect.width();
            const float v0 = 1.0f - y0 / backgroundRect.height();
            const float u1 = x1 / backgroundRect.width();
            const float v1 = 1.0f - y1 / backgroundRect.height();

            // first triangle
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x0, y0),
                .texcoord = QVector2D(u0, v0),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x1, y1),
                .texcoord = QVector2D(u1, v1),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x0, y1),
                .texcoord = QVector2D(u0, v1),
            };

            // second triangle
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x0, y0),
                .texcoord = QVector2D(u0, v0),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x1, y0),
                .texcoord = QVector2D(u1, v0),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x1, y1),
                .texcoord = QVector2D(u1, v1),
            };
        }

        // The geometry that will be painted on screen, in device pixels.
        for (const RectF &rect : effectiveShape) {
            const float x0 = rect.left();
            const float y0 = rect.top();
            const float x1 = rect.right();
            const float y1 = rect.bottom();

            const float u0 = x0 / scaledBackgroundRect.width();
            const float v0 = 1.0f - y0 / scaledBackgroundRect.height();
            const float u1 = x1 / scaledBackgroundRect.width();
            const float v1 = 1.0f - y1 / scaledBackgroundRect.height();

            // first triangle
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x0, y0),
                .texcoord = QVector2D(u0, v0),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x1, y1),
                .texcoord = QVector2D(u1, v1),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x0, y1),
                .texcoord = QVector2D(u0, v1),
            };

            // second triangle
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x0, y0),
                .texcoord = QVector2D(u0, v0),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x1, y0),
                .texcoord = QVector2D(u1, v0),
            };
            map[vboIndex++] = GLVertex2D{
                .position = QVector2D(x1, y1),
                .texcoord = QVector2D(u1, v1),
            };
        }

        vbo->unmap();
    } else {
        qCWarning(REBREEZE_GLASS) << "Failed to map vertex buffer";
        return;
    }

    vbo->bindArrays();

    if (live) {
        // The downsample pass of the dual Kawase algorithm: the background will be scaled down 50% every iteration.
        {
            ShaderManager::instance()->pushShader(m_downsamplePass.shader.get());

            QMatrix4x4 projectionMatrix;
            projectionMatrix.ortho(QRectF(0.0, 0.0, backgroundRect.width(), backgroundRect.height()));

            m_downsamplePass.shader->setUniform(m_downsamplePass.mvpMatrixLocation, projectionMatrix);
            m_downsamplePass.shader->setUniform(m_downsamplePass.offsetLocation, float(m_offset));

            for (size_t i = 1; i < renderInfo.framebuffers.size(); ++i) {
                const auto &read = renderInfo.framebuffers[i - 1];
                const auto &draw = renderInfo.framebuffers[i];

                const QVector2D halfpixel(0.5 / read->colorAttachment()->width(),
                                          0.5 / read->colorAttachment()->height());
                m_downsamplePass.shader->setUniform(m_downsamplePass.halfpixelLocation, halfpixel);

                read->colorAttachment()->bind();

                GLFramebuffer::pushFramebuffer(draw.get());
                vbo->draw(GL_TRIANGLES, 0, 6);
            }

            ShaderManager::instance()->popShader();
        }

        // The upsample pass of the dual Kawase algorithm: the background will be scaled up 200% every iteration.
        {
            ShaderManager::instance()->pushShader(m_upsamplePass.shader.get());

            QMatrix4x4 projectionMatrix;
            projectionMatrix.ortho(QRectF(0.0, 0.0, backgroundRect.width(), backgroundRect.height()));

            m_upsamplePass.shader->setUniform(m_upsamplePass.mvpMatrixLocation, projectionMatrix);
            m_upsamplePass.shader->setUniform(m_upsamplePass.offsetLocation, float(m_offset));

            for (size_t i = renderInfo.framebuffers.size() - 1; i > 1; --i) {
                GLFramebuffer::popFramebuffer();
                const auto &read = renderInfo.framebuffers[i];

                const QVector2D halfpixel(0.5 / read->colorAttachment()->width(),
                                          0.5 / read->colorAttachment()->height());
                m_upsamplePass.shader->setUniform(m_upsamplePass.halfpixelLocation, halfpixel);

                read->colorAttachment()->bind();

                vbo->draw(GL_TRIANGLES, 0, 6);
            }

            ShaderManager::instance()->popShader();
        }
    }

    // What the last step reads: the blurred backdrop of this frame, or, for
    // the stand-in, the one of the last frame the window was blurred in
    // (on any screen), or a grey pixel if it never was.
    GLTexture *source = nullptr;
    if (live) {
        GLFramebuffer::popFramebuffer();
        source = renderInfo.textures[1].get();
    } else {
        if (renderInfo.textures.size() >= 2) {
            source = renderInfo.textures[1].get();
        } else {
            for (const auto &[view, other] : blurInfo.render) {
                if (other.textures.size() >= 2) {
                    source = other.textures[1].get();
                    break;
                }
            }
        }
        if (!source) {
            source = ensureFlatTexture();
        }
        if (!source) {
            vbo->unbindArrays();
            return;
        }
    }

    // blurred now: as see-through as the window; the stand-in is as opaque
    // as the window itself
    const float modulation = live ? opacity * opacity : opacity;
    const BorderRadius cornerRadius = w->window()->borderRadius();

    {
        ShaderManager::instance()->pushShader(m_onscreenPass.shader.get());

        QMatrix4x4 projectionMatrix = viewport.projectionMatrix();
        projectionMatrix.translate(scaledBackgroundRect.x(), scaledBackgroundRect.y());

        const QVector2D halfpixel(0.5 / source->width(), 0.5 / source->height());

        m_onscreenPass.shader->setUniform(m_onscreenPass.mvpMatrixLocation, projectionMatrix);
        m_onscreenPass.shader->setUniform(m_onscreenPass.halfpixelLocation, halfpixel);
        m_onscreenPass.shader->setUniform(m_onscreenPass.offsetLocation, float(m_offset));
        m_onscreenPass.shader->setUniform(m_onscreenPass.tintLocation, m_look.tint);
        m_onscreenPass.shader->setUniform(m_onscreenPass.tintStrengthLocation, m_look.tintStrength);
        m_onscreenPass.shader->setUniform(m_onscreenPass.lumRangeLocation, QVector2D(m_look.lumMin, m_look.lumMax));
        m_onscreenPass.shader->setUniform(m_onscreenPass.saturationLocation, m_look.saturation);
        m_onscreenPass.shader->setUniform(m_onscreenPass.opacityLocation, modulation);

        if (!cornerRadius.isNull()) {
            const RectF transformedRect = RectF{
                w->frameGeometry().x() + data.xTranslation(),
                w->frameGeometry().y() + data.yTranslation(),
                w->frameGeometry().width() * data.xScale(),
                w->frameGeometry().height() * data.yScale(),
            };
            const RectF nativeBox = transformedRect
                                        .scaled(viewport.scale())
                                        .rounded()
                                        .translated(-scaledBackgroundRect.topLeft());
            const BorderRadius nativeCornerRadius = cornerRadius.scaled(viewport.scale()).rounded();
            m_onscreenPass.shader->setUniform(m_onscreenPass.boxLocation, QVector4D(nativeBox.horizontalCenter(), nativeBox.verticalCenter(), nativeBox.width() * 0.5, nativeBox.height() * 0.5));
            m_onscreenPass.shader->setUniform(m_onscreenPass.cornerRadiusLocation, nativeCornerRadius.toVector());
            m_onscreenPass.shader->setUniform(m_onscreenPass.roundedLocation, 1.0f);
        } else {
            m_onscreenPass.shader->setUniform(m_onscreenPass.roundedLocation, 0.0f);
        }

        source->bind();

        // premultiplied: the corners and a see-through window blend in
        const bool blend = !cornerRadius.isNull() || modulation < 1.0;
        if (blend) {
            glEnable(GL_BLEND);
            glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        }

        vbo->draw(GL_TRIANGLES, 6, vertexCount);

        if (blend) {
            glDisable(GL_BLEND);
        }

        ShaderManager::instance()->popShader();
    }

    if (m_noiseStrength > 0) {
        // Apply an additive noise onto the blurred image. The noise is useful to mask banding
        // artifacts, which often happens due to the smooth color transitions in the blurred image.

        glEnable(GL_BLEND);
        if (opacity < 1.0) {
            glBlendFunc(GL_CONSTANT_ALPHA, GL_ONE);
        } else {
            glBlendFunc(GL_ONE, GL_ONE);
        }

        if (GLTexture *noiseTexture = ensureNoiseTexture()) {
            ShaderManager::instance()->pushShader(m_noisePass.shader.get());

            QMatrix4x4 projectionMatrix = viewport.projectionMatrix();
            projectionMatrix.translate(scaledBackgroundRect.x(), scaledBackgroundRect.y());

            m_noisePass.shader->setUniform(m_noisePass.mvpMatrixLocation, projectionMatrix);
            m_noisePass.shader->setUniform(m_noisePass.noiseTextureSizeLocation, QVector2D(noiseTexture->width(), noiseTexture->height()));

            noiseTexture->bind();

            vbo->draw(GL_TRIANGLES, 6, vertexCount);

            ShaderManager::instance()->popShader();
        }

        glDisable(GL_BLEND);
    }

    vbo->unbindArrays();
}

bool GlassEffect::isActive() const
{
    return m_valid && !effects->isScreenLocked();
}

bool GlassEffect::blocksDirectScanout() const
{
    return false;
}



// ---- the plate ----------------------------------------------------------------

bool GlassEffect::plateMode() const
{
    return effects->activeFullScreenEffect() || m_tabBoxOpen;
}

void GlassEffect::schedulePlates()
{
    m_plateTimer.start();
}

void GlassEffect::updatePlates()
{
    if (m_windows.empty()) {
        return;
    }
    effects->makeOpenGLContextCurrent();
    for (auto &[window, glass] : m_windows) {
        updatePlate(window, glass);
    }
}

// Thumbnails keep their last picture until the window reports damage; a
// plate that came or went is no damage of the window's own, so say it here.
static void thumbnailsStale(EffectWindow *w)
{
    if (Window *window = w->window()) {
        Q_EMIT window->damaged(window);
    }
}

void GlassEffect::updatePlate(EffectWindow *w, GlassWindowData &glass)
{
    RectF bounds;
    // a window an effect wants blurred keeps the real blur
    if (plateMode() && !w->isDesktop() && !w->isDeleted() && !w->data(WindowForceBlurRole).toBool()) {
        bounds = blurRegion(w).boundingRect();
    }
    if (bounds.isEmpty()) {
        if (glass.plate) {
            glass.plate.reset();
            thumbnailsStale(w);
        }
        return;
    }
    if (!glass.plate) {
        // below the window's frame and contents, above its shadow
        glass.plate = std::make_unique<ImageItem>(w->windowItem()->windowContainer());
        glass.plate->setZ(-1);
    }
    glass.plate->setGeometry(bounds);
    glass.plate->setImage(plateImage(w, glass, bounds));
    thumbnailsStale(w);
}

static QPainterPath roundedPath(const RectF &rect, const BorderRadius &radius)
{
    const QRectF r = rect;
    const qreal limit = std::min(r.width(), r.height()) / 2;
    const qreal tl = std::min(radius.topLeft(), limit), tr = std::min(radius.topRight(), limit);
    const qreal br = std::min(radius.bottomRight(), limit), bl = std::min(radius.bottomLeft(), limit);
    QPainterPath path;
    path.moveTo(r.left() + tl, r.top());
    path.lineTo(r.right() - tr, r.top());
    path.arcTo(r.right() - 2 * tr, r.top(), 2 * tr, 2 * tr, 90, -90);
    path.lineTo(r.right(), r.bottom() - br);
    path.arcTo(r.right() - 2 * br, r.bottom() - 2 * br, 2 * br, 2 * br, 0, -90);
    path.lineTo(r.left() + bl, r.bottom());
    path.arcTo(r.left(), r.bottom() - 2 * bl, 2 * bl, 2 * bl, 270, -90);
    path.lineTo(r.left(), r.top() + tl);
    path.arcTo(r.left(), r.top(), 2 * tl, 2 * tl, 180, -90);
    path.closeSubpath();
    return path;
}

// A picture of the glass for the plate: the window's last blurred backdrop
// in the glass colour (read back from the GPU once, small: it is blurred),
// or the plain glass colour for a window that was never blurred. Cut to
// the blur region and the window's rounded corners.
QImage GlassEffect::plateImage(EffectWindow *w, GlassWindowData &glass, const RectF &bounds)
{
    QImage picture;
    for (const auto &[view, render] : glass.render) {
        // only the usual 8 bit per channel can be read back as they are
        if (render.textures.size() >= 2 && render.textures[1]->internalFormat() == GL_RGBA8) {
            // the texture is stored bottom-up
            picture = render.textures[1]->toImage().flipped(Qt::Vertical);
            break;
        }
    }
    if (picture.isNull()) {
        picture = QImage(1, 1, QImage::Format_RGB32);
        picture.fill(qRgb(128, 128, 128));
    }
    if (picture.width() > 256) {
        picture = picture.scaledToWidth(256, Qt::SmoothTransformation);
    }
    picture = picture.convertToFormat(QImage::Format_RGB32);
    for (int y = 0; y < picture.height(); ++y) {
        QRgb *line = reinterpret_cast<QRgb *>(picture.scanLine(y));
        for (int x = 0; x < picture.width(); ++x) {
            line[x] = ReBreezeGlass::apply(m_look, line[x]);
        }
    }

    // the shape: nothing to cut for one rectangle with square corners
    const RegionF region = blurRegion(w);
    const BorderRadius radius = w->window()->borderRadius();
    if (region.rects().size() == 1 && radius.isNull()) {
        return picture;
    }
    const QSize size = (QSizeF(bounds.width(), bounds.height()) / 2).toSize().expandedTo(QSize(1, 1));
    const qreal sx = size.width() / bounds.width(), sy = size.height() / bounds.height();
    QImage shaped(size, QImage::Format_ARGB32_Premultiplied);
    shaped.fill(Qt::transparent);
    QPainterPath clip;
    for (const RectF &rect : region.rects()) {
        clip.addRect(QRectF(rect).translated(-bounds.x(), -bounds.y()));
    }
    clip = clip.simplified();
    if (!radius.isNull()) {
        const RectF frame(0, 0, w->frameGeometry().width(), w->frameGeometry().height());
        clip = clip.intersected(roundedPath(frame, radius).translated(-bounds.x(), -bounds.y()));
    }
    QPainter painter(&shaped);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setRenderHint(QPainter::SmoothPixmapTransform);
    painter.scale(sx, sy);
    painter.setClipPath(clip);
    painter.drawImage(QRectF(0, 0, bounds.width(), bounds.height()), picture);
    painter.end();
    return shaped;
}

} // namespace KWin

#include "moc_glass.cpp"
