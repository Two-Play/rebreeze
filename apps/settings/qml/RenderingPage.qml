/*
    Own page "Rendering": everything of KDE's module "Plasma renderer"
    (kcm_qtquicksettings) – how Qt Quick apps and Plasma draw: the
    graphics backend, the render loop and forcing the OpenGL core profile.
    kdeglobals [QtQuickRendererSettings] like in KDE; apps read it when
    they start.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "apps"
    title: i18n("Rendering")

    readonly property string group: "QtQuickRendererSettings"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kdeglobals", group, key, fallback);
    }
    // the automatic choice is the default: remove the key like KDE does
    function set(key, value, automatic) {
        if (value === automatic) Sys.reset("kdeglobals", group, key);
        else Sys.write("kdeglobals", group, key, value);
    }

    Notice {
        type: "warning"
        text: i18n("These settings can break the desktop. Only change them if you know what you are doing. Apps use them the next time they start.")
    }

    SectionLabel { text: i18n("Drawing") }
    ComboCard {
        iconName: "video-display"
        title: i18n("Graphics backend")
        model: [
            { value: "automaticbackend", text: i18n("Automatic") },
            { value: "opengl", text: i18n("OpenGL") },
            { value: "vulkan", text: i18n("Vulkan") },
            { value: "software", text: i18n("Software") }
        ]
        value: String(page.get("SceneGraphBackend", "automaticbackend"))
        onActivated: v => page.set("SceneGraphBackend", v, "automaticbackend")
    }
    ComboCard {
        iconName: "view-refresh"
        title: i18n("Render loop")
        subtitle: i18n("Threaded draws in a separate thread")
        model: [
            { value: "automaticloop", text: i18n("Automatic") },
            { value: "basic", text: i18n("Basic") },
            { value: "threaded", text: i18n("Threaded") }
        ]
        value: String(page.get("RenderLoop", "automaticloop"))
        onActivated: v => page.set("RenderLoop", v, "automaticloop")
    }
    SwitchCard {
        iconName: "preferences-system"
        title: i18n("Force the OpenGL core profile")
        subtitle: i18n("Only for drivers that need it")
        isOn: page.get("ForceGlCoreProfile", false) === true
        onSwitched: on => { if (on) Sys.write("kdeglobals", page.group, "ForceGlCoreProfile", true); else Sys.reset("kdeglobals", page.group, "ForceGlCoreProfile"); }
    }
}
