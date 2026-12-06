/*
    Own page "Mouse & touchpad": choose the kind of device on top, below
    only the important settings. Every change applies at once (KWin stores
    it), there is no Apply button. The full KDE modules stay reachable.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

QQC2.ScrollView {
    id: page

    signal categoryClicked(string id)
    // open the full KDE module (embedded)
    signal moduleClicked(string id)

    property string kind: "mouse"
    readonly property var devices: kind === "mouse" ? Pointer.mice : Pointer.touchpads

    function val(prop) {
        Pointer.revision;
        return Pointer.get(kind, prop);
    }
    function can(prop) {
        Pointer.revision;
        return Pointer.supports(kind, prop);
    }

    contentWidth: availableWidth
    // fixed implicit size: the page is sized by the window, this breaks the
    // implicitWidth ↔ availableWidth loop of ScrollView
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    ColumnLayout {
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        PageHeader {
            category: "devices"
            title: i18n("Mouse & touchpad")
            onCategoryClicked: id => page.categoryClicked(id)
        }

        // ---- Device kind -------------------------------------------------
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.largeSpacing

            Repeater {
                model: [
                    { kind: "mouse", name: i18n("Mouse"), icon: "input-mouse", list: Pointer.mice },
                    { kind: "touchpad", name: i18n("Touchpad"), icon: "input-touchpad", list: Pointer.touchpads }
                ]
                delegate: DeviceTile {
                    required property var modelData
                    readonly property bool present: modelData.list.length > 0
                    Layout.preferredWidth: 1
                    enabled: present
                    iconName: modelData.icon
                    title: modelData.name
                    subtitle: present ? modelData.list.map(d => d.name).join(", ") : i18n("Not connected")
                    current: page.kind === modelData.kind
                    onClicked: page.kind = modelData.kind
                }
            }
        }

        QQC2.Label {
            visible: page.devices.length === 0
            text: i18n("No mouse or touchpad found.")
            color: Style.subText
        }

        // ---- Pointer -----------------------------------------------------
        QQC2.Label {
            visible: page.devices.length > 0
            text: i18n("Pointer")
            font.weight: Font.DemiBold
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SettingCard {
            visible: page.can("supportsPointerAcceleration")
            iconName: "transform-move"
            title: i18n("Pointer speed")
            subtitle: i18n("How far the pointer moves")
            chevron: false
            QQC2.Slider {
                WheelGuard {}
                width: Kirigami.Units.gridUnit * 11
                from: -1; to: 1
                value: Number(page.val("pointerAcceleration") || 0)
                onMoved: Pointer.set(page.kind, "pointerAcceleration", Math.round(value * 20) / 20)
                Accessible.name: i18n("Pointer speed")
            }
        }
        SettingCard {
            visible: page.can("supportsPointerAccelerationProfileAdaptive") && page.can("supportsPointerAccelerationProfileFlat")
            iconName: "office-chart-line"
            title: i18n("Enhance pointer precision")
            subtitle: i18n("Fast movements take the pointer further (acceleration)")
            chevron: false
            onClicked: precision.toggle(), precision.toggled()
            QQC2.Switch {
                id: precision
                checked: !!page.val("pointerAccelerationProfileAdaptive")
                onToggled: {
                    Pointer.set(page.kind, "pointerAccelerationProfileAdaptive", checked);
                    Pointer.set(page.kind, "pointerAccelerationProfileFlat", !checked);
                }
                Accessible.name: i18n("Enhance pointer precision")
            }
        }
        SettingCard {
            visible: page.kind === "mouse" && page.can("supportsLeftHanded")
            iconName: "input-mouse-click-left"
            title: i18n("Primary mouse button")
            subtitle: i18n("Set it to right for left-handed use")
            chevron: false
            RowLayout {
                spacing: 0
                readonly property bool leftPrimary: !page.val("leftHanded")
                QQC2.Button {
                    text: i18n("Left")
                    checkable: true
                    checked: parent.leftPrimary
                    highlighted: checked
                    onClicked: Pointer.set(page.kind, "leftHanded", false)
                }
                QQC2.Button {
                    text: i18n("Right")
                    checkable: true
                    checked: !parent.leftPrimary
                    highlighted: checked
                    onClicked: Pointer.set(page.kind, "leftHanded", true)
                }
            }
        }
        SettingCard {
            visible: page.kind === "touchpad" && page.can("supportsDisableWhileTyping")
            iconName: "input-keyboard"
            title: i18n("Disable while typing")
            subtitle: i18n("Ignores accidental touches with the palm")
            chevron: false
            onClicked: typing.toggle(), typing.toggled()
            QQC2.Switch {
                id: typing
                checked: !!page.val("disableWhileTyping")
                onToggled: Pointer.set(page.kind, "disableWhileTyping", checked)
                Accessible.name: i18n("Disable while typing")
            }
        }

        // ---- Tapping and clicking (touchpad) -----------------------------
        QQC2.Label {
            visible: page.kind === "touchpad" && page.devices.length > 0
            text: i18n("Tapping and clicking")
            font.weight: Font.DemiBold
            Layout.topMargin: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SettingCard {
            visible: page.kind === "touchpad" && Number(page.val("tapFingerCount") || 0) > 0
            iconName: "input-touchpad"
            title: i18n("Tap to click")
            subtitle: i18n("A light tap counts as a click")
            chevron: false
            onClicked: tap.toggle(), tap.toggled()
            QQC2.Switch {
                id: tap
                checked: !!page.val("tapToClick")
                onToggled: Pointer.set(page.kind, "tapToClick", checked)
                Accessible.name: i18n("Tap to click")
            }
        }
        SettingCard {
            visible: page.kind === "touchpad" && page.can("supportsClickMethodClickfinger")
            iconName: "input-mouse-click-right"
            title: i18n("Right-click with two fingers")
            subtitle: i18n("Otherwise: press the bottom right corner")
            chevron: false
            onClicked: clickfinger.toggle(), clickfinger.toggled()
            QQC2.Switch {
                id: clickfinger
                checked: !!page.val("clickMethodClickfinger")
                onToggled: {
                    Pointer.set(page.kind, "clickMethodClickfinger", checked);
                    Pointer.set(page.kind, "clickMethodAreas", !checked);
                }
                Accessible.name: i18n("Right-click with two fingers")
            }
        }

        // ---- Scrolling ---------------------------------------------------
        QQC2.Label {
            visible: page.devices.length > 0
            text: i18n("Scrolling")
            font.weight: Font.DemiBold
            Layout.topMargin: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SettingCard {
            visible: page.devices.length > 0
            iconName: "transform-scale"
            title: i18n("Scrolling speed")
            subtitle: page.kind === "mouse" ? i18n("Distance per notch of the wheel") : i18n("Distance per finger movement")
            chevron: false
            QQC2.Slider {
                WheelGuard {}
                width: Kirigami.Units.gridUnit * 11
                from: 0.2; to: 3
                value: Number(page.val("scrollFactor") || 1)
                onMoved: Pointer.set(page.kind, "scrollFactor", Math.round(value * 10) / 10)
                Accessible.name: i18n("Scrolling speed")
            }
        }
        SettingCard {
            visible: page.kind === "touchpad" && page.can("supportsScrollTwoFinger")
            iconName: "transform-move-vertical"
            title: i18n("Scroll with two fingers")
            chevron: false
            onClicked: twoFinger.toggle(), twoFinger.toggled()
            QQC2.Switch {
                id: twoFinger
                checked: !!page.val("scrollTwoFinger")
                onToggled: {
                    Pointer.set(page.kind, "scrollTwoFinger", checked);
                    if (checked) Pointer.set(page.kind, "scrollEdge", false);
                }
                Accessible.name: i18n("Scroll with two fingers")
            }
        }
        SettingCard {
            visible: page.can("supportsNaturalScroll")
            iconName: "view-refresh"
            title: i18n("Natural scrolling")
            subtitle: i18n("The content follows the fingers, like on a phone")
            chevron: false
            onClicked: natural.toggle(), natural.toggled()
            QQC2.Switch {
                id: natural
                checked: !!page.val("naturalScroll")
                onToggled: Pointer.set(page.kind, "naturalScroll", checked)
                Accessible.name: i18n("Natural scrolling")
            }
        }

        // ---- The full KDE module -----------------------------------------
        SettingCard {
            Layout.topMargin: Kirigami.Units.gridUnit
            iconName: "configure"
            title: i18n("All settings")
            subtitle: page.kind === "mouse" ? i18n("The complete KDE mouse module") : i18n("The complete KDE touchpad module")
            onClicked: page.moduleClicked(page.kind === "mouse" ? "kcm_mouse" : "kcm_touchpad")
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
