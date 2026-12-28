/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "paster.h"

#include "fake-input-client-protocol.h"

#include <QGuiApplication>

#include <cstring>
#include <linux/input-event-codes.h>
#include <wayland-client.h>

namespace
{
struct Found {
    uint32_t name = 0;
    uint32_t version = 0;
};
void global(void *data, wl_registry *, uint32_t name, const char *interface, uint32_t version)
{
    if (std::strcmp(interface, org_kde_kwin_fake_input_interface.name) == 0) *static_cast<Found *>(data) = {name, version};
}
void globalRemove(void *, wl_registry *, uint32_t)
{
}
const wl_registry_listener registryListener = {global, globalRemove};
}

Paster::Paster(QObject *parent)
    : QObject(parent)
{
    auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
    if (!wayland || !wayland->display()) return;
    wl_display *display = wayland->display();
    // a queue of our own: Qt's events are not touched while we wait
    m_queue = wl_display_create_queue(display);
    auto *wrapper = static_cast<wl_display *>(wl_proxy_create_wrapper(display));
    wl_proxy_set_queue(reinterpret_cast<wl_proxy *>(wrapper), m_queue);
    wl_registry *registry = wl_display_get_registry(wrapper);
    wl_proxy_wrapper_destroy(wrapper);
    Found found;
    wl_registry_add_listener(registry, &registryListener, &found);
    wl_display_roundtrip_queue(display, m_queue);
    // keyboard_key is there since version 4
    if (found.version >= 4) {
        m_input = static_cast<org_kde_kwin_fake_input *>(
            wl_registry_bind(registry, found.name, &org_kde_kwin_fake_input_interface, qMin<uint32_t>(found.version, 4)));
        org_kde_kwin_fake_input_authenticate(m_input, "ReBreeze Clipboard", "paste the chosen entry into the focused window");
        wl_display_roundtrip_queue(display, m_queue);
    }
    wl_registry_destroy(registry);
}

Paster::~Paster()
{
    if (m_input) wl_proxy_destroy(reinterpret_cast<wl_proxy *>(m_input));
    if (m_queue) wl_event_queue_destroy(m_queue);
}

void Paster::flush()
{
    if (auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>()) wl_display_flush(wayland->display());
}

bool Paster::paste(Keys keys)
{
    if (!m_input) return false;
    const uint32_t modifier = keys == CtrlV ? KEY_LEFTCTRL : KEY_LEFTSHIFT;
    const uint32_t key = keys == CtrlV ? KEY_V : KEY_INSERT;
    org_kde_kwin_fake_input_keyboard_key(m_input, modifier, WL_KEYBOARD_KEY_STATE_PRESSED);
    org_kde_kwin_fake_input_keyboard_key(m_input, key, WL_KEYBOARD_KEY_STATE_PRESSED);
    org_kde_kwin_fake_input_keyboard_key(m_input, key, WL_KEYBOARD_KEY_STATE_RELEASED);
    org_kde_kwin_fake_input_keyboard_key(m_input, modifier, WL_KEYBOARD_KEY_STATE_RELEASED);
    flush();
    return true;
}

#ifdef REBREEZE_TEST_HOOKS
void Paster::movePointer(qreal x, qreal y)
{
    if (!m_input) return;
    org_kde_kwin_fake_input_pointer_motion_absolute(m_input, wl_fixed_from_double(x), wl_fixed_from_double(y));
    flush();
}
void Paster::click()
{
    if (!m_input) return;
    org_kde_kwin_fake_input_button(m_input, BTN_LEFT, WL_POINTER_BUTTON_STATE_PRESSED);
    org_kde_kwin_fake_input_button(m_input, BTN_LEFT, WL_POINTER_BUTTON_STATE_RELEASED);
    flush();
}
void Paster::key(uint code, bool pressed)
{
    if (!m_input) return;
    org_kde_kwin_fake_input_keyboard_key(m_input, code, pressed ? WL_KEYBOARD_KEY_STATE_PRESSED : WL_KEYBOARD_KEY_STATE_RELEASED);
    flush();
}
#endif
