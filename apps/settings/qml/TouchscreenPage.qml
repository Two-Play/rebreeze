/*
    Own page "Touch screen", replaces the KDE module kcm_touchscreen: per
    touch screen whether it is used and which display it belongs to (so a
    touch lands where the finger is). Through KWin's input device interface
    (InputDevices), which stores it like for the KDE module.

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
    area: "devices"
    title: i18n("Touch screen")

    readonly property var devices: { InputDevices.revision; return InputDevices.ofKind("touch"); }
    readonly property var screens: {
        try {
            return (JSON.parse(Sys.run("kscreen-doctor", ["-j"]) || "{}").outputs || []).filter(o => o.connected);
        } catch (e) {
            return [];
        }
    }
    function val(sys, prop) {
        InputDevices.revision;
        return InputDevices.get(sys, prop);
    }

    QQC2.Label {
        visible: page.devices.length === 0
        text: i18n("No touch screen found.")
        color: Style.subText
    }
    QQC2.Label {
        visible: page.devices.length > 0
        text: i18n("A touch screen must belong to the display it is built into, so a touch lands under the finger.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: page.devices
        delegate: ExpanderCard {
            id: dev
            required property var modelData
            iconName: "input-tablet"
            title: modelData.name
            subtitle: page.val(modelData.sysName, "enabled") === false ? i18n("Off")
                : String(page.val(modelData.sysName, "outputName") || "") || i18n("Display chosen by itself")
            expanded: true
            SwitchCard {
                visible: page.val(dev.modelData.sysName, "supportsDisableEvents") === true
                title: i18n("Use this touch screen")
                isOn: page.val(dev.modelData.sysName, "enabled") !== false
                onSwitched: on => InputDevices.set(dev.modelData.sysName, "enabled", on)
            }
            ComboCard {
                title: i18n("Display")
                model: [{ value: "", text: i18n("Choose by itself") }].concat(
                    page.screens.map(s => ({ value: s.name, text: (Sys.monitorName(s.name) || s.name) + " (" + s.name + ")" })))
                value: String(page.val(dev.modelData.sysName, "outputName") || "")
                comboWidth: Kirigami.Units.gridUnit * 14
                onActivated: v => InputDevices.set(dev.modelData.sysName, "outputName", v)
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "transform-move"
        title: i18n("Screen edges")
        subtitle: i18n("Swipe from the edges of a touch screen")
        onClicked: page.moduleClicked("@screenedges")
    }
    SettingCard {
        iconName: "input-keyboard-virtual"
        title: i18n("On-screen keyboard")
        subtitle: i18n("Keyboard on the screen for touch input")
        onClicked: page.moduleClicked("@virtualkeyboard")
    }
}
