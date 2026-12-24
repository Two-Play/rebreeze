/*
    Own page "Power", replaces the KDE modules kcm_powerdevilprofilesconfig
    and kcm_mobile_power: the power mode (power-profiles-daemon), the three
    profiles (plugged in, on battery, low battery) with screen, sleep,
    buttons, lid, brightness and commands (InputPowerProfile), the battery
    levels and what happens at a critical level, charge limits, pausing
    media when sleeping, and a level with the batteries and their charge
    history. Values live in powerdevilrc like in the KDE module; the power
    daemon re-reads them after every change. Charge limits need root and go
    through PowerDevil's own helper (InputPower).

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

    // "" or "batteries" (the batteries and their history)
    property string level: ""
    trail: level === "batteries" ? [i18n("Batteries")] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    readonly property string ppd: "org.freedesktop.UPower.PowerProfiles"
    readonly property string ppdPath: "/org/freedesktop/UPower/PowerProfiles"
    readonly property string pm: "org.kde.Solid.PowerManagement"
    readonly property string pmPath: "/org/kde/Solid/PowerManagement"
    readonly property var profiles: {
        Sys.revision;
        const list = Sys.prop("system", ppd, ppdPath, ppd, "Profiles") || [];
        return list.map(p => p.Profile);
    }
    readonly property string activeProfile: { Sys.revision; return Sys.prop("system", ppd, ppdPath, ppd, "ActiveProfile") || ""; }
    readonly property var modeNames: ({ "power-saver": i18n("Power saver"), "balanced": i18n("Balanced"), "performance": i18n("Performance") })

    readonly property var laptopBatteries: InputPower.batteries.filter(b => b.type === 2 && b.powerSupply)
    readonly property bool hasBattery: laptopBatteries.length > 0
    readonly property var peripheralBatteries: InputPower.batteries.filter(b => b.type !== 2 || !b.powerSupply)
    // "AC", "Battery" or "LowBattery"
    property string profile: {
        const p = String(Sys.call("session", pm, pmPath, pm, "currentProfile") || "AC");
        return ["AC", "Battery", "LowBattery"].indexOf(p) >= 0 ? p : "AC";
    }

    // what PowerDevil and the system can do
    // undefined when PowerDevil does not answer: the cards stay visible then
    function supports(action) {
        const r = Sys.call("session", pm, pmPath, pm, "isActionSupported", [action]);
        return r === undefined || r === null ? undefined : r === true;
    }
    readonly property var supported: {
        const out = {};
        for (const a of ["SuspendSession", "HandleButtonEvents", "DimDisplay", "DPMSControl", "KeyboardBrightnessControl", "ScreenBrightnessControl", "RunScript", "PowerProfile"])
            out[a] = supports(a);
        return out;
    }
    function login1(method) {
        const v = String(Sys.call("system", "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", method) || "");
        return v === "yes" || v === "challenge";
    }
    readonly property bool canSleep: login1("CanSuspend")
    readonly property bool canHibernate: login1("CanHibernate")
    readonly property var sleepModes: [
        { value: 1, text: i18n("Standby"), subtitle: i18n("Wakes up fast, keeps using a little power"), ok: canSleep },
        { value: 2, text: i18n("Hybrid sleep"), subtitle: i18n("Like standby, and nothing is lost when the power goes out"), ok: login1("CanHybridSleep") },
        { value: 3, text: i18n("Standby, then hibernate"), subtitle: i18n("After a while it switches off completely to save power"), ok: login1("CanSuspendThenHibernate") }
    ].filter(m => m.ok)
    readonly property bool lidPresent: Sys.call("session", pm, pmPath, pm, "isLidPresent") === true

    function global(group, key, fallback) {
        Sys.revision;
        return Sys.read("powerdevilrc", group, key, fallback);
    }
    function setGlobal(group, key, value) {
        Sys.write("powerdevilrc", group, key, value);
        Sys.call("session", pm, pmPath, pm, "reparseConfiguration");
        Sys.call("session", pm, pmPath, pm, "refreshStatus");
    }
    // charge limits: shown only where the battery driver has them
    readonly property string batteryDir: {
        const bats = InputDevices.folders("/sys/class/power_supply", "BAT*");
        return bats.length > 0 ? "/sys/class/power_supply/" + bats[0] : "";
    }
    readonly property bool hasStopThreshold: batteryDir !== "" && Sys.exists(batteryDir + "/charge_control_end_threshold")
    readonly property bool hasStartThreshold: batteryDir !== "" && Sys.exists(batteryDir + "/charge_control_start_threshold")
    readonly property bool hasConservation: InputDevices.folders("/sys/bus/platform/drivers/ideapad_acpi", "VPC*").length > 0
    property int wantStop: -1
    property int wantStart: -1
    property int stopThreshold: 100
    property int startThreshold: 0
    property bool conservation: false
    function readThresholds() {
        stopThreshold = Number(Sys.call("session", pm, pmPath, pm, "chargeStopThreshold") ?? 100);
        startThreshold = Number(Sys.call("session", pm, pmPath, pm, "chargeStartThreshold") ?? 0);
        conservation = Sys.call("session", pm, pmPath, pm, "isBatteryConservationModeEnabled") === true;
    }
    Component.onCompleted: readThresholds()
    Connections {
        target: InputPower
        function onChargeLimitsChanged() { page.readThresholds(); }
    }

    // ---- Main level ----------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        // ---- Power mode ------------------------------------------------
        SectionLabel { first: true; text: i18n("Power mode"); visible: page.profiles.length > 0 }
        GridLayout {
            visible: page.profiles.length > 0
            columns: Math.max(1, Math.min(3, Math.floor(width / (Kirigami.Units.gridUnit * 11))))
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Repeater {
                model: [
                    { id: "power-saver", text: i18n("Quieter and cooler"), icon: "battery-profile-powersave" },
                    { id: "balanced", text: i18n("For everyday use"), icon: "battery-profile-balanced" },
                    { id: "performance", text: i18n("Full speed, more noise"), icon: "battery-profile-performance" }
                ].filter(p => page.profiles.indexOf(p.id) >= 0)
                delegate: DeviceTile {
                    required property var modelData
                    Layout.preferredWidth: 1
                    iconName: modelData.icon
                    title: page.modeNames[modelData.id]
                    subtitle: modelData.text
                    current: page.activeProfile === modelData.id
                    onClicked: Sys.setPropAsync("system", page.ppd, page.ppdPath, page.ppd, "ActiveProfile", modelData.id)
                }
            }
        }

        // ---- Profiles --------------------------------------------------
        SectionLabel { text: page.hasBattery ? i18n("Settings for") : i18n("Screen and sleep") }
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
        InputPowerProfile {
            objectName: "profile"
            profile: page.profile
            supported: page.supported
            lidPresent: page.lidPresent
            hasBattery: page.hasBattery
            sleepModes: page.sleepModes
            canSleep: page.canSleep
            canHibernate: page.canHibernate
            powerProfiles: page.profiles.map(p => ({ value: p, text: page.modeNames[p] || p }))
        }

        // ---- Battery ---------------------------------------------------
        SectionLabel { text: i18n("Battery"); visible: page.hasBattery || page.peripheralBatteries.length > 0 }
        SettingCard {
            visible: InputPower.batteries.length > 0
            iconName: "battery-good"
            title: i18n("Batteries")
            subtitle: InputPower.batteries.map(b => i18nc("battery name: percent", "%1: %2 %", b.model || page.batteryKind(b.type), Math.round(b.percentage))).join(" · ")
            onClicked: page.level = "batteries"
        }
        ExpanderCard {
            visible: page.hasBattery
            iconName: "battery-caution"
            title: i18n("Battery levels")
            subtitle: i18n("Low at %1 %, critical at %2 %", page.global("BatteryManagement", "BatteryLowLevel", 10), page.global("BatteryManagement", "BatteryCriticalLevel", 5))
            SpinCard {
                title: i18n("Low level")
                subtitle: i18n("The low battery settings apply from here")
                from: 0; to: 100; suffix: " %"
                value: page.global("BatteryManagement", "BatteryLowLevel", 10)
                onChanged: v => page.setGlobal("BatteryManagement", "BatteryLowLevel", v)
            }
            SpinCard {
                title: i18n("Critical level")
                subtitle: i18n("After a warning, the action below happens")
                from: 0; to: 100; suffix: " %"
                value: page.global("BatteryManagement", "BatteryCriticalLevel", 5)
                onChanged: v => page.setGlobal("BatteryManagement", "BatteryCriticalLevel", v)
            }
            ComboCard {
                title: i18n("At the critical level")
                model: [
                    { value: 0, text: i18n("Do nothing") },
                    { value: 1, text: i18n("Sleep") },
                    { value: 2, text: i18n("Hibernate") },
                    { value: 8, text: i18n("Shut down") }
                ].filter(m => (m.value !== 1 || page.canSleep) && (m.value !== 2 || page.canHibernate))
                value: page.global("BatteryManagement", "BatteryCriticalAction", page.canHibernate ? 2 : 8)
                onActivated: v => page.setGlobal("BatteryManagement", "BatteryCriticalAction", v)
            }
        }
        SpinCard {
            visible: page.peripheralBatteries.length > 0
            iconName: "input-mouse-battery"
            title: i18n("Low level of devices")
            subtitle: i18n("Mouse, keyboard and other devices warn from here")
            from: 0; to: 100; suffix: " %"
            value: page.global("BatteryManagement", "PeripheralBatteryLowLevel", 10)
            onChanged: v => page.setGlobal("BatteryManagement", "PeripheralBatteryLowLevel", v)
        }
        ExpanderCard {
            visible: page.hasStopThreshold || page.hasConservation
            iconName: "battery-profile-powersave"
            title: i18n("Protect the battery")
            subtitle: i18n("Charging close to 100 % all the time wears the battery out faster")
            SwitchCard {
                visible: page.hasConservation
                title: i18n("Limit the charge")
                subtitle: i18n("The laptop decides the limit, usually about 60 %")
                enabled: !InputPower.busy
                isOn: page.conservation
                onSwitched: on => InputPower.setConservationMode(on)
            }
            SpinCard {
                visible: page.hasStopThreshold
                enabled: !InputPower.busy
                title: i18n("Stop charging at")
                from: 50; to: 100; suffix: " %"
                value: page.stopThreshold
                onChanged: v => { page.wantStop = v; thresholdApply.restart(); }
                id: stopSpin
            }
            SpinCard {
                visible: page.hasStartThreshold
                enabled: !InputPower.busy
                title: i18n("Start charging below")
                from: 0; to: 99; suffix: " %"
                value: page.startThreshold
                onChanged: v => { page.wantStart = v; thresholdApply.restart(); }
                id: startSpin
            }
            Notice {
                visible: InputPower.error !== ""
                type: "error"
                text: i18n("The charge limit could not be changed: %1", InputPower.error)
            }
            QQC2.Label {
                visible: page.hasStopThreshold && page.stopThreshold < 100
                text: i18n("You may have to unplug and plug in the power again to start charging.")
                color: Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
            }
        }
        Timer {
            id: thresholdApply
            interval: 1200
            // one request (and one password prompt) for both values
            // the cards keep showing the stored values until the change is
            // saved, so the typed ones are held here
            onTriggered: {
                const stop = page.wantStop >= 0 ? page.wantStop : page.stopThreshold;
                const start = page.wantStart >= 0 ? page.wantStart : page.startThreshold;
                InputPower.setChargeThresholds(page.hasStartThreshold ? Math.min(start, stop - 1) : -1, stop);
                page.wantStop = -1;
                page.wantStart = -1;
            }
        }

        // ---- Other -----------------------------------------------------
        SectionLabel { text: i18n("More") }
        SwitchCard {
            iconName: "media-playback-pause"
            title: i18n("Pause media players when going to sleep")
            isOn: page.global("General", "pausePlayersOnSuspend", true) === true
            onSwitched: on => page.setGlobal("General", "pausePlayersOnSuspend", on)
        }
        SettingCard {
            iconName: "system-lock-screen"
            title: i18n("Lock screen")
            subtitle: i18n("When the screen locks")
            onClicked: page.moduleClicked("@lockscreen")
        }
        SettingCard {
            iconName: "system-log-out"
            title: i18n("Sign in and out")
            subtitle: i18n("Restore apps, confirm signing out")
            onClicked: page.moduleClicked("@session")
        }
        SettingCard {
            iconName: "notifications"
            title: i18n("Notifications")
            subtitle: i18n("Messages about the battery")
            onClicked: page.moduleClicked("@notifications")
        }
    }

    // ---- Level: batteries ----------------------------------------------
    function batteryKind(type) {
        return ({ 2: i18n("Battery"), 3: i18n("UPS"), 4: i18n("Monitor"), 5: i18n("Mouse"), 6: i18n("Keyboard"), 7: i18n("PDA"), 8: i18n("Phone"), 12: i18n("Gaming input"), 13: i18n("Pen"), 17: i18n("Headset"), 18: i18n("Speakers"), 19: i18n("Headphones") })[type] || i18n("Device");
    }
    function stateText(s) {
        return ({ 1: i18n("Charging"), 2: i18n("Discharging"), 3: i18n("Empty"), 4: i18n("Fully charged"), 5: i18n("Not charging"), 6: i18n("Not charging") })[s] || i18n("Unknown");
    }
    function technology(t) {
        return ({ 1: i18n("Lithium ion"), 2: i18n("Lithium polymer"), 3: i18n("Lithium iron phosphate"), 4: i18n("Lead acid"), 5: i18n("Nickel cadmium"), 6: i18n("Nickel metal hydride") })[t] || i18n("Unknown");
    }
    ColumnLayout {
        visible: page.level === "batteries"
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: page.level === "batteries" ? InputPower.batteries : []
            delegate: Card {
                id: bat
                required property var modelData
                readonly property var hist: modelData.type === 2 ? InputPower.history(modelData.path, "charge", 2 * 24 * 3600) : []
                Layout.fillWidth: true
                RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon { source: "battery-good"; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                    QQC2.Label {
                        textFormat: Text.PlainText
                        text: (bat.modelData.vendor ? bat.modelData.vendor + " " : "") + (bat.modelData.model || page.batteryKind(bat.modelData.type))
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    QQC2.Label { text: i18nc("percent", "%1 %", Math.round(bat.modelData.percentage)) }
                }
                UsageBar { value: bat.modelData.percentage / 100; Layout.fillWidth: true }
                // charge of the last two days
                Canvas {
                    visible: bat.hist.length > 1
                    Layout.fillWidth: true
                    implicitHeight: Kirigami.Units.gridUnit * 6
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const h = bat.hist;
                        if (h.length < 2) return;
                        const t0 = h[0].time, t1 = h[h.length - 1].time;
                        ctx.strokeStyle = Style.accent;
                        ctx.lineWidth = 2;
                        ctx.beginPath();
                        h.forEach((p, i) => {
                            const x = (p.time - t0) / Math.max(1, t1 - t0) * width;
                            const y = height - p.value / 100 * (height - 2) - 1;
                            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                        });
                        ctx.stroke();
                    }
                }
                InfoRow { label: i18n("Kind"); value: page.batteryKind(bat.modelData.type) }
                InfoRow { label: i18n("State"); value: page.stateText(bat.modelData.state) }
                InfoRow { visible: bat.modelData.capacity > 0; label: i18n("Health"); value: i18nc("percent", "%1 %", Math.round(bat.modelData.capacity)) }
                InfoRow { visible: bat.modelData.energyFull > 0; label: i18n("Capacity"); value: i18n("%1 Wh of %2 Wh when new", Math.round(bat.modelData.energyFull * 10) / 10, Math.round(bat.modelData.energyFullDesign * 10) / 10) }
                InfoRow { visible: bat.modelData.energyRate > 0; label: i18n("Power use"); value: i18n("%1 W", Math.round(bat.modelData.energyRate * 10) / 10) }
                InfoRow { visible: bat.modelData.technology > 0; label: i18n("Technology"); value: page.technology(bat.modelData.technology) }
                InfoRow { visible: bat.modelData.type === 2; label: i18n("Rechargeable"); value: bat.modelData.rechargeable ? i18n("Yes") : i18n("No") }
                InfoRow { visible: !!bat.modelData.serial; label: i18n("Serial number"); value: bat.modelData.serial }
            }
        }
    }
}
