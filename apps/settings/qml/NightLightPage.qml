/*
    Own page "Night light": on/off, schedule and colour temperature. The
    values live in kwinrc [NightColor] like in the KDE module; KWin is told
    to re-read them. The live state comes from KWin's night light
    interface.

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
    area: "system"
    title: i18n("Night light")

    readonly property string nl: "org.kde.KWin.NightLight"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", "NightColor", key, fallback);
    }
    function set(key, value) {
        Sys.write("kwinrc", "NightColor", key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
        stateTimer.restart();
    }
    readonly property bool active: get("Active", false)
    readonly property string mode: get("Mode", "Automatic")
    readonly property int temperature: get("NightTemperature", 4500)
    property int liveTemperature: 6500
    property bool running: false
    function readState() {
        liveTemperature = Number(Sys.prop("session", "org.kde.KWin", "/org/kde/KWin/NightLight", nl, "currentTemperature") || 6500);
        running = !!Sys.prop("session", "org.kde.KWin", "/org/kde/KWin/NightLight", nl, "running");
    }
    Component.onCompleted: readState()
    Timer { id: stateTimer; interval: 1500; onTriggered: page.readState() }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: page.readState() }
    Component.onDestruction: Sys.call("session", "org.kde.KWin", "/org/kde/KWin/NightLight", page.nl, "stopPreview")

    // "1800" → "18:00"
    function hhmm(v) { v = String(v).padStart(4, "0"); return v.slice(0, 2) + ":" + v.slice(2, 4); }
    function times() {
        const list = [];
        for (let h = 0; h < 24; ++h)
            for (const m of ["00", "30"])
                list.push({ value: String(h).padStart(2, "0") + m, text: String(h).padStart(2, "0") + ":" + m });
        return list;
    }

    SwitchCard {
        iconName: "redshift-status-on"
        title: i18n("Night light")
        subtitle: page.active
            ? (page.running && page.liveTemperature < 6500 ? i18n("On now · %1 K", page.liveTemperature) : i18n("On · waits for the schedule"))
            : i18n("Off")
        isOn: page.active
        onSwitched: on => page.set("Active", on)
    }

    // ---- Strength ------------------------------------------------------
    SectionLabel { text: i18n("Strength") }
    SettingCard {
        iconName: "color-picker"
        title: i18n("Colour temperature at night")
        subtitle: i18n("%1 K · the lower, the warmer", Math.round(slider.value / 100) * 100)
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label { text: i18n("Warm"); color: Style.subText; font: Kirigami.Theme.smallFont }
            QQC2.Slider {
                WheelGuard {}
                id: slider
                width: Kirigami.Units.gridUnit * 11
                Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                from: 2500; to: 6000
                value: page.temperature
                // show the colour while dragging
                onMoved: Sys.call("session", "org.kde.KWin", "/org/kde/KWin/NightLight", page.nl, "preview", [Math.round(value)])
                onPressedChanged: {
                    if (pressed) return;
                    Sys.call("session", "org.kde.KWin", "/org/kde/KWin/NightLight", page.nl, "stopPreview");
                    page.set("NightTemperature", Math.round(value / 100) * 100);
                }
                Accessible.name: i18n("Colour temperature at night")
            }
            QQC2.Label { text: i18n("Cool"); color: Style.subText; font: Kirigami.Theme.smallFont }
        }
    }

    // ---- Schedule ------------------------------------------------------
    SectionLabel { text: i18n("Schedule") }
    ExpanderCard {
        iconName: "clock"
        title: i18n("When")
        subtitle: page.mode === "Times" ? String(page.get("EveningBeginFixed", "1800")).padStart(4, "0").replace(/(..)(..)/, "$1:$2") + " – " + String(page.get("MorningBeginFixed", "0600")).padStart(4, "0").replace(/(..)(..)/, "$1:$2")
                : page.mode === "Constant" ? i18n("Always") : i18n("Sunset to sunrise")
        expanded: true
        ComboCard {
            title: i18n("Schedule")
            model: [
                { value: "Automatic", text: i18n("Sunset to sunrise") },
                { value: "Times", text: i18n("Set hours") },
                { value: "Constant", text: i18n("Always") }
            ]
            value: page.mode === "Location" ? "Automatic" : page.mode
            onActivated: v => page.set("Mode", v)
        }
        ComboCard {
            visible: page.mode === "Times"
            title: i18n("Turn on")
            model: page.times()
            value: String(page.get("EveningBeginFixed", "1800")).padStart(4, "0")
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => page.set("EveningBeginFixed", v)
        }
        ComboCard {
            visible: page.mode === "Times"
            title: i18n("Turn off")
            model: page.times()
            value: String(page.get("MorningBeginFixed", "0600")).padStart(4, "0")
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => page.set("MorningBeginFixed", v)
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Day temperature, transition, location and the complete KDE module")
        onClicked: page.moduleClicked("kcm_nightlight")
    }
}
