/*
    Own page "Accessibility": seeing (pointer size, zoom, colour filters,
    animations), hearing (flash on alerts) and the keyboard aids (sticky,
    slow and bounce keys, mouse keys). The effects are KWin's, switched on
    and off over D-Bus and kept in kwinrc; the keyboard aids live in
    kaccessrc like in the KDE module.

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
    area: "accessibility"
    title: i18n("Accessibility")

    readonly property var loaded: {
        Sys.revision;
        return Sys.prop("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "loadedEffects") || [];
    }
    function effectOn(name) {
        return loaded.indexOf(name) >= 0;
    }
    function setEffect(name, on) {
        Sys.write("kwinrc", "Plugins", name + "Enabled", on);
        Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", on ? "loadEffect" : "unloadEffect", [name]);
        Sys.touch();
    }
    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    function setAccess(group, key, value) {
        Sys.write("kaccessrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    readonly property string cursorTheme: get("kcminputrc", "Mouse", "cursorTheme", "breeze_cursors")
    readonly property int cursorSize: get("kcminputrc", "Mouse", "cursorSize", 24)

    // ---- Vision --------------------------------------------------------
    SectionLabel { first: true; text: i18n("Vision") }
    SettingCard {
        iconName: "format-font-size-more"
        title: i18n("Text size")
        subtitle: i18n("Make text bigger everywhere")
        onClicked: page.moduleClicked("@fonts")
    }
    ComboCard {
        iconName: "input-mouse"
        title: i18n("Pointer size")
        model: [
            { value: 24, text: i18n("Normal") },
            { value: 32, text: i18n("Large") },
            { value: 48, text: i18n("Larger") },
            { value: 64, text: i18n("Huge") }
        ]
        value: page.cursorSize
        onActivated: v => { Sys.run("plasma-apply-cursortheme", ["--size", String(v), page.cursorTheme]); Sys.write("kcminputrc", "Mouse", "cursorSize", v); }
    }
    SwitchCard {
        iconName: "edit-find"
        title: i18n("Shake to find the pointer")
        subtitle: i18n("The pointer grows for a moment when you shake the mouse")
        isOn: page.effectOn("shakecursor")
        onSwitched: on => page.setEffect("shakecursor", on)
    }
    SwitchCard {
        iconName: "zoom-in"
        title: i18n("Zoom")
        subtitle: i18n("Meta + = and Meta + − enlarge the screen around the pointer")
        isOn: page.effectOn("zoom")
        onSwitched: on => page.setEffect("zoom", on)
    }
    SwitchCard {
        iconName: "color-mode-invert-image"
        title: i18n("Invert colours")
        subtitle: i18n("Meta + Ctrl + I inverts the screen, Meta + Ctrl + U one window")
        isOn: page.effectOn("invert")
        onSwitched: on => page.setEffect("invert", on)
    }
    SwitchCard {
        iconName: "color-picker"
        title: i18n("Colour filters")
        subtitle: i18n("Tell colours apart more easily")
        isOn: page.effectOn("colorblindnesscorrection")
        onSwitched: on => page.setEffect("colorblindnesscorrection", on)
    }
    ComboCard {
        visible: page.effectOn("colorblindnesscorrection")
        iconName: "view-filter"
        title: i18n("Filter")
        model: [
            { value: 0, text: i18n("Red-weak (protanopia)") },
            { value: 1, text: i18n("Green-weak (deuteranopia)") },
            { value: 2, text: i18n("Blue-yellow (tritanopia)") }
        ]
        comboWidth: Kirigami.Units.gridUnit * 14
        value: page.get("kwinrc", "Effect-colorblindnesscorrection", "Mode", 0)
        onActivated: v => {
            Sys.write("kwinrc", "Effect-colorblindnesscorrection", "Mode", v);
            Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", ["colorblindnesscorrection"]);
        }
    }
    SwitchCard {
        iconName: "transform-move"
        title: i18n("Animations")
        subtitle: i18n("Windows and menus move smoothly")
        isOn: Number(page.get("kdeglobals", "KDE", "AnimationDurationFactor", 1)) > 0
        onSwitched: on => {
            if (on) Sys.reset("kdeglobals", "KDE", "AnimationDurationFactor");
            else Sys.write("kdeglobals", "KDE", "AnimationDurationFactor", 0);
            Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
        }
    }

    // ---- Hearing -------------------------------------------------------
    SectionLabel { text: i18n("Hearing") }
    SwitchCard {
        iconName: "notifications"
        title: i18n("Flash the screen for alerts")
        subtitle: i18n("A visible signal instead of only the system bell")
        isOn: page.get("kaccessrc", "Bell", "VisibleBell", false) === true
        onSwitched: on => page.setAccess("Bell", "VisibleBell", on)
    }

    // ---- Keyboard and mouse --------------------------------------------
    SectionLabel { text: i18n("Keyboard and mouse") }
    SwitchCard {
        iconName: "input-keyboard"
        title: i18n("Sticky keys")
        subtitle: i18n("Press shortcuts one key after the other")
        isOn: page.get("kaccessrc", "Keyboard", "StickyKeys", false) === true
        onSwitched: on => page.setAccess("Keyboard", "StickyKeys", on)
    }
    SwitchCard {
        iconName: "chronometer"
        title: i18n("Slow keys")
        subtitle: i18n("A key counts only when it is held for a moment")
        isOn: page.get("kaccessrc", "Keyboard", "SlowKeys", false) === true
        onSwitched: on => page.setAccess("Keyboard", "SlowKeys", on)
    }
    SwitchCard {
        iconName: "media-playlist-repeat"
        title: i18n("Bounce keys")
        subtitle: i18n("Ignore a key pressed again right away")
        isOn: page.get("kaccessrc", "Keyboard", "BounceKeys", false) === true
        onSwitched: on => page.setAccess("Keyboard", "BounceKeys", on)
    }
    SwitchCard {
        iconName: "input-mouse"
        title: i18n("Mouse keys")
        subtitle: i18n("Move the pointer with the number pad")
        isOn: page.get("kaccessrc", "Mouse", "MouseKeys", false) === true
        onSwitched: on => page.setAccess("Mouse", "MouseKeys", on)
    }
    SettingCard {
        iconName: "input-keyboard-virtual"
        title: i18n("On-screen keyboard")
        subtitle: i18n("Type with the mouse or by touch")
        onClicked: page.moduleClicked("@virtualkeyboard")
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Timings, sounds, activation gestures and the complete KDE module")
        onClicked: page.moduleClicked("kcm_access")
    }
}
