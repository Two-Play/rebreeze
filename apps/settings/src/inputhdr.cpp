/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "inputhdr.h"
#include "registry.h"

#include <QByteArray>
#include <QGuiApplication>
#include <QWindow>

#include <dlfcn.h>
#include <wayland-util.h>

REBREEZE_SINGLETON(InputHdr)

namespace
{
// ---- libwayland-client, looked up at run time ---------------------------
struct Wl {
    void *(*marshal)(void *proxy, uint32_t opcode, const wl_interface *iface, uint32_t version, uint32_t flags, ...) = nullptr;
    int (*addListener)(void *proxy, void (**listener)(void), void *data) = nullptr;
    void *(*createWrapper)(void *proxy) = nullptr;
    void (*wrapperDestroy)(void *wrapper) = nullptr;
    void (*setQueue)(void *proxy, void *queue) = nullptr;
    void *(*createQueue)(void *display) = nullptr;
    void (*queueDestroy)(void *queue) = nullptr;
    int (*roundtripQueue)(void *display, void *queue) = nullptr;
    int (*flush)(void *display) = nullptr;
    uint32_t (*version)(void *proxy) = nullptr;
    const wl_interface *registry = nullptr;
    bool load()
    {
        // already loaded by Qt's Wayland plugin, but not into the global
        // symbol table: open it again (without loading anything new)
        void *lib = dlopen("libwayland-client.so.0", RTLD_NOW | RTLD_NOLOAD);
        if (!lib)
            return false;
        auto get = [lib](const char *name) {
            return dlsym(lib, name);
        };
        marshal = reinterpret_cast<decltype(marshal)>(get("wl_proxy_marshal_flags"));
        addListener = reinterpret_cast<decltype(addListener)>(get("wl_proxy_add_listener"));
        createWrapper = reinterpret_cast<decltype(createWrapper)>(get("wl_proxy_create_wrapper"));
        wrapperDestroy = reinterpret_cast<decltype(wrapperDestroy)>(get("wl_proxy_wrapper_destroy"));
        setQueue = reinterpret_cast<decltype(setQueue)>(get("wl_proxy_set_queue"));
        createQueue = reinterpret_cast<decltype(createQueue)>(get("wl_display_create_queue"));
        queueDestroy = reinterpret_cast<decltype(queueDestroy)>(get("wl_event_queue_destroy"));
        roundtripQueue = reinterpret_cast<decltype(roundtripQueue)>(get("wl_display_roundtrip_queue"));
        flush = reinterpret_cast<decltype(flush)>(get("wl_display_flush"));
        version = reinterpret_cast<decltype(version)>(get("wl_proxy_get_version"));
        registry = static_cast<const wl_interface *>(get("wl_registry_interface"));
        return marshal && addListener && createWrapper && wrapperDestroy && setQueue && createQueue && queueDestroy && roundtripQueue && flush && version
            && registry;
    }
} wl;
constexpr uint32_t destroyFlag = 1; // WL_MARSHAL_FLAG_DESTROY

// ---- wp_color_management_v1 (version 1 of each interface) ---------------
// requests and events in protocol order; only the opcodes used here matter
// for sending, the events for receiving
const wl_interface *none[8] = {};
extern const wl_interface descInterface;
extern const wl_interface creatorInterface;
extern const wl_interface cmSurfaceInterface;
const wl_interface stubOutput{"wp_color_management_output_v1", 1, 0, nullptr, 0, nullptr};
const wl_interface stubFeedback{"wp_color_management_surface_feedback_v1", 1, 0, nullptr, 0, nullptr};
const wl_interface stubIcc{"wp_image_description_creator_icc_v1", 1, 0, nullptr, 0, nullptr};
const wl_interface stubInfo{"wp_image_description_info_v1", 1, 0, nullptr, 0, nullptr};

const wl_interface *getOutputTypes[] = {&stubOutput, nullptr};
const wl_interface *getSurfaceTypes[] = {&cmSurfaceInterface, nullptr};
const wl_interface *getFeedbackTypes[] = {&stubFeedback, nullptr};
const wl_interface *iccTypes[] = {&stubIcc};
const wl_interface *creatorTypes[] = {&creatorInterface};
const wl_interface *descTypes[] = {&descInterface};
const wl_interface *infoTypes[] = {&stubInfo};

const wl_message managerRequests[] = {
    {"destroy", "", none},
    {"get_output", "no", getOutputTypes},
    {"get_surface", "no", getSurfaceTypes},
    {"get_surface_feedback", "no", getFeedbackTypes},
    {"create_icc_creator", "n", iccTypes},
    {"create_parametric_creator", "n", creatorTypes},
    {"create_windows_scrgb", "n", descTypes},
};
const wl_message managerEvents[] = {
    {"supported_intent", "u", none},
    {"supported_feature", "u", none},
    {"supported_tf_named", "u", none},
    {"supported_primaries_named", "u", none},
    {"done", "", none},
};
const wl_interface managerInterface{"wp_color_manager_v1", 1, 7, managerRequests, 5, managerEvents};

const wl_message cmSurfaceRequests[] = {
    {"destroy", "", none},
    {"set_image_description", "ou", none},
    {"unset_image_description", "", none},
};
const wl_interface cmSurfaceInterface{"wp_color_management_surface_v1", 1, 3, cmSurfaceRequests, 0, nullptr};

const wl_message creatorRequests[] = {
    {"create", "n", descTypes},
    {"set_tf_named", "u", none},
    {"set_tf_power", "u", none},
    {"set_primaries_named", "u", none},
    {"set_primaries", "iiiiiiii", none},
    {"set_luminances", "uuu", none},
    {"set_mastering_display_primaries", "iiiiiiii", none},
    {"set_mastering_luminance", "uu", none},
    {"set_max_cll", "u", none},
    {"set_max_fall", "u", none},
};
const wl_interface creatorInterface{"wp_image_description_creator_params_v1", 1, 10, creatorRequests, 0, nullptr};

const wl_message descRequests[] = {
    {"destroy", "", none},
    {"get_information", "n", infoTypes},
};
const wl_message descEvents[] = {
    {"failed", "us", none},
    {"ready", "u", none},
};
const wl_interface descInterface{"wp_image_description_v1", 1, 2, descRequests, 2, descEvents};

// protocol values
constexpr uint featureSetLuminances = 4;
constexpr uint featureMasteringPrimaries = 5;
constexpr uint tfExtLinear = 5;
constexpr uint primariesSrgb = 1;
constexpr uint intentPerceptual = 0;
constexpr uint intentRelative = 1;
constexpr uint intentRelativeBpc = 4;

// ---- listeners ------------------------------------------------------------
void onGlobal(void *data, void *registry, uint32_t name, const char *interface, uint32_t)
{
    auto manager = static_cast<void **>(data);
    if (qstrcmp(interface, managerInterface.name) == 0 && !*manager)
        *manager = wl.marshal(registry, 0, &managerInterface, 1, 0, name, managerInterface.name, 1u, nullptr);
}
void onGlobalRemove(void *, void *, uint32_t)
{
}
void (*registryListener[])(void) = {reinterpret_cast<void (*)(void)>(&onGlobal), reinterpret_cast<void (*)(void)>(&onGlobalRemove)};

void onIntent(void *data, void *, uint32_t v)
{
    static_cast<InputHdr *>(data)->addSupported(0, v);
}
void onFeature(void *data, void *, uint32_t v)
{
    static_cast<InputHdr *>(data)->addSupported(1, v);
}
void onTf(void *data, void *, uint32_t v)
{
    static_cast<InputHdr *>(data)->addSupported(2, v);
}
void onPrimaries(void *data, void *, uint32_t v)
{
    static_cast<InputHdr *>(data)->addSupported(3, v);
}
void onDone(void *, void *)
{
}
void (*managerListener[])(void) = {
    reinterpret_cast<void (*)(void)>(&onIntent),
    reinterpret_cast<void (*)(void)>(&onFeature),
    reinterpret_cast<void (*)(void)>(&onTf),
    reinterpret_cast<void (*)(void)>(&onPrimaries),
    reinterpret_cast<void (*)(void)>(&onDone),
};

void onFailed(void *data, void *desc, uint32_t, const char *)
{
    static_cast<InputHdr *>(data)->descriptionDone(desc, false);
}
void onReady(void *data, void *desc, uint32_t)
{
    static_cast<InputHdr *>(data)->descriptionDone(desc, true);
}
void (*descListener[])(void) = {reinterpret_cast<void (*)(void)>(&onFailed), reinterpret_cast<void (*)(void)>(&onReady)};

void *display()
{
    auto app = qGuiApp ? qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>() : nullptr;
    return app ? static_cast<void *>(app->display()) : nullptr;
}

// the wl_surface of a window, from Qt's Wayland plugin
void *surfaceOf(QWindow *window)
{
    using Resource = void *(*)(void *self, const QByteArray &resource, QWindow *window);
    static const auto resource = [] {
        void *lib = dlopen("libQt6WaylandClient.so.6", RTLD_NOW | RTLD_NOLOAD);
        return lib ? reinterpret_cast<Resource>(dlsym(lib, "_ZN15QtWaylandClient23QWaylandNativeInterface23nativeResourceForWindowERK10QByteArrayP7QWindow"))
                   : nullptr;
    }();
    auto native = QGuiApplication::platformNativeInterface();
    if (!resource || !native || !window || !window->handle())
        return nullptr;
    return resource(native, QByteArrayLiteral("surface"), window);
}
}

