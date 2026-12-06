/*
    Battery, power profile, screen brightness and night light (PowerDevil).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.private.battery
import org.kde.plasma.private.batterymonitor
import org.kde.plasma.private.brightnesscontrolplugin

Item {
    // only a battery inside the computer counts, not that of a mouse
    readonly property bool hasBattery: battery.hasInternalBatteries
    readonly property int percent: battery.percent
    readonly property bool pluggedIn: battery.pluggedIn
    readonly property bool charging: battery.state === 1   // Charging
    readonly property string batteryIcon: {
        const step = Math.round(percent / 10) * 10;
        const p = step < 10 ? "000" : step < 100 ? "0" + step : "100";
        return "battery-" + p + (charging || pluggedIn ? "-charging" : "");
    }
    readonly property real remainingMsec: battery.smoothedRemainingMsec

    readonly property var profiles: profilesControl.profiles
    readonly property string profile: profilesControl.activeProfile
    readonly property bool hasProfiles: profilesControl.isPowerProfileDaemonInstalled && profiles.length > 1
    function setProfile(p) { profilesControl.setProfile(p); }

    readonly property bool hasBrightness: brightness.isBrightnessAvailable && brightness.displays && displayCount > 0
    property int displayCount: 0
    readonly property alias displays: brightness.displays
    function setBrightness(displayName, value) { brightness.setBrightness(displayName, value); }

    readonly property bool nightLightOn: !NightLightInhibitor.inhibited
    function toggleNightLight() { NightLightInhibitor.toggleInhibition(); }

    BatteryControlModel { id: battery }
    PowerProfilesControl { id: profilesControl; isSilent: true }
    ScreenBrightnessControl { id: brightness; isSilent: true }

    Connections {
        target: brightness.displays
        function onRowsInserted() { displayCount = brightness.displays.rowCount(); }
        function onRowsRemoved() { displayCount = brightness.displays.rowCount(); }
        function onModelReset() { displayCount = brightness.displays.rowCount(); }
    }
    Component.onCompleted: displayCount = brightness.displays ? brightness.displays.rowCount() : 0
}
