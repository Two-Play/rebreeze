// Stand-in for panel.sh look: no PowerDevil is touched, nothing is inhibited.
import QtQuick
import QtQml.Models

Item {
    readonly property bool hasBattery: true
    property int percent: 78
    readonly property bool pluggedIn: false
    readonly property bool charging: false
    readonly property string batteryIcon: "battery-080"
    readonly property real remainingMsec: 3 * 3600000 + 20 * 60000

    readonly property var profiles: ["power-saver", "balanced", "performance"]
    property string profile: "balanced"
    readonly property bool hasProfiles: true
    function setProfile(p) { profile = p; }

    readonly property bool hasBrightness: true
    readonly property alias displays: displayModel
    ListModel {
        id: displayModel
        ListElement { label: "Built-in screen"; displayName: "eDP-1"; brightness: 70; maxBrightness: 100 }
    }
    function setBrightness(name, value) { displayModel.setProperty(0, "brightness", value); }

    readonly property bool hasNightLight: true
    property bool nightLightOn: false
    function toggleNightLight() { nightLightOn = !nightLightOn; }

    // blocking sleep and screen locking
    readonly property bool canBlockSleep: true
    property bool sleepBlocked: false
    readonly property bool sleepBlockFailed: false
    function setSleepBlocked(on) { sleepBlocked = on; }
    property var blockers: [
        { appName: "org.example.player", name: "Test player", icon: "multimedia-player", reason: "Playing a video", active: true, allowed: true },
        { appName: "org.example.backup", name: "Test backup", icon: "document-save", reason: "Backing up files", active: true, allowed: true }
    ]
    function setBlockerAllowed(appName, reason, allowed) {}
}