InputHdr::InputHdr(QObject *parent)
    : QObject(parent)
{
}

InputHdr::~InputHdr()
{
    if (!m_ok)
        return;
    for (auto &s : m_surfaces)
        drop(s);
    wl.marshal(m_manager, 0, nullptr, 1, destroyFlag);
    wl.flush(display());
}

void InputHdr::addSupported(int what, uint value)
{
    (what == 0 ? m_intents : what == 1 ? m_features : what == 2 ? m_tfs : m_primaries).append(value);
}

void InputHdr::descriptionDone(void *description, bool ready)
{
    m_pending[description] = ready ? 1 : 2;
}

bool InputHdr::available()
{
    if (!m_tried) {
        m_tried = true;
        m_ok = init();
    }
    return m_ok;
}

QString InputHdr::status()
{
    available();
    return m_status;
}

bool InputHdr::init()
{
    if (QGuiApplication::platformName() != QLatin1String("wayland")) {
        m_status = QStringLiteral("not on Wayland");
        return false;
    }
    if (!wl.load()) {
        m_status = QStringLiteral("libwayland-client functions not found");
        return false;
    }
    void *dpy = display();
    if (!dpy) {
        m_status = QStringLiteral("no Wayland display");
        return false;
    }
    // an own event queue: the answers are read here, not by Qt
    m_queue = wl.createQueue(dpy);
    m_displayWrapper = wl.createWrapper(dpy);
    wl.setQueue(m_displayWrapper, m_queue);
    m_registry = wl.marshal(m_displayWrapper, 1, wl.registry, wl.version(m_displayWrapper), 0, nullptr);
    wl.addListener(m_registry, registryListener, &m_manager);
    wl.roundtripQueue(dpy, m_queue);
    if (!m_manager) {
        m_status = QStringLiteral("the compositor has no wp_color_manager_v1");
        return false;
    }
    wl.addListener(m_manager, managerListener, this);
    wl.roundtripQueue(dpy, m_queue);
    const bool ok = m_features.contains(featureSetLuminances) && m_tfs.contains(tfExtLinear) && m_primaries.contains(primariesSrgb);
    QStringList list;
    for (uint v : std::as_const(m_features))
        list << QString::number(v);
    QStringList tfs;
    for (uint v : std::as_const(m_tfs))
        tfs << QString::number(v);
    m_status = ok ? QStringLiteral("ok") : QStringLiteral("missing parts: features %1, transfer functions %2").arg(list.join(u','), tfs.join(u','));
    return ok;
}

