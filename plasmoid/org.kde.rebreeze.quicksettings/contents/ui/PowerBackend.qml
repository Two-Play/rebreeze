/*
    Battery, power profile, screen brightness and night light (PowerDevil).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.plasma5support as P5Support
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

    // ── Night light ─────────────────────────────────────────────────────────
    // The plasma module only knows "inhibited" (this tile's own switch), not
    // whether night light is set up at all. So the state comes from KWin
    // (org.kde.KWin.NightLight: available, enabled, running, inhibited), read
    // with a read-only call of gdbus when the popup opens and while it is open.
    property bool nightLightKnown: false       // KWin answered
    property bool nightLightAvailable: false
    property bool nightLightEnabled: false     // switched on in the settings
    property bool nightLightRunning: false     // really tinting the screen now
    // "on" = set up and running; otherwise the tile shows "off"
    readonly property bool nightLightInhibited: NightLightInhibitor.inhibited
    readonly property bool nightLightOn: nightLightAvailable && nightLightEnabled
                                         && nightLightRunning && !NightLightInhibitor.inhibited
    // only offer the tile when KWin has night light at all
    readonly property bool hasNightLight: nightLightKnown && nightLightAvailable

    // the text of `gdbus call … GetAll`: ({'enabled': <true>, 'running': <false>, …},)
    function parseNightLight(text) {
        const flag = name => {
            const m = new RegExp("'" + name + "':\\s*<(true|false)>").exec(text || "");
            return m ? m[1] === "true" : null;
        };
        const available = flag("available"), enabled = flag("enabled"), running = flag("running");
        return { known: available !== null && enabled !== null && running !== null,
                 available: available === true, enabled: enabled === true, running: running === true };
    }
    function applyNightLight(text) {
        const r = parseNightLight(text);
        nightLightKnown = r.known;
        nightLightAvailable = r.available;
        nightLightEnabled = r.enabled;
        nightLightRunning = r.running;
    }
    function refreshNightLight() {
        nightLightProbe.connectSource(nightLightProbe.command);
    }
    function toggleNightLight() {
        if (nightLightAvailable && nightLightEnabled) {
            NightLightInhibitor.toggleInhibition();
            nightLightRefresh.restart();
        } else {
            // not set up: the switch here can't do anything, so open its settings
            root.openSettings("kcm_nightlight");
        }
    }

    P5Support.DataSource {
        id: nightLightProbe
        readonly property string command: "gdbus call --session --dest org.kde.KWin --object-path /org/kde/KWin/NightLight --method org.freedesktop.DBus.Properties.GetAll org.kde.KWin.NightLight"
        engine: "executable"
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            applyNightLight(data["exit code"] === 0 ? String(data["stdout"] || "") : "");
        }
    }
    Timer {
        id: nightLightRefresh
        interval: 600
        onTriggered: refreshNightLight()
    }
    Timer {
        interval: 5000
        repeat: true
        running: root.expanded
        triggeredOnStart: true
        onTriggered: refreshNightLight()
    }

    // ── Blocking sleep and screen locking ───────────────────────────────────
    // What KDE's battery applet calls "Manually block sleep and screen
    // locking", through the same object it uses (InhibitionControl of
    // org.kde.plasma.private.batterymonitor). That one asks PowerDevil's
    // PolicyAgent (org.kde.Solid.PowerManagement.PolicyAgent: AddInhibition,
    // ReleaseInhibition) on the bus connection of plasmashell: the block ends
    // with the switch, with this plasmoid, and at the latest with plasmashell.
    // Nothing is stored: after signing in again it is off.
    readonly property bool canBlockSleep: true
    readonly property string ownReason: i18n("Sleep and screen locking were blocked in the quick settings")
    readonly property bool sleepBlocked: inhibition.isManuallyInhibited
    readonly property bool sleepBlockFailed: inhibition.isManuallyInhibitedError
    function setSleepBlocked(on) {
        if (on === sleepBlocked)
            return;
        if (on)
            inhibition.inhibit(ownReason);
        else
            inhibition.uninhibit();
    }
    // the apps that block sleep or screen locking right now (not this switch)
    readonly property var blockers: {
        const out = [];
        const list = inhibition.requestedInhibitions;
        const seen = {};
        for (let i = 0; i < list.length; ++i) {
            const r = list[i];
            // the switch above is not an app; sleep and screen locking of one
            // app are one row
            const key = r.appName + "\n" + r.reason;
            if (r.reason === ownReason || seen[key])
                continue;
            seen[key] = true;
            out.push({ appName: r.appName, name: r.prettyName || r.appName, icon: r.icon || "",
                       reason: r.reason || "", active: r.active, allowed: r.allowed });
        }
        return out;
    }
    // "ignore what this app asks for" and back, as in KDE's applet
    function setBlockerAllowed(appName, reason, allowed) {
        inhibition.setInhibitionAllowed(appName, reason, allowed);
    }
    InhibitionControl { id: inhibition; isSilent: true }
    // removed from the panel while it blocks: let go
    Component.onDestruction: if (inhibition.isManuallyInhibited) inhibition.uninhibit()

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
