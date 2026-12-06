/*
    "Keyboard" part of the Accessibility page: sticky keys, slow keys,
    bounce keys and the feedback for modifier and lock keys. kaccessrc
    [Keyboard] like in the KDE module; KWin's keyboard aids read it.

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

    function key(name, fallback) { return page.access("Keyboard", name, fallback); }
    function set(name, value) { page.setAccess("Keyboard", name, value); }
    readonly property bool sticky: key("StickyKeys", false) === true
    readonly property bool slow: key("SlowKeys", false) === true
    readonly property bool bounce: key("BounceKeys", false) === true

    SectionLabel { text: i18n("Keyboard") }
    ExpanderCard {
        iconName: "input-keyboard"
        title: i18n("Sticky keys")
        subtitle: i18n("Press shortcuts one key after the other")
        switchable: true
        isOn: part.sticky
        onSwitched: on => part.set("StickyKeys", on)
        SwitchCard {
            title: i18n("Lock keys pressed twice")
            subtitle: i18n("Pressing Shift twice keeps it held until you press it again")
            enabled: part.sticky
            isOn: part.key("StickyKeysLatch", true) === true
            onSwitched: on => part.set("StickyKeysLatch", on)
        }
        SwitchCard {
            title: i18n("Turn off when two keys are held together")
            enabled: part.sticky
            isOn: part.key("StickyKeysAutoOff", false) === true
            onSwitched: on => part.set("StickyKeysAutoOff", on)
        }
        SwitchCard {
            title: i18n("Beep when a modifier key is used")
            enabled: part.sticky
            isOn: part.key("StickyKeysBeep", false) === true
            onSwitched: on => part.set("StickyKeysBeep", on)
        }
    }
    ExpanderCard {
        iconName: "chronometer"
        title: i18n("Slow keys")
        subtitle: i18n("A key counts only when it is held for a moment")
        switchable: true
        isOn: part.slow
        onSwitched: on => part.set("SlowKeys", on)
        SpinCard {
            title: i18n("Hold for")
            enabled: part.slow
            from: 100; to: 10000; stepSize: 50
            suffix: " ms"
            value: Number(part.key("SlowKeysDelay", 500))
            onChanged: v => part.set("SlowKeysDelay", v)
        }
        SwitchCard {
            title: i18n("Beep when a key is pressed")
            enabled: part.slow
            isOn: part.key("SlowKeysPressBeep", true) === true
            onSwitched: on => part.set("SlowKeysPressBeep", on)
        }
        SwitchCard {
            title: i18n("Beep when a key is accepted")
            enabled: part.slow
            isOn: part.key("SlowKeysAcceptBeep", true) === true
            onSwitched: on => part.set("SlowKeysAcceptBeep", on)
        }
        SwitchCard {
            title: i18n("Beep when a key is rejected")
            enabled: part.slow
            isOn: part.key("SlowKeysRejectBeep", true) === true
            onSwitched: on => part.set("SlowKeysRejectBeep", on)
        }
    }
    ExpanderCard {
        iconName: "media-playlist-repeat"
        title: i18n("Bounce keys")
        subtitle: i18n("Ignore a key pressed again right away")
        switchable: true
        isOn: part.bounce
        onSwitched: on => part.set("BounceKeys", on)
        SpinCard {
            title: i18n("Ignore repeats within")
            enabled: part.bounce
            from: 5; to: 10000; stepSize: 50
            suffix: " ms"
            value: Number(part.key("BounceKeysDelay", 500))
            onChanged: v => part.set("BounceKeysDelay", v)
        }
        SwitchCard {
            title: i18n("Beep when a key is ignored")
            enabled: part.bounce
            isOn: part.key("BounceKeysRejectBeep", true) === true
            onSwitched: on => part.set("BounceKeysRejectBeep", on)
        }
    }
    ExpanderCard {
        iconName: "input-caps-on"
        title: i18n("Modifier and lock keys")
        subtitle: i18n("Signals for Shift, Ctrl, Caps Lock and Num Lock")
        SwitchCard {
            title: i18n("Beep when a lock key is used")
            subtitle: i18n("Caps Lock, Num Lock and Scroll Lock")
            isOn: part.key("ToggleKeysBeep", false) === true
            onSwitched: on => part.set("ToggleKeysBeep", on)
        }
        SwitchCard {
            title: i18n("Show a notification")
            subtitle: i18n("When a modifier or lock key is used")
            isOn: part.key("kNotifyModifiers", false) === true
            onSwitched: on => part.set("kNotifyModifiers", on)
        }
        SettingCard {
            title: i18n("Notification sounds and pop-ups")
            subtitle: i18n("Set up how these notifications appear")
            onClicked: part.page.moduleClicked("@notifications")
        }
    }
}
