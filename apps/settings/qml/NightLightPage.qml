/*
    Own page "Night light", replaces the KDE module kcm_nightlight: when it
    is on (never, always, from sunset to sunrise), the colour temperature
    at night and during the day, and a preview while dragging. Values in
    kwinrc [NightColor] like in the KDE module; KWin is told to re-read
    them. The times of sunset and sunrise come from "Day and night"
    (knighttimerc), shared with other time based features. The live state
    comes from KWin's night light interface.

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
    readonly property string nlPath: "/org/kde/KWin/NightLight"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", "NightColor", key, fallback);
    }
    function set(key, value) {
        Sys.write("kwinrc", "NightColor", key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
        stateTimer.restart();
    }
    readonly property bool active: get("Active", false) === true
    // older versions knew more modes; all but "Constant" now follow the day-night cycle
    readonly property string mode: get("Mode", "DarkLight") === "Constant" ? "Constant" : "DarkLight"
    readonly property int nightTemperature: get("NightTemperature", 4500)
    readonly property int dayTemperature: get("DayTemperature", 6500)
    property int liveTemperature: 6500
    property bool running: false
    property bool daylight: true
    property var nextChange: 0
    function readState() {
        liveTemperature = Number(Sys.prop("session", "org.kde.KWin", nlPath, nl, "currentTemperature") || 6500);
        running = !!Sys.prop("session", "org.kde.KWin", nlPath, nl, "running");
        daylight = !!Sys.prop("session", "org.kde.KWin", nlPath, nl, "daylight");
        nextChange = Number(Sys.prop("session", "org.kde.KWin", nlPath, nl, "scheduledTransitionDateTime") || 0);
    }
    Component.onCompleted: readState()
    Timer { id: stateTimer; interval: 1500; onTriggered: page.readState() }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: page.readState() }
    Component.onDestruction: Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "stopPreview")

    // the day-night times of "Day and night"
    function nightTime(key, fallback) {
        Sys.revision;
        return String(Sys.read("knighttimerc", "Times", key, fallback)).slice(0, 5);
    }
    readonly property bool customTimes: { Sys.revision; return String(Sys.read("knighttimerc", "General", "Source", "Location")) === "Times"; }

    // the KDE module's three choices (off, always, sunset to sunrise) are
    // the switch on top and the schedule below
    function choose(v) {
        if (v === "Off") { set("Active", false); return; }
        set("Mode", v);
        set("Active", true);
    }

    ExpanderCard {
        iconName: "redshift-status-on"
        title: i18n("Night light")
        subtitle: !page.active ? i18n("Off")
            : page.running && page.liveTemperature < page.dayTemperature ? i18n("On now · %1 K", page.liveTemperature)
            : i18n("On · waits for the evening")
        switchable: true
        isOn: page.active
        // turning it on keeps the chosen schedule
        onSwitched: on => page.set("Active", on)
        SettingCard {
            title: i18n("See how it looks")
            subtitle: i18n("Shows the night colours for three seconds")
            chevron: false
            QQC2.Button {
                text: i18n("Try it")
                icon.name: "view-preview"
                onClicked: {
                    Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "preview", [page.nightTemperature]);
                    previewEnd.restart();
                }
            }
        }
    }
    Timer {
        id: previewEnd
        interval: 3000
        onTriggered: Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "stopPreview")
    }
    RadioCard {
        objectName: "when"
        iconName: "clock"
        title: i18n("When")
        model: [
            { value: "Constant", text: i18n("Always"), subtitle: i18n("Warmer colours day and night") },
            { value: "DarkLight", text: i18n("From sunset to sunrise"),
              subtitle: page.customTimes ? i18n("At set hours: %1 to %2", page.nightTime("SunsetStart", "18:00"), page.nightTime("SunriseStart", "06:00"))
                                         : i18n("By the times of sunset and sunrise where you are") }
        ]
        value: page.mode
        onActivated: v => page.choose(v)
    }

    // ---- Strength ------------------------------------------------------
    SectionLabel { text: i18n("Colour temperature") }
    SettingCard {
        iconName: "color-picker"
        title: i18n("At night")
        subtitle: i18n("%1 K · the lower, the warmer", Math.round(nightSlider.value / 100) * 100)
        chevron: false
        enabled: page.active
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label { text: i18n("Warm"); color: Style.subText; font: Kirigami.Theme.smallFont }
            QQC2.Slider {
                WheelGuard {}
                id: nightSlider
                objectName: "nightTemperature"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                from: 1000; to: 6500; stepSize: 100
                value: page.nightTemperature
                // show the colour while dragging; the keyboard has no drag: save at once
                onMoved: {
                    if (pressed) Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "preview", [Math.round(value)]);
                    else page.set("NightTemperature", Math.round(value / 100) * 100);
                }
                onPressedChanged: {
                    if (pressed) return;
                    Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "stopPreview");
                    page.set("NightTemperature", Math.round(value / 100) * 100);
                }
                Accessible.name: i18n("Colour temperature at night")
            }
            QQC2.Label { text: i18n("Cool"); color: Style.subText; font: Kirigami.Theme.smallFont }
        }
    }
    SettingCard {
        iconName: "weather-clear"
        title: i18n("During the day")
        subtitle: dayTemp.value >= 6500 ? i18n("%1 K · no filter", 6500) : i18n("%1 K · the lower, the warmer", Math.round(dayTemp.value / 100) * 100)
        chevron: false
        enabled: page.active && page.mode !== "Constant"
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label { text: i18n("Warm"); color: Style.subText; font: Kirigami.Theme.smallFont }
            QQC2.Slider {
                WheelGuard {}
                id: dayTemp
                Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                from: 1000; to: 6500; stepSize: 100
                value: page.dayTemperature
                onMoved: {
                    if (pressed) Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "preview", [Math.round(value)]);
                    else page.set("DayTemperature", Math.round(value / 100) * 100);
                }
                onPressedChanged: {
                    if (pressed) return;
                    Sys.call("session", "org.kde.KWin", page.nlPath, page.nl, "stopPreview");
                    page.set("DayTemperature", Math.round(value / 100) * 100);
                }
                Accessible.name: i18n("Colour temperature during the day")
            }
            QQC2.Label { text: i18n("Cool"); color: Style.subText; font: Kirigami.Theme.smallFont }
        }
    }
    SettingCard {
        visible: page.active && page.mode === "DarkLight" && page.nextChange > 0
        iconName: "chronometer"
        title: page.daylight ? i18n("Next change to night colours") : i18n("Next change to day colours")
        subtitle: page.nextChange > 0 ? new Date(page.nextChange * 1000).toLocaleString(Qt.locale(), Locale.ShortFormat) : ""
        chevron: false
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "weather-clear-night"
        title: i18n("Day and night")
        subtitle: i18n("When sunset and sunrise are: by location or at set hours")
        onClicked: page.moduleClicked("@daynight")
    }
}
