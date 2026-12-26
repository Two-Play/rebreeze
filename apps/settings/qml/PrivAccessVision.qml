/*
    "Vision" part of the Accessibility page: text and pointer size, shake
    to find the pointer, zoom or a magnifier glass, inverted colours,
    colour filters and animations. All of it are KWin effects, kept in
    kwinrc like in the KDE module and switched on and off over D-Bus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: part
    required property var page
    spacing: 4
    Layout.fillWidth: true

    readonly property string cursorTheme: page.get("kcminputrc", "Mouse", "cursorTheme", "breeze_cursors")
    readonly property int cursorSize: page.get("kcminputrc", "Mouse", "cursorSize", 24)
    // full-screen zoom and the magnifier glass exclude each other
    readonly property bool zoomOn: page.effectOn("zoom")
    readonly property bool magnifierOn: page.effectOn("magnifier")
    function zoomKey(key, fallback) { return page.get("kwinrc", "Effect-zoom", key, fallback); }
    // the zoom factor is shared: both effects read their own copy
    function setZoomFactor(v) {
        Sys.write("kwinrc", "Effect-magnifier", "ZoomFactor", v);
        page.setEffectKey("zoom", "ZoomFactor", v);
        if (magnifierOn) page.reconfigureEffect("magnifier");
    }

    SectionLabel { first: true; text: i18n("Vision") }
    SettingCard {
        iconName: "format-font-size-more"
        title: i18n("Text size")
        subtitle: i18n("Make text bigger everywhere")
        onClicked: part.page.moduleClicked("@fonts")
    }
    ComboCard {
        iconName: "input-mouse"
        title: i18n("Pointer size")
        model: [
            { value: 24, text: i18n("Normal") },
            { value: 32, text: i18n("Large") },
            { value: 48, text: i18n("Larger") },
            { value: 64, text: i18n("Huge") }
        ].concat([24, 32, 48, 64].indexOf(part.cursorSize) < 0 ? [{ value: part.cursorSize, text: i18n("%1 px", part.cursorSize) }] : [])
        value: part.cursorSize
        onActivated: v => { Sys.run("plasma-apply-cursortheme", ["--size", String(v), part.cursorTheme]); Sys.write("kcminputrc", "Mouse", "cursorSize", v); }
    }
    ExpanderCard {
        iconName: "edit-find"
        title: i18n("Shake to find the pointer")
        subtitle: i18n("The pointer grows for a moment when you shake the mouse")
        switchable: true
        isOn: part.page.effectOn("shakecursor")
        onSwitched: on => part.page.setEffect("shakecursor", on)
        SliderCard {
            title: i18n("How much it grows")
            enabled: part.page.effectOn("shakecursor")
            from: 2; to: 10; stepSize: 1
            value: Number(part.page.get("kwinrc", "Effect-shakecursor", "Magnification", 3))
            valueText: i18nc("pointer magnification, e.g. 3×", "%1×", value)
            onChanged: v => part.page.setEffectKey("shakecursor", "Magnification", v)
        }
    }

    // ---- Zoom -------------------------------------------------------------
    ExpanderCard {
        id: zoomCard
        iconName: "zoom-in"
        title: i18n("Zoom")
        subtitle: i18n("Meta + = and Meta + − enlarge the whole screen")
        switchable: true
        isOn: part.zoomOn
        onSwitched: on => {
            if (on && part.magnifierOn) part.page.setEffect("magnifier", false);
            part.page.setEffect("zoom", on);
        }
        SliderCard {
            title: i18n("Zoom step")
            subtitle: i18n("How much each press enlarges")
            from: 1.05; to: 4; stepSize: 0.05
            value: Number(part.zoomKey("ZoomFactor", 1.2))
            valueText: Number(value).toLocaleString(Qt.locale(), "f", 2) + "×"
            onChanged: v => part.setZoomFactor(Math.round(v * 100) / 100)
        }
        ComboCard {
            title: i18n("Follow the pointer")
            comboWidth: Kirigami.Units.gridUnit * 14
            model: [
                { value: 0, text: i18n("Move along with the pointer") },
                { value: 1, text: i18n("Keep the pointer in the middle") },
                { value: 4, text: i18n("Always keep it in the middle") },
                { value: 2, text: i18n("Push at the screen edges") },
                { value: 3, text: i18n("Do not follow") }
            ]
            value: Number(part.zoomKey("MouseTracking", 0))
            onActivated: v => part.page.setEffectKey("zoom", "MouseTracking", v)
        }
        SwitchCard {
            title: i18n("Follow the text cursor")
            subtitle: i18n("The zoomed area moves to where you type")
            isOn: part.zoomKey("EnableTextCaretTracking", false) === true
            onSwitched: on => part.page.setEffectKey("zoom", "EnableTextCaretTracking", on)
        }
        SwitchCard {
            title: i18n("Sharpen what is zoomed")
            subtitle: i18n("Smoother edges instead of big square pixels")
            isOn: part.zoomKey("UsePatternUpscaler", true) === true
            onSwitched: on => part.page.setEffectKey("zoom", "UsePatternUpscaler", on)
        }
        SpinCard {
            title: i18n("Show a pixel grid from")
            subtitle: i18n("Zoom level at which lines between the pixels appear")
            from: 0; to: 100
            value: Math.round(Number(part.zoomKey("PixelGridZoom", 15)))
            suffix: "×"
            onChanged: v => part.page.setEffectKey("zoom", "PixelGridZoom", v)
        }
    }
    ExpanderCard {
        iconName: "zoom-select"
        title: i18n("Magnifier glass")
        subtitle: i18n("Enlarge only a box around the pointer")
        switchable: true
        isOn: part.magnifierOn
        onSwitched: on => {
            if (on && part.zoomOn) part.page.setEffect("zoom", false);
            part.page.setEffect("magnifier", on);
        }
        SpinCard {
            title: i18n("Width")
            from: 100; to: 2000; stepSize: 10
            suffix: " px"
            value: Number(part.page.get("kwinrc", "Effect-magnifier", "Width", 200))
            onChanged: v => part.page.setEffectKey("magnifier", "Width", v)
        }
        SpinCard {
            title: i18n("Height")
            from: 100; to: 2000; stepSize: 10
            suffix: " px"
            value: Number(part.page.get("kwinrc", "Effect-magnifier", "Height", 200))
            onChanged: v => part.page.setEffectKey("magnifier", "Height", v)
        }
        SliderCard {
            title: i18n("Zoom step")
            from: 1.05; to: 4; stepSize: 0.05
            value: Number(part.zoomKey("ZoomFactor", 1.2))
            valueText: Number(value).toLocaleString(Qt.locale(), "f", 2) + "×"
            onChanged: v => part.setZoomFactor(Math.round(v * 100) / 100)
        }
    }
    ComboCard {
        visible: part.zoomOn || part.magnifierOn
        iconName: "input-mouse-click-middle"
        title: i18n("Zoom by scrolling while holding")
        comboWidth: Kirigami.Units.gridUnit * 10
        model: [
            { value: "Meta+Control", text: i18n("Meta + Ctrl") },
            { value: "Meta", text: i18n("Meta") },
            { value: "Meta+Alt", text: i18n("Meta + Alt") },
            { value: "Control+Alt", text: i18n("Ctrl + Alt") },
            { value: "Meta+Shift", text: i18n("Meta + Shift") },
            { value: "", text: i18n("Off") }
        ]
        value: String(part.zoomKey("PointerAxisGestureModifiers", "Meta+Control"))
        onActivated: v => part.page.setEffectKey("zoom", "PointerAxisGestureModifiers", v)
    }
    SettingCard {
        visible: part.zoomOn || part.magnifierOn
        iconName: "preferences-desktop-keyboard-shortcut"
        title: i18n("Zoom shortcuts")
        subtitle: i18n("Keys for zooming in and out and moving the zoomed area")
        onClicked: part.page.moduleClicked("@shortcuts")
    }

    // ---- Colours ----------------------------------------------------------
    SwitchCard {
        iconName: "color-mode-invert-image"
        title: i18n("Invert colours")
        subtitle: i18n("Meta + Ctrl + I inverts the screen, Meta + Ctrl + U one window")
        isOn: part.page.effectOn("invert")
        onSwitched: on => part.page.setEffect("invert", on)
    }
    SwitchCard {
        iconName: "color-picker"
        title: i18n("Colour filters")
        subtitle: i18n("Tell colours apart more easily")
        isOn: part.page.effectOn("colorblindnesscorrection")
        onSwitched: on => part.page.setEffect("colorblindnesscorrection", on)
    }
    ComboCard {
        visible: part.page.effectOn("colorblindnesscorrection")
        iconName: "view-filter"
        title: i18n("Filter")
        subtitle: i18n("Colours that are hard to tell apart")
        model: [
            { value: 0, text: i18n("Red and purple (protanopia)") },
            { value: 1, text: i18n("Green and purple (deuteranopia)") },
            { value: 2, text: i18n("Yellow, green and purple (tritanopia)") },
            { value: 3, text: i18n("All colours (greyscale)") }
        ]
        comboWidth: Kirigami.Units.gridUnit * 16
        value: Number(part.page.get("kwinrc", "Effect-colorblindnesscorrection", "Mode", 0))
        onActivated: v => part.page.setEffectKey("colorblindnesscorrection", "Mode", v)
    }
    SliderCard {
        visible: part.page.effectOn("colorblindnesscorrection")
        iconName: "contrast"
        title: i18n("Filter strength")
        from: 0.05; to: 1; stepSize: 0.05
        fromText: i18n("Mild")
        toText: i18n("Strong")
        value: Number(part.page.get("kwinrc", "Effect-colorblindnesscorrection", "Intensity", 1.0))
        onChanged: v => part.page.setEffectKey("colorblindnesscorrection", "Intensity", Math.round(v * 100) / 100)
    }
    SwitchCard {
        iconName: "transform-move"
        title: i18n("Animations")
        subtitle: i18n("Windows and menus move smoothly")
        isOn: Number(part.page.get("kdeglobals", "KDE", "AnimationDurationFactor", 1)) > 0
        onSwitched: on => {
            if (on) Sys.reset("kdeglobals", "KDE", "AnimationDurationFactor");
            else Sys.write("kdeglobals", "KDE", "AnimationDurationFactor", 0);
            Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
        }
    }
}