void InputHdr::drop(Surface &s)
{
    if (s.description)
        wl.marshal(s.description, 0, nullptr, 1, destroyFlag);
    if (s.cmSurface)
        wl.marshal(s.cmSurface, 0, nullptr, 1, destroyFlag);
    s = Surface();
}

bool InputHdr::setLinear(QWindow *window, int refNits, int maxNits)
{
    if (!available() || !window || refNits <= 0 || maxNits <= 0)
        return false;
    void *dpy = display();
    void *wlSurface = surfaceOf(window);
    if (!wlSurface)
        return false;
    if (!m_surfaces.contains(window))
        connect(window, &QObject::destroyed, this, [this, window] {
            auto s = m_surfaces.take(window);
            drop(s);
        });
    Surface &s = m_surfaces[window];
    // Qt made a new surface for the window (hidden and shown again)
    if (s.wlSurface != wlSurface) {
        drop(s);
        s.wlSurface = wlSurface;
    }
    if (!s.cmSurface)
        s.cmSurface = wl.marshal(m_manager, 2, &cmSurfaceInterface, 1, 0, nullptr, wlSurface);

    void *creator = wl.marshal(m_manager, 5, &creatorInterface, 1, 0, nullptr);
    wl.marshal(creator, 3, nullptr, 1, 0, primariesSrgb);
    wl.marshal(creator, 1, nullptr, 1, 0, tfExtLinear);
    wl.marshal(creator, 5, nullptr, 1, 0, 0u, uint(maxNits), uint(refNits));
    if (m_features.contains(featureMasteringPrimaries))
        wl.marshal(creator, 7, nullptr, 1, 0, 0u, uint(maxNits));
    void *description = wl.marshal(creator, 0, &descInterface, 1, destroyFlag, nullptr);
    m_pending[description] = 0;
    wl.addListener(description, descListener, this);
    for (int i = 0; i < 20 && m_pending.value(description) == 0; ++i)
        if (wl.roundtripQueue(dpy, m_queue) < 0)
            break;
    const bool ready = m_pending.take(description) == 1;
    if (!ready) {
        wl.marshal(description, 0, nullptr, 1, destroyFlag);
        wl.flush(dpy);
        return false;
    }
    // clip what the screen cannot show instead of compressing everything:
    // the calibration depends on seeing where the screen stops
    const uint intent = m_intents.contains(intentRelativeBpc) ? intentRelativeBpc : m_intents.contains(intentRelative) ? intentRelative : intentPerceptual;
    wl.marshal(s.cmSurface, 1, nullptr, 1, 0, description, intent);
    if (s.description)
        wl.marshal(s.description, 0, nullptr, 1, destroyFlag);
    s.description = description;
    wl.flush(dpy);
    window->requestUpdate();
    return true;
}

void InputHdr::unset(QWindow *window)
{
    if (!m_ok || !m_surfaces.contains(window))
        return;
    auto s = m_surfaces.take(window);
    drop(s);
    wl.flush(display());
    window->requestUpdate();
}
