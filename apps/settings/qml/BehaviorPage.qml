/*
    Own page "General behaviour": everything of KDE's module "General
    behaviour" (kcm_workspace): clicking, double-click speed, scroll bars,
    smooth scrolling, dragging files, middle-click paste, tooltips and
    on-screen feedback in Plasma, touch mode, and the animation speed.
    The same keys as the KDE module (kdeglobals, kwinrc, plasmarc), with
    the same notifications to running apps.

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

    // the middle-click paste setting needs a restart; shown once changed
    property bool pasteChanged: false

    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    function kwin(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    // kdeglobals: KDE apps re-read mouse settings on KGlobalSettings'
    // notifyChange(SettingsChanged = 3, SETTINGS_MOUSE = 0), like the KDE module sends
    function globals(key, value) {
        Sys.write("kdeglobals", "KDE", key, value);
        Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [3, 0]);
    }

    SectionLabel { first: true; text: i18n("Clicking") }
    ComboCard {
        iconName: "input-mouse"
        title: i18n("Clicking files or folders")
        subtitle: value ? i18n("Select them with the mark on the item") : i18n("Open them with a double click")
        model: [
            { value: false, text: i18n("Selects them") },
            { value: true, text: i18n("Opens them") }
        ]
        value: page.get("kdeglobals", "KDE", "SingleClick", false) === true
        onActivated: v => page.globals("SingleClick", v)
    }
    SpinCard {
        iconName: "chronometer"
        title: i18n("Double-click speed")
        subtitle: i18n("Two clicks within this time count as a double click")
        from: 100
        to: 2000
        stepSize: 50
        suffix: " ms"
        value: Number(page.get("kdeglobals", "KDE", "DoubleClickInterval", 400))
        onChanged: v => page.globals("DoubleClickInterval", v)
    }
    SwitchCard {
        iconName: "edit-paste"
        title: i18n("Paste with the middle mouse button")
        subtitle: i18n("Selected text can be pasted with a middle click")
        isOn: page.get("kwinrc", "Wayland", "EnablePrimarySelection", true) === true
        onSwitched: on => { page.kwin("Wayland", "EnablePrimarySelection", on); page.pasteChanged = true; }
    }
    Notice {
        visible: page.pasteChanged
        type: "warning"
        text: i18n("The computer has to restart before this takes effect.")
        actionText: i18n("Restart")
        onAction: Sys.callAsync("session", "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", "promptReboot")
    }

    SectionLabel { text: i18n("Scrolling") }
    ComboCard {
        iconName: "transform-move-vertical"
        title: i18n("Clicking in the scroll bar track")
        subtitle: value ? i18n("A middle click jumps to that spot") : ""
        model: [
            { value: false, text: i18n("Jumps to that spot") },
            { value: true, text: i18n("Scrolls one page") }
        ]
        value: page.get("kdeglobals", "KDE", "ScrollbarLeftClickNavigatesByPage", false) === true
        comboWidth: Kirigami.Units.gridUnit * 12
        onActivated: v => page.globals("ScrollbarLeftClickNavigatesByPage", v)
    }
    SwitchCard {
        iconName: "input-mouse-click-middle"
        title: i18n("Smooth scrolling")
        subtitle: i18n("Animate scrolling with the wheel or the keyboard, where apps support it")
        isOn: page.get("kdeglobals", "KDE", "SmoothScroll", true) === true
        onSwitched: on => page.globals("SmoothScroll", on)
    }

    SectionLabel { text: i18n("Dragging files") }
    RadioCard {
        iconName: "edit-move"
        title: i18n("When you drop files or folders")
        model: [
            { value: "AlwaysAsk", text: i18n("Always ask what to do"), subtitle: i18n("Hold Shift to move, Ctrl to copy, Shift+Ctrl to link") },
            { value: "MoveIfSameDevice", text: i18n("Move them if they stay on the same drive"), subtitle: i18n("Hold Shift when dropping to see the other choices") }
        ]
        value: String(page.get("kdeglobals", "KDE", "DndBehavior", "AlwaysAsk"))
        onActivated: v => page.globals("DndBehavior", v)
    }

    SectionLabel { text: i18n("Motion and feedback") }
    ComboCard {
        iconName: "chronometer"
        title: i18n("Animation speed")
        model: [
            { value: 4, text: i18n("Very slow") },
            { value: 2, text: i18n("Slow") },
            { value: 1, text: i18n("Normal") },
            { value: 0.5, text: i18n("Fast") },
            { value: 0.25, text: i18n("Very fast") },
            { value: 0, text: i18n("Off") }
        ]
        value: Number(page.get("kdeglobals", "KDE", "AnimationDurationFactor", "1"))   // a string: an int fallback would cut 0.5 to 0
        onActivated: v => {
            if (v === 1) Sys.reset("kdeglobals", "KDE", "AnimationDurationFactor");
            else Sys.write("kdeglobals", "KDE", "AnimationDurationFactor", v);
            // KDE apps pick the speed up through the style notification
            Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [3, 7]);   // SettingsChanged, SETTINGS_STYLE
            Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
        }
    }
    SwitchCard {
        iconName: "dialog-messages"
        title: i18n("Show tooltips in the panel")
        subtitle: i18n("Larger tooltips of panel and desktop widgets on hover")
        isOn: Number(page.get("plasmarc", "PlasmaToolTips", "Delay", 0.7)) > 0
        onSwitched: on => { if (on) Sys.reset("plasmarc", "PlasmaToolTips", "Delay"); else Sys.write("plasmarc", "PlasmaToolTips", "Delay", -1); }
    }
    SwitchCard {
        iconName: "audio-volume-high"
        title: i18n("Show volume and brightness changes")
        subtitle: i18n("A small display for changes like volume, brightness or the audio device")
        isOn: page.get("plasmarc", "OSD", "Enabled", true) === true
        onSwitched: on => Sys.write("plasmarc", "OSD", "Enabled", on)
    }
    SwitchCard {
        visible: page.get("plasmarc", "OSD", "Enabled", true) === true
        iconName: "input-keyboard"
        title: i18n("Show keyboard layout changes")
        isOn: page.get("plasmarc", "OSD", "kbdLayoutChangedEnabled", true) === true
        onSwitched: on => Sys.write("plasmarc", "OSD", "kbdLayoutChangedEnabled", on)
    }

    SectionLabel { text: i18n("Touch") }
    ComboCard {
        iconName: "input-tablet"
        title: i18n("Touch mode")
        subtitle: i18n("Bigger controls and the on-screen keyboard when needed")
        model: [
            { value: "auto", text: i18n("Automatic") },
            { value: "on", text: i18n("Always on") },
            { value: "off", text: i18n("Never") }
        ]
        value: String(page.get("kwinrc", "Input", "TabletMode", "auto"))
        onActivated: v => page.kwin("Input", "TabletMode", v)
    }
    QQC2.Label {
        text: i18n("Automatic turns touch mode on when there is a touch screen but no mouse or touchpad, for example when a convertible is folded.")
        color: Style.subText
        font: Kirigami.Theme.smallFont
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
}
