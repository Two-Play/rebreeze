/*
    "Pointer" and "Screen reader" parts of the Accessibility page: moving
    the pointer with the number pad (kaccessrc [Mouse], read by KWin),
    clicking by holding the pointer still (KWin's dwell click effect) and
    the Orca screen reader (kded's screen reader module and the GNOME
    setting Orca reads, like the KDE module).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: part
    required property var page
    spacing: 4
    Layout.fillWidth: true

    function key(name, fallback) { return page.access("Mouse", name, fallback); }
    function set(name, value) { page.setAccess("Mouse", name, value); }
    readonly property bool mouseKeys: key("MouseKeys", false) === true
    readonly property bool dwell: page.effectOn("dwellclicker")
    function dwellKey(name, fallback) { return page.get("kwinrc", "Effect-dwellclicker", name, fallback); }

    readonly property bool orcaInstalled: Sys.hasProgram("orca")
    // kded's module knows whether Orca runs; kaccessrc keeps the choice
    readonly property bool readerOn: {
        Sys.revision;
        // asked only when kded runs (a call would start it otherwise)
        const running = Sys.call("session", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", ["org.kde.kded6"]) === true;
        const v = !running ? undefined : Sys.call("session", "org.kde.kded6", "/modules/screenreader", "org.kde.screenreader", "enabled");
        return v === undefined || v === null ? page.access("ScreenReader", "Enabled", false) === true : v === true;
    }
    function setReader(on) {
        Sys.write("kaccessrc", "ScreenReader", "Enabled", on);
        Sys.run("gsettings", ["set", "org.gnome.desktop.a11y.applications", "screen-reader-enabled", on ? "true" : "false"]);
        Sys.callAsync("session", "org.kde.kded6", "/modules/screenreader", "org.kde.screenreader", "setEnabled", [on]);
        readerLater.restart();
    }
    Timer { id: readerLater; interval: 800; onTriggered: Sys.touch() }

    SectionLabel { text: i18n("Pointer") }
    ExpanderCard {
        iconName: "input-mouse"
        title: i18n("Mouse keys")
        subtitle: i18n("Move the pointer with the number pad; 5 clicks")
        switchable: true
        isOn: part.mouseKeys
        onSwitched: on => part.set("MouseKeys", on)
        SpinCard {
            title: i18n("Wait before speeding up")
            enabled: part.mouseKeys
            from: 1; to: 490; stepSize: 10
            suffix: " ms"
            value: Number(part.key("MKDelay", 160))
            onChanged: v => part.set("MKDelay", v)
        }
        SpinCard {
            title: i18n("Move every")
            subtitle: i18n("Time between two steps while a key is held")
            enabled: part.mouseKeys
            from: 1; to: 130; stepSize: 5
            suffix: " ms"
            value: Number(part.key("MKInterval", 40))
            onChanged: v => part.set("MKInterval", v)
        }
        SpinCard {
            title: i18n("Steps until full speed")
            enabled: part.mouseKeys
            from: 1; to: 100
            value: Number(part.key("MKTimeToMax", 30))
            onChanged: v => part.set("MKTimeToMax", v)
        }
        SpinCard {
            title: i18n("Full speed")
            enabled: part.mouseKeys
            from: 1; to: 100
            value: Number(part.key("MKMaxSpeed", 30))
            onChanged: v => part.set("MKMaxSpeed", v)
        }
        SpinCard {
            title: i18n("Acceleration curve")
            subtitle: i18n("0 is even; higher values speed up later")
            enabled: part.mouseKeys
            from: -1000; to: 5000; stepSize: 100
            value: Number(part.key("MKCurve", 0))
            onChanged: v => part.set("MKCurve", v)
        }
    }
    ExpanderCard {
        iconName: "input-mouse-click-left"
        title: i18n("Click by holding still")
        subtitle: i18n("Clicks by itself when the pointer stops moving")
        switchable: true
        isOn: part.dwell
        onSwitched: on => part.page.setEffect("dwellclicker", on)
        SpinCard {
            title: i18n("Counts as still within")
            subtitle: i18n("Smaller movements are ignored")
            enabled: part.dwell
            from: 0; to: 100
            suffix: " px"
            value: Number(part.dwellKey("MotionThreshold", 10))
            onChanged: v => part.page.setEffectKey("dwellclicker", "MotionThreshold", v)
        }
        SpinCard {
            title: i18n("Wait before starting")
            enabled: part.dwell
            from: 0; to: 30000; stepSize: 100
            suffix: " ms"
            value: Number(part.dwellKey("DelayTime", 500))
            onChanged: v => part.page.setEffectKey("dwellclicker", "DelayTime", v)
        }
        SpinCard {
            title: i18n("Hold still for")
            subtitle: i18n("A ring fills up during this time, then it clicks")
            enabled: part.dwell
            from: 0; to: 30000; stepSize: 100
            suffix: " ms"
            value: Number(part.dwellKey("DwellTime", 1000))
            onChanged: v => part.page.setEffectKey("dwellclicker", "DwellTime", v)
        }
        ColorCard {
            title: i18n("Ring colour")
            enabled: part.dwell
            color: part.page.toColor(part.dwellKey("DwellColor", ""), Kirigami.Theme.highlightColor)
            onPicked: c => part.page.setEffectKey("dwellclicker", "DwellColor", part.page.fromColor(c))
        }
    }
    SettingCard {
        iconName: "input-keyboard-virtual"
        title: i18n("On-screen keyboard")
        subtitle: i18n("Type with the mouse or by touch")
        onClicked: part.page.moduleClicked("@virtualkeyboard")
    }

    SectionLabel { text: i18n("Screen reader") }
    Notice {
        visible: !part.orcaInstalled
        type: "warning"
        text: i18n("The Orca screen reader is not installed. Install it to have the screen read aloud.")
    }
    SwitchCard {
        visible: part.orcaInstalled
        iconName: "preferences-desktop-text-to-speech"
        title: i18n("Screen reader")
        subtitle: i18n("Orca reads out what is on the screen; Meta + Alt + S turns it on and off")
        isOn: part.readerOn
        onSwitched: on => part.setReader(on)
    }
    SettingCard {
        visible: part.orcaInstalled
        iconName: "configure"
        title: i18n("Orca settings")
        subtitle: i18n("Voice, speed and what is read out")
        onClicked: Sys.start("orca", ["--setup"])
    }
}
