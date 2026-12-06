/*
    Own page "Power": power mode (power-profiles-daemon), when the screen
    dims and turns off and when the PC goes to sleep, and the power
    button. Values live in powerdevilrc like in the KDE module; the power
    daemon re-reads them after every change.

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
    title: i18n("Power")

    readonly property string ppd: "org.freedesktop.UPower.PowerProfiles"
    readonly property string ppdPath: "/org/freedesktop/UPower/PowerProfiles"
    readonly property var profiles: {
        Sys.revision;
        const list = Sys.prop("system", ppd, ppdPath, ppd, "Profiles") || [];
        return list.map(p => p.Profile);
    }
    readonly property string activeProfile: { Sys.revision; return Sys.prop("system", ppd, ppdPath, ppd, "ActiveProfile") || ""; }
    readonly property bool hasBattery: {
        const t = Sys.prop("system", "org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice", "org.freedesktop.UPower.Device", "Type");
        const present = Sys.prop("system", "org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice", "org.freedesktop.UPower.Device", "IsPresent");
        return t === 2 && !!present;
    }
    // "AC", "Battery" or "LowBattery"
    property string profile: "AC"

    // defaults of powerdevil (desktop, not mobile)
    readonly property var defaults: ({
        "AC": { dim: 300, off: 600, sleep: 900 },
        "Battery": { dim: 120, off: 300, sleep: 600 },
        "LowBattery": { dim: 60, off: 120, sleep: 300 }
    })
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("powerdevilrc", profile + "/" + group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("powerdevilrc", profile + "/" + group, key, value);
        Sys.call("session", "org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement", "reparseConfiguration");
        Sys.call("session", "org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement", "refreshStatus");
    }
    // timeouts in seconds; 0 = never
    function times(list) {
        return [{ value: 0, text: i18n("Never") }].concat(list.map(s => ({
            value: s,
            text: s < 60 ? i18np("%1 second", "%1 seconds", s) : s < 3600 ? i18np("%1 minute", "%1 minutes", s / 60) : i18np("%1 hour", "%1 hours", s / 3600)
        })));
    }
    function withCurrent(list, value) {
        return value === 0 || list.indexOf(value) >= 0 ? list : list.concat([value]).sort((a, b) => a - b);
    }

    readonly property int dimValue: get("Display", "DimDisplayWhenIdle", true) ? get("Display", "DimDisplayIdleTimeoutSec", defaults[profile].dim) : 0
    readonly property int offValue: get("Display", "TurnOffDisplayWhenIdle", true) ? get("Display", "TurnOffDisplayIdleTimeoutSec", defaults[profile].off) : 0
    readonly property int sleepValue: get("SuspendAndShutdown", "AutoSuspendAction", 1) !== 0 ? get("SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", defaults[profile].sleep) : 0

    // ---- Power mode ----------------------------------------------------
    SectionLabel { first: true; text: i18n("Power mode"); visible: page.profiles.length > 0 }
    GridLayout {
        visible: page.profiles.length > 0
        columns: Math.max(1, Math.min(3, Math.floor(width / (Kirigami.Units.gridUnit * 11))))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: [
                { id: "power-saver", name: i18n("Power saver"), text: i18n("Quieter and cooler"), icon: "battery-profile-powersave" },
                { id: "balanced", name: i18n("Balanced"), text: i18n("For everyday use"), icon: "speedometer" },
                { id: "performance", name: i18n("Performance"), text: i18n("Full speed, more noise"), icon: "battery-profile-performance" }
            ].filter(p => page.profiles.indexOf(p.id) >= 0)
            delegate: DeviceTile {
                required property var modelData
                Layout.preferredWidth: 1
                iconName: modelData.icon
                title: modelData.name
                subtitle: modelData.text
                current: page.activeProfile === modelData.id
                onClicked: Sys.setProp("system", page.ppd, page.ppdPath, page.ppd, "ActiveProfile", modelData.id)
            }
        }
    }

    // ---- Screen and sleep ----------------------------------------------
    SectionLabel { text: i18n("Screen and sleep") }
    RowLayout {
        visible: page.hasBattery
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Repeater {
            model: [
                { id: "AC", name: i18n("Plugged in"), icon: "battery-full-charging" },
                { id: "Battery", name: i18n("On battery"), icon: "battery-good" },
                { id: "LowBattery", name: i18n("Low battery"), icon: "battery-low" }
            ]
            delegate: DeviceTile {
                required property var modelData
                Layout.preferredWidth: 1
                iconName: modelData.icon
                title: modelData.name
                current: page.profile === modelData.id
                onClicked: page.profile = modelData.id
            }
        }
    }
    ComboCard {
        iconName: "brightness-low"
        title: i18n("Dim the screen after")
        model: page.times(page.withCurrent([60, 120, 180, 300, 600, 900, 1800], page.dimValue))
        value: page.dimValue
        onActivated: v => {
            page.set("Display", "DimDisplayWhenIdle", v !== 0);
            if (v !== 0) page.set("Display", "DimDisplayIdleTimeoutSec", v);
        }
    }
    ComboCard {
        iconName: "monitor"
        title: i18n("Turn off the screen after")
        model: page.times(page.withCurrent([60, 120, 300, 600, 900, 1800, 3600], page.offValue))
        value: page.offValue
        onActivated: v => {
            page.set("Display", "TurnOffDisplayWhenIdle", v !== 0);
            if (v !== 0) page.set("Display", "TurnOffDisplayIdleTimeoutSec", v);
        }
    }
    ComboCard {
        iconName: "system-suspend"
        title: i18n("Put the PC to sleep after")
        model: page.times(page.withCurrent([300, 600, 900, 1800, 3600, 7200], page.sleepValue))
        value: page.sleepValue
        onActivated: v => {
            page.set("SuspendAndShutdown", "AutoSuspendAction", v === 0 ? 0 : 1);
            if (v !== 0) page.set("SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", v);
        }
    }

    // ---- Buttons -------------------------------------------------------
    SectionLabel { text: i18n("Power button") }
    ComboCard {
        iconName: "system-shutdown"
        title: i18n("When I press the power button")
        model: [
            { value: 0, text: i18n("Do nothing") },
            { value: 1, text: i18n("Sleep") },
            { value: 2, text: i18n("Hibernate") },
            { value: 8, text: i18n("Shut down") },
            { value: 16, text: i18n("Show the logout screen") },
            { value: 32, text: i18n("Lock the screen") },
            { value: 64, text: i18n("Turn off the screen") }
        ]
        value: page.get("SuspendAndShutdown", "PowerButtonAction", 16)
        onActivated: v => page.set("SuspendAndShutdown", "PowerButtonAction", v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "system-lock-screen"
        title: i18n("Lock screen")
        subtitle: i18n("When the screen locks")
        onClicked: page.moduleClicked("@lockscreen")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Brightness, lid, battery thresholds and the complete KDE module")
        onClicked: page.moduleClicked("kcm_powerdevilprofilesconfig")
    }
}
