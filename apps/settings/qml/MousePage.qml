/*
    Own page "Mouse & touchpad", replaces the KDE modules kcm_mouse and
    kcm_touchpad: pick mouse or touchpad on top (and the device, if there
    are several), below every libinput setting the device has: on/off,
    buttons, pointer speed and acceleration, scrolling, tapping, the
    right-click and middle-click method; for mice also the extra buttons
    (a level of their own). Settings are per device like in the KDE
    modules; KWin applies them at once and stores them (InputDevices).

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
    title: i18n("Mouse & touchpad")

    // "mouse" or "touchpad" (set by the window when opened as kcm_touchpad)
    property string kind: "mouse"
    readonly property string what: kind === "touchpad" ? "touchpad" : "mouse"
    readonly property var mice: { InputDevices.revision; return InputDevices.ofKind("mouse"); }
    readonly property var touchpads: { InputDevices.revision; return InputDevices.ofKind("touchpad"); }
    readonly property var devices: what === "touchpad" ? touchpads : mice
    property string chosen: ""
    readonly property string sys: devices.some(d => d.sysName === chosen) ? chosen : (devices.length > 0 ? devices[0].sysName : "")

    // "" or "buttons" (extra mouse buttons)
    property string level: ""
    trail: level === "buttons" ? [i18n("Extra mouse buttons")] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    function val(prop) {
        InputDevices.revision;
        return InputDevices.get(sys, prop);
    }
    function can(prop) {
        return val(prop) === true;
    }
    function set(prop, value) {
        InputDevices.set(sys, prop, value);
    }
    // steps of the scrolling speed, like the KDE modules
    readonly property var scrollSteps: [0.1, 0.3, 0.5, 0.75, 1, 1.5, 2, 3, 4, 5, 7, 9, 12, 15, 20]
    function nearestStep(v) {
        let best = 4;
        for (let i = 0; i < scrollSteps.length; ++i)
            if (Math.abs(scrollSteps[i] - v) < Math.abs(scrollSteps[best] - v)) best = i;
        return best;
    }
    // the extra buttons a mouse has: Qt's button flags above the middle button
    readonly property var extraButtons: {
        const mask = Number(val("supportedButtons") || 0);
        const out = [];
        for (let i = 0; i < 24; ++i)
            if (mask & (0x8 << i)) out.push(i + 1);
        return out;
    }

    // ---- Main level ----------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            Repeater {
                model: [
                    { kind: "mouse", name: i18n("Mouse"), icon: "input-mouse", list: page.mice },
                    { kind: "touchpad", name: i18n("Touchpad"), icon: "input-touchpad", list: page.touchpads }
                ]
                delegate: DeviceTile {
                    required property var modelData
                    readonly property bool present: modelData.list.length > 0
                    Layout.preferredWidth: 1
                    enabled: present
                    iconName: modelData.icon
                    title: modelData.name
                    subtitle: present ? modelData.list.map(d => d.name).join(", ") : i18n("Not connected")
                    current: page.what === modelData.kind
                    onClicked: page.kind = modelData.kind
                }
            }
        }

        QQC2.Label {
            visible: page.devices.length === 0
            text: page.what === "touchpad" ? i18n("No touchpad found.") : i18n("No mouse found.")
            color: Style.subText
        }
        ComboCard {
            visible: page.devices.length > 1
            iconName: page.what === "touchpad" ? "input-touchpad" : "input-mouse"
            title: i18n("Device")
            subtitle: i18n("The settings below are for this device")
            model: page.devices.map(d => ({ value: d.sysName, text: d.name }))
            value: page.sys
            comboWidth: Kirigami.Units.gridUnit * 15
            onActivated: v => page.chosen = v
        }
        SwitchCard {
            visible: page.sys !== "" && page.can("supportsDisableEvents")
            iconName: "dialog-ok"
            title: i18n("Use this device")
            isOn: page.val("enabled") !== false
            onSwitched: on => page.set("enabled", on)
        }
        SwitchCard {
            visible: page.what === "touchpad" && page.can("supportsDisableEventsOnExternalMouse")
            iconName: "input-mouse"
            title: i18n("Turn off while a mouse is connected")
            isOn: page.can("disableEventsOnExternalMouse")
            onSwitched: on => page.set("disableEventsOnExternalMouse", on)
        }
        SwitchCard {
            visible: page.what === "touchpad" && page.can("supportsDisableWhileTyping")
            iconName: "input-keyboard"
            title: i18n("Turn off while typing")
            subtitle: i18n("Ignores accidental touches with the palm")
            isOn: page.can("disableWhileTyping")
            onSwitched: on => page.set("disableWhileTyping", on)
        }

        // ---- Pointer ---------------------------------------------------
        SectionLabel { visible: page.sys !== ""; text: i18n("Pointer") }
        SliderCard {
            objectName: "speed"
            visible: page.can("supportsPointerAcceleration")
            iconName: "transform-move"
            title: i18n("Pointer speed")
            subtitle: i18n("How far the pointer moves")
            from: -100; to: 100
            value: Math.round(Number(page.val("pointerAcceleration") || 0) * 100)
            valueText: (value > 0 ? "+" : "") + Math.round(value) + " %"
            onChanged: v => page.set("pointerAcceleration", Math.round(v) / 100)
        }
        SwitchCard {
            objectName: "acceleration"
            visible: page.can("supportsPointerAccelerationProfileAdaptive") && page.can("supportsPointerAccelerationProfileFlat")
            iconName: "office-chart-line"
            title: i18n("Enhance pointer precision")
            subtitle: i18n("Fast movements take the pointer further (acceleration)")
            isOn: page.can("pointerAccelerationProfileAdaptive")
            onSwitched: on => {
                page.set("pointerAccelerationProfileAdaptive", on);
                page.set("pointerAccelerationProfileFlat", !on);
            }
        }

        // ---- Buttons ---------------------------------------------------
        SectionLabel { visible: page.sys !== ""; text: i18n("Buttons") }
        SettingCard {
            objectName: "primary"
            visible: page.can("supportsLeftHanded")
            iconName: "input-mouse-click-left"
            title: page.what === "touchpad" ? i18n("Primary button") : i18n("Primary mouse button")
            subtitle: i18n("Set it to right for left-handed use")
            chevron: false
            RowLayout {
                spacing: 0
                readonly property bool leftPrimary: !page.val("leftHanded")
                QQC2.ButtonGroup { id: handGroup }
                QQC2.Button {
                    text: i18n("Left")
                    QQC2.ButtonGroup.group: handGroup
                    Accessible.name: i18n("Left button is the main button")
                    checkable: true
                    checked: parent.leftPrimary
                    highlighted: checked
                    onClicked: page.set("leftHanded", false)
                }
                QQC2.Button {
                    text: i18n("Right")
                    QQC2.ButtonGroup.group: handGroup
                    Accessible.name: i18n("Right button is the main button")
                    checkable: true
                    checked: !parent.leftPrimary
                    highlighted: checked
                    onClicked: page.set("leftHanded", true)
                }
            }
        }
        SwitchCard {
            objectName: "middleEmulation"
            visible: page.what === "mouse" && page.can("supportsMiddleEmulation")
            iconName: "input-mouse-click-middle"
            title: i18n("Press left and right together for a middle click")
            subtitle: i18n("Makes every click 50 ms slower")
            isOn: page.can("middleEmulation")
            onSwitched: on => page.set("middleEmulation", on)
        }
        SettingCard {
            visible: page.what === "mouse" && page.extraButtons.length > 0
            iconName: "input-mouse"
            title: i18n("Extra mouse buttons")
            subtitle: i18n("Let side buttons type keys or click")
            onClicked: page.level = "buttons"
        }

        // ---- Clicking (touchpad) ---------------------------------------
        SectionLabel { visible: page.what === "touchpad" && page.sys !== ""; text: i18n("Clicking") }
        RadioCard {
            objectName: "rightClick"
            visible: page.what === "touchpad" && page.can("supportsClickMethodAreas") && page.can("supportsClickMethodClickfinger")
            iconName: "input-mouse-click-right"
            title: i18n("Right-click by")
            model: [
                { value: "areas", text: i18n("Pressing the bottom right corner"),
                  subtitle: page.can("middleEmulation") ? i18n("Middle click: press both bottom corners") : i18n("Middle click: press the bottom middle") },
                { value: "fingers", text: i18n("Pressing with two fingers"),
                  subtitle: i18n("Middle click: press with three fingers") }
            ]
            value: page.can("clickMethodClickfinger") ? "fingers" : "areas"
            onActivated: v => {
                page.set("clickMethodAreas", v === "areas");
                page.set("clickMethodClickfinger", v === "fingers");
            }
        }
        RadioCard {
            visible: page.what === "touchpad" && page.can("clickMethodAreas") && page.can("supportsMiddleEmulation")
            iconName: "input-mouse-click-middle"
            title: i18n("Middle-click by")
            model: [
                { value: false, text: i18n("Pressing the bottom middle") },
                { value: true, text: i18n("Pressing both bottom corners") }
            ]
            value: page.can("middleEmulation")
            onActivated: v => page.set("middleEmulation", v)
        }

        // ---- Tapping (touchpad) ----------------------------------------
        ExpanderCard {
            visible: page.what === "touchpad" && Number(page.val("tapFingerCount") || 0) > 0
            objectName: "tapping"
            iconName: "input-touchpad"
            title: i18n("Tap to click")
            subtitle: i18n("A light tap counts as a click")
            switchable: true
            isOn: page.can("tapToClick")
            expanded: page.can("tapToClick")
            onSwitched: on => { page.set("tapToClick", on); expanded = on; }
            SwitchCard {
                enabled: page.can("tapToClick")
                title: i18n("Tap and drag")
                subtitle: i18n("Tap, then touch again and move to drag")
                isOn: page.can("tapAndDrag")
                onSwitched: on => page.set("tapAndDrag", on)
            }
            SwitchCard {
                enabled: page.can("tapToClick") && page.can("tapAndDrag")
                title: i18n("Drag lock")
                subtitle: i18n("Lifting the finger briefly does not end the drag")
                isOn: page.can("tapDragLock")
                onSwitched: on => page.set("tapDragLock", on)
            }
            RadioCard {
                enabled: page.can("tapToClick")
                visible: page.can("supportsLmrTapButtonMap") && Number(page.val("tapFingerCount") || 0) > 1
                title: i18n("Two-finger tap")
                model: [
                    { value: false, text: Number(page.val("tapFingerCount") || 0) > 2 ? i18n("Right click (three fingers: middle click)") : i18n("Right click") },
                    { value: true, text: Number(page.val("tapFingerCount") || 0) > 2 ? i18n("Middle click (three fingers: right click)") : i18n("Middle click") }
                ]
                value: page.can("lmrTapButtonMap")
                onActivated: v => page.set("lmrTapButtonMap", v)
            }
        }

        // ---- Scrolling -------------------------------------------------
        SectionLabel { visible: page.sys !== ""; text: i18n("Scrolling") }
        SliderCard {
            objectName: "scrollSpeed"
            visible: page.sys !== ""
            iconName: "transform-scale"
            title: i18n("Scrolling speed")
            subtitle: page.what === "mouse" ? i18n("Distance per notch of the wheel") : i18n("Distance per finger movement")
            from: 0; to: page.scrollSteps.length - 1; stepSize: 1
            value: page.nearestStep(Number(page.val("scrollFactor") || 1))
            valueText: "× " + page.scrollSteps[Math.round(value)]
            fromText: i18n("Slower")
            toText: i18n("Faster")
            onChanged: v => page.set("scrollFactor", page.scrollSteps[Math.round(v)])
        }
        SwitchCard {
            objectName: "natural"
            visible: page.can("supportsNaturalScroll")
            iconName: "view-refresh"
            title: i18n("Natural scrolling")
            subtitle: i18n("The content follows the fingers, like on a phone")
            isOn: page.can("naturalScroll")
            onSwitched: on => page.set("naturalScroll", on)
        }
        RadioCard {
            visible: page.what === "touchpad" && page.can("supportsScrollTwoFinger") && page.can("supportsScrollEdge")
            iconName: "transform-move-vertical"
            title: i18n("Scroll by")
            model: [
                { value: "two", text: i18n("Moving two fingers anywhere") },
                { value: "edge", text: i18n("Moving one finger along the edge") }
            ]
            value: page.can("scrollEdge") ? "edge" : "two"
            onActivated: v => {
                page.set("scrollTwoFinger", v === "two");
                page.set("scrollEdge", v === "edge");
            }
        }
        ExpanderCard {
            visible: page.what === "mouse" && page.can("supportsScrollOnButtonDown")
            iconName: "input-mouse-click-middle"
            title: i18n("Scroll by moving the mouse")
            subtitle: i18n("With the middle button")
            switchable: true
            isOn: page.can("scrollOnButtonDown")
            onSwitched: on => { page.set("scrollOnButtonDown", on); expanded = on; }
            RadioCard {
                enabled: page.can("scrollOnButtonDown")
                title: i18n("When")
                model: [
                    { value: false, text: i18n("While the middle button is held"), subtitle: i18n("Gets in the way of apps that drag with the middle button") },
                    { value: true, text: i18n("After a click on the middle button"), subtitle: i18n("Click it again to stop; middle clicks need a double click") }
                ]
                value: page.can("scrollButtonLock")
                onActivated: v => page.set("scrollButtonLock", v)
            }
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "preferences-desktop-cursors"
            title: i18n("Pointer look")
            subtitle: i18n("Pointer theme and size")
            onClicked: page.moduleClicked("@themes")
        }
        SettingCard {
            iconName: "input-tablet"
            title: i18n("Drawing tablet")
            subtitle: i18n("Pen buttons, pressure, screen area")
            onClicked: page.moduleClicked("@tablet")
        }
    }

    // ---- Level: extra buttons ------------------------------------------
    ColumnLayout {
        visible: page.level === "buttons"
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("What the extra buttons of the mouse do. These settings apply to all mice.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.level === "buttons" ? page.extraButtons : []
            delegate: InputBindingCard {
                required property int modelData
                iconName: "input-mouse"
                title: modelData === 1 ? i18n("Back button") : modelData === 2 ? i18n("Forward button") : i18n("Extra button %1", modelData)
                group: "ButtonRebinds/Mouse"
                key: "ExtraButton" + modelData
            }
        }
    }
}
