/*
    Own page "General behaviour": clicking, animation speed, scroll bars,
    middle-click paste, tooltips, on-screen feedback and touch mode. The
    same keys as the KDE module (kdeglobals, kwinrc, plasmarc).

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
    area: "workspace"
    title: i18n("General behaviour")

    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    function kwin(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }

    SectionLabel { first: true; text: i18n("Clicking and scrolling") }
    ComboCard {
        iconName: "input-mouse"
        title: i18n("Clicking files or folders")
        model: [
            { value: false, text: i18n("Selects them") },
            { value: true, text: i18n("Opens them") }
        ]
        value: page.get("kdeglobals", "KDE", "SingleClick", false) === true
        onActivated: v => Sys.write("kdeglobals", "KDE", "SingleClick", v)
    }
    ComboCard {
        iconName: "transform-move-vertical"
        title: i18n("Clicking in the scroll bar track")
        model: [
            { value: true, text: i18n("Scrolls one page") },
            { value: false, text: i18n("Jumps to that spot") }
        ]
        value: page.get("kdeglobals", "KDE", "ScrollbarLeftClickNavigatesByPage", true) === true
        onActivated: v => Sys.write("kdeglobals", "KDE", "ScrollbarLeftClickNavigatesByPage", v)
    }
    SwitchCard {
        iconName: "edit-paste"
        title: i18n("Paste with the middle mouse button")
        subtitle: i18n("Selected text can be pasted with a middle click")
        isOn: page.get("kwinrc", "Wayland", "EnablePrimarySelection", true) === true
        onSwitched: on => page.kwin("Wayland", "EnablePrimarySelection", on)
    }

    SectionLabel { text: i18n("Motion and feedback") }
    ComboCard {
        iconName: "chronometer"
        title: i18n("Animation speed")
        model: [
            { value: 0, text: i18n("Off") },
            { value: 0.5, text: i18n("Fast") },
            { value: 1, text: i18n("Normal") },
            { value: 2, text: i18n("Slow") }
        ]
        value: Number(page.get("kdeglobals", "KDE", "AnimationDurationFactor", "1"))   // a string: an int fallback would cut 0.5 to 0
        onActivated: v => {
            if (v === 1) Sys.reset("kdeglobals", "KDE", "AnimationDurationFactor");
            else Sys.write("kdeglobals", "KDE", "AnimationDurationFactor", v);
            Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
        }
    }
    SwitchCard {
        iconName: "dialog-messages"
        title: i18n("Show tooltips in the panel")
        isOn: Number(page.get("plasmarc", "PlasmaToolTips", "Delay", 700)) >= 0
        onSwitched: on => { if (on) Sys.reset("plasmarc", "PlasmaToolTips", "Delay"); else Sys.write("plasmarc", "PlasmaToolTips", "Delay", -1); }
    }
    SwitchCard {
        iconName: "audio-volume-high"
        title: i18n("Show volume and brightness changes")
        subtitle: i18n("A small display above the panel")
        isOn: page.get("plasmarc", "OSD", "Enabled", true) === true
        onSwitched: on => Sys.write("plasmarc", "OSD", "Enabled", on)
    }

    SectionLabel { text: i18n("Touch") }
    ComboCard {
        iconName: "input-tablet"
        title: i18n("Touch mode")
        subtitle: i18n("Bigger controls when there is no keyboard")
        model: [
            { value: "auto", text: i18n("Automatic") },
            { value: "on", text: i18n("Always on") },
            { value: "off", text: i18n("Never") }
        ]
        value: String(page.get("kwinrc", "Input", "TabletMode", "auto"))
        onActivated: v => page.kwin("Input", "TabletMode", v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Single settings of the complete KDE module")
        onClicked: page.moduleClicked("kcm_workspace")
    }
}
