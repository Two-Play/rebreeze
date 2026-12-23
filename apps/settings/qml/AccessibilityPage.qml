/*
    Own page "Accessibility": everything of the KDE module "Accessibility"
    (kcm_access). Seeing (pointer, zoom and magnifier, inverted colours,
    colour filters), hearing (system bell and visible bell), the keyboard
    aids (sticky, slow and bounce keys, lock key signals), the pointer
    (mouse keys, click by holding still) and the screen reader. The parts
    are in PrivAccess*.qml; this file holds what they share: kaccessrc and
    KWin's effects, written and reloaded the way the KDE module does.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: accessPage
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
    function reconfigureEffect(name) {
        Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", [name]);
    }
    // a setting of a KWin effect: kept in kwinrc, the effect re-reads it
    function setEffectKey(effect, key, value) {
        Sys.write("kwinrc", "Effect-" + effect, key, value);
        reconfigureEffect(effect);
    }
    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    function access(group, key, fallback) {
        return get("kaccessrc", group, key, fallback);
    }
    // KWin's keyboard and mouse aids watch kaccessrc; kaccess (the bell)
    // re-reads it when started again, as the KDE module does after saving
    function setAccess(group, key, value) {
        Sys.write("kaccessrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
        kaccessLater.restart();
    }
    Timer { id: kaccessLater; interval: 600; onTriggered: Sys.start("kaccess") }

    // colours as KConfig keeps them ("255,0,0") and back
    function toColor(text, fallback) {
        const s = String(text);
        const p = s.split(",").map(Number);
        if (p.length >= 3 && !p.some(isNaN))
            return Qt.rgba(p[0] / 255, p[1] / 255, p[2] / 255, p.length > 3 ? p[3] / 255 : 1);
        return s.startsWith("#") ? s : fallback;
    }
    function fromColor(c) {
        return [c.r, c.g, c.b].map(v => Math.round(v * 255)).join(",");
    }

    PrivAccessVision { page: accessPage }
    PrivAccessHearing { page: accessPage }
    PrivAccessKeyboard { page: accessPage }
    PrivAccessMouse { page: accessPage }
    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "input-keyboard-virtual"
        title: Nav.entry("@virtualkeyboard").title
        subtitle: Nav.entry("@virtualkeyboard").description
        onClicked: accessPage.moduleClicked("@virtualkeyboard")
    }
}
