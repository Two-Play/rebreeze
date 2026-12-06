/*
    The settings of one power profile ("AC", "Battery", "LowBattery") of
    the Power page: when the screen dims and turns off, when the PC
    sleeps, the buttons and the lid, brightness, power mode and commands
    to run. Same keys in powerdevilrc ([AC][Display] …) as the KDE power
    module; PowerDevil re-reads the file after every change.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    property string profile: "AC"
    // {action id: bool} from PowerDevil
    property var supported: ({})
    property bool lidPresent: false
    property bool hasBattery: false
    // [{value, text}] of the sleep modes the system can do
    property var sleepModes: []
    property var powerProfiles: []
    // actions the system can do: {1: sleep, 2: hibernate}
    property bool canSleep: true
    property bool canHibernate: false

    spacing: 4
    Layout.fillWidth: true

    readonly property string pm: "org.kde.Solid.PowerManagement"
    // defaults of PowerDevil on a desktop or laptop
    readonly property var defaults: ({
        "AC": { dim: 300, off: 600, offLocked: 60, sleep: 900, brightness: 70, keyboard: 50, specific: false, kbdSpecific: false, profile: "" },
        "Battery": { dim: 120, off: 300, offLocked: 60, sleep: 600, brightness: 50, keyboard: 50, specific: false, kbdSpecific: false, profile: "" },
        "LowBattery": { dim: 60, off: 120, offLocked: 60, sleep: 300, brightness: 30, keyboard: 0, specific: true, kbdSpecific: true, profile: "power-saver" }
    })[profile]

    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("powerdevilrc", profile + "/" + group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("powerdevilrc", profile + "/" + group, key, value);
        Sys.call("session", pm, "/org/kde/Solid/PowerManagement", pm, "reparseConfiguration");
        Sys.call("session", pm, "/org/kde/Solid/PowerManagement", pm, "refreshStatus");
    }

    // PowerDevil's action numbers
    readonly property var actionNames: ({
        0: i18n("Do nothing"), 1: i18n("Sleep"), 2: i18n("Hibernate"), 8: i18n("Shut down"),
        16: i18n("Show the logout screen"), 32: i18n("Lock the screen"), 64: i18n("Turn off the screen")
    })
    function actions(list) {
        return list.filter(v => (v !== 1 || root.canSleep) && (v !== 2 || root.canHibernate))
            .map(v => ({ value: v, text: actionNames[v] }));
    }

    readonly property int dimValue: get("Display", "DimDisplayWhenIdle", true) ? get("Display", "DimDisplayIdleTimeoutSec", defaults.dim) : 0
    readonly property int offValue: get("Display", "TurnOffDisplayWhenIdle", true) ? get("Display", "TurnOffDisplayIdleTimeoutSec", defaults.off) : 0
    readonly property int suspendAction: get("SuspendAndShutdown", "AutoSuspendAction", 1)

    // ---- Screen --------------------------------------------------------
    SectionLabel {
        first: true
        text: i18n("Screen")
        visible: root.supported["DimDisplay"] !== false || root.supported["DPMSControl"] !== false
    }
    InputDurationCard {
        objectName: "dim"
        visible: root.supported["DimDisplay"] !== false
        iconName: "brightness-low"
        title: i18n("Dim the screen after")
        presets: [30, 60, 120, 300, 600, 900, 1800]
        never: 0
        value: root.dimValue
        onActivated: v => {
            root.set("Display", "DimDisplayWhenIdle", v > 0);
            if (v > 0) root.set("Display", "DimDisplayIdleTimeoutSec", v);
        }
    }
    Notice {
        visible: root.dimValue > 0 && root.offValue > 0 && root.dimValue >= root.offValue
        type: "warning"
        text: i18n("The screen will not dim, because it turns off sooner.")
    }
    ExpanderCard {
        visible: root.supported["DPMSControl"] !== false
        iconName: "monitor"
        title: i18n("Turn off the screen")
        subtitle: root.offValue > 0 ? i18n("%1; when locked after %2", turnOff.format(root.offValue), lockedOff.format(root.get("Display", "TurnOffDisplayIdleTimeoutWhenLockedSec", root.defaults.offLocked)))
                                    : i18n("Never")
        expanded: true
        InputDurationCard {
            id: turnOff
            objectName: "turnOff"
            title: i18n("While unlocked")
            presets: [60, 120, 300, 600, 900, 1800, 3600]
            never: 0
            value: root.offValue
            onActivated: v => {
                root.set("Display", "TurnOffDisplayWhenIdle", v > 0);
                if (v > 0) root.set("Display", "TurnOffDisplayIdleTimeoutSec", v);
            }
        }
        InputDurationCard {
            id: lockedOff
            enabled: root.offValue > 0
            title: i18n("When the screen is locked")
            presets: [10, 20, 30, 60, 120, 300]
            extra: [{ value: -1, text: i18n("Like when unlocked") }, { value: 0, text: i18n("At once") }]
            value: root.get("Display", "TurnOffDisplayIdleTimeoutWhenLockedSec", root.defaults.offLocked)
            onActivated: v => root.set("Display", "TurnOffDisplayIdleTimeoutWhenLockedSec", v)
        }
    }
    ExpanderCard {
        visible: root.supported["ScreenBrightnessControl"] === true
        iconName: "brightness-high"
        title: i18n("Set the screen brightness")
        subtitle: i18n("When this profile starts")
        switchable: true
        isOn: root.get("Display", "UseProfileSpecificDisplayBrightness", root.defaults.specific) === true
        onSwitched: on => root.set("Display", "UseProfileSpecificDisplayBrightness", on)
        SliderCard {
            enabled: root.get("Display", "UseProfileSpecificDisplayBrightness", root.defaults.specific) === true
            title: i18n("Brightness")
            from: 1; to: 100
            value: root.get("Display", "DisplayBrightness", root.defaults.brightness)
            valueText: i18nc("percent", "%1 %", Math.round(value))
            onChanged: v => root.set("Display", "DisplayBrightness", Math.round(v))
        }
    }
    ExpanderCard {
        visible: root.supported["KeyboardBrightnessControl"] === true
        iconName: "input-keyboard-brightness"
        title: i18n("Set the keyboard light")
        subtitle: i18n("When this profile starts")
        switchable: true
        isOn: root.get("Keyboard", "UseProfileSpecificKeyboardBrightness", root.defaults.kbdSpecific) === true
        onSwitched: on => root.set("Keyboard", "UseProfileSpecificKeyboardBrightness", on)
        SliderCard {
            enabled: root.get("Keyboard", "UseProfileSpecificKeyboardBrightness", root.defaults.kbdSpecific) === true
            title: i18n("Keyboard light")
            from: 0; to: 100
            value: root.get("Keyboard", "KeyboardBrightness", root.defaults.keyboard)
            valueText: i18nc("percent", "%1 %", Math.round(value))
            onChanged: v => root.set("Keyboard", "KeyboardBrightness", Math.round(v))
        }
    }

    // ---- Sleep ---------------------------------------------------------
    SectionLabel {
        text: i18n("Sleep")
        visible: root.supported["SuspendSession"] !== false || root.supported["HandleButtonEvents"] !== false
    }
    ExpanderCard {
        visible: root.supported["SuspendSession"] !== false
        iconName: "system-suspend"
        title: i18n("When the PC is not used")
        subtitle: root.suspendAction === 0 ? i18n("Do nothing")
            : i18n("%1 after %2", root.actionNames[root.suspendAction] || "", idle.format(root.get("SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", root.defaults.sleep)))
        expanded: true
        ComboCard {
            objectName: "idleAction"
            title: i18n("What happens")
            model: root.actions([0, 1, 2, 8])
            value: root.suspendAction
            onActivated: v => root.set("SuspendAndShutdown", "AutoSuspendAction", v)
        }
        InputDurationCard {
            id: idle
            objectName: "idleTime"
            enabled: root.suspendAction !== 0
            title: i18n("After")
            presets: [60, 300, 600, 900, 1800, 3600, 7200]
            value: root.get("SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", root.defaults.sleep)
            onActivated: v => root.set("SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", v)
        }
    }
    Notice {
        visible: root.supported["SuspendSession"] !== false && root.profile !== "AC"
                 && (root.suspendAction === 0 || root.get("SuspendAndShutdown", "AutoSuspendIdleTimeoutSec", root.defaults.sleep) > 1200)
        text: root.suspendAction === 0 ? i18n("Without sleeping, the battery runs down sooner.") : i18n("A long time until sleeping runs the battery down sooner.")
    }
    ComboCard {
        visible: root.supported["HandleButtonEvents"] !== false
        iconName: "system-shutdown"
        title: i18n("When the power button is pressed")
        model: root.actions([0, 1, 2, 8, 16, 32, 64])
        value: root.get("SuspendAndShutdown", "PowerButtonAction", 16)
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => root.set("SuspendAndShutdown", "PowerButtonAction", v)
    }
    ExpanderCard {
        visible: root.supported["HandleButtonEvents"] !== false && root.lidPresent
        iconName: "computer-laptop"
        title: i18n("When the lid is closed")
        subtitle: root.actionNames[root.get("SuspendAndShutdown", "LidAction", 1)] || ""
        ComboCard {
            title: i18n("What happens")
            model: root.actions([0, 1, 2, 8, 32, 64])
            value: root.get("SuspendAndShutdown", "LidAction", 1)
            onActivated: v => root.set("SuspendAndShutdown", "LidAction", v)
        }
        SwitchCard {
            title: i18n("Even when an external screen is connected")
            isOn: root.get("SuspendAndShutdown", "InhibitLidActionWhenExternalMonitorPresent", true) !== true
            onSwitched: on => root.set("SuspendAndShutdown", "InhibitLidActionWhenExternalMonitorPresent", !on)
        }
    }
    RadioCard {
        visible: root.sleepModes.length > 1
        iconName: "system-suspend-hibernate"
        title: i18n("When sleeping, enter")
        model: root.sleepModes
        value: root.get("SuspendAndShutdown", "SleepMode", 1)
        onActivated: v => root.set("SuspendAndShutdown", "SleepMode", v)
    }

    // ---- Other ---------------------------------------------------------
    SectionLabel {
        text: i18n("Other")
        visible: root.powerProfiles.length > 1 || root.supported["RunScript"] === true
    }
    ComboCard {
        visible: root.supported["PowerProfile"] !== false && root.powerProfiles.length > 1
        iconName: "speedometer"
        title: i18n("Switch to power mode")
        subtitle: i18n("When this profile starts")
        model: [{ value: "", text: i18n("Leave unchanged") }].concat(root.powerProfiles)
        value: String(root.get("Performance", "PowerProfile", root.defaults.profile))
        onActivated: v => root.set("Performance", "PowerProfile", v)
    }
    ExpanderCard {
        visible: root.supported["RunScript"] === true
        iconName: "system-run"
        title: i18n("Run a command")
        subtitle: [root.get("RunScript", "ProfileLoadCommand", ""), root.get("RunScript", "ProfileUnloadCommand", ""), root.get("RunScript", "IdleTimeoutCommand", "")].some(c => c !== "")
            ? i18n("Set") : i18n("None")
        TextCard {
            visible: root.hasBattery
            title: i18n("When this profile starts")
            placeholder: i18n("Command or script")
            text: root.get("RunScript", "ProfileLoadCommand", "")
            onAccepted: t => root.set("RunScript", "ProfileLoadCommand", t)
        }
        TextCard {
            visible: root.hasBattery
            title: i18n("When this profile ends")
            placeholder: i18n("Command or script")
            text: root.get("RunScript", "ProfileUnloadCommand", "")
            onAccepted: t => root.set("RunScript", "ProfileUnloadCommand", t)
        }
        TextCard {
            title: i18n("When the PC is not used")
            placeholder: i18n("Command or script")
            text: root.get("RunScript", "IdleTimeoutCommand", "")
            onAccepted: t => root.set("RunScript", "IdleTimeoutCommand", t)
        }
        InputDurationCard {
            enabled: root.get("RunScript", "IdleTimeoutCommand", "") !== ""
            title: i18n("After")
            presets: [60, 300, 600, 900, 1800, 3600]
            value: root.get("RunScript", "RunScriptIdleTimeoutSec", 600)
            onActivated: v => root.set("RunScript", "RunScriptIdleTimeoutSec", v)
        }
    }
}
