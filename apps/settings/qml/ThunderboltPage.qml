/*
    Own page "Thunderbolt" (replaces kcm_bolt): Thunderbolt authorization
    on or off, and every Thunderbolt device boltd knows with its state:
    allow a plugged-in device once or always (trust), take the trust
    back, and its details (vendor, times). See DevicesBolt.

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
    title: i18n("Thunderbolt")

    readonly property bool authOn: DevicesBolt.authMode === "enabled"
    readonly property bool disabledInFirmware: ["dponly", "usbonly"].includes(DevicesBolt.securityLevel)
    property string error: ""
    Connections {
        target: DevicesBolt
        function onDone(action, error) { page.error = error; }
    }
    onVisibleChanged: if (visible) DevicesBolt.refresh()

    function statusText(d) {
        switch (d.status) {
        case "authorized": return i18n("Connected and allowed");
        case "connected": return i18n("Connected, not allowed yet");
        case "connecting": return i18n("Connecting…");
        case "authorizing": return i18n("Allowing…");
        case "auth-error": return i18n("Allowing failed");
        case "disconnected": return i18n("Not connected");
        default: return d.status;
        }
    }
    function timeText(t) { return t > 0 ? Qt.formatDateTime(new Date(t), Qt.locale().dateTimeFormat(Locale.ShortFormat)) : i18n("Never"); }

    Notice {
        visible: page.error !== ""
        type: "error"
        text: page.error
        actionText: i18n("Close")
        onAction: page.error = ""
    }
    Notice {
        visible: !DevicesBolt.available
        type: "info"
        text: i18n("Thunderbolt is not available on this computer, or its service (boltd) is not running.")
    }
    Notice {
        visible: DevicesBolt.available && page.disabledInFirmware
        type: "warning"
        text: i18n("Thunderbolt devices are turned off in the firmware (BIOS/UEFI) of this computer. See the manufacturer's guide to turn them on.")
    }

    SwitchCard {
        visible: DevicesBolt.available
        iconName: "preferences-desktop-thunderbolt"
        title: i18n("Allow Thunderbolt devices")
        subtitle: page.authOn ? i18n("New devices work once you allow them here") : i18n("No new Thunderbolt device is allowed")
        enabled: !DevicesBolt.busy
        isOn: page.authOn
        onSwitched: on => DevicesBolt.setAuthEnabled(on)
    }

    property var openCards: ({})
    SectionLabel { visible: DevicesBolt.available; text: i18n("Devices") }
    QQC2.Label {
        visible: DevicesBolt.available && DevicesBolt.devices.length === 0
        text: i18n("No Thunderbolt device is connected or known. Plug one in to see it here.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    Repeater {
        model: DevicesBolt.devices
        delegate: ExpanderCard {
            id: card
            required property var modelData
            readonly property bool plugged: !["disconnected", "unknown"].includes(modelData.status)
            iconName: "preferences-desktop-thunderbolt"
            title: modelData.label || modelData.name
            subtitle: [page.statusText(modelData), modelData.stored ? i18n("Trusted") : ""].filter(s => s).join(" · ")
            // the list is built again at every change: remember what was opened or closed
            expanded: page.openCards[modelData.uid] !== undefined ? page.openCards[modelData.uid] : (modelData.status === "connected" || modelData.status === "auth-error")
            onExpandedChanged: page.openCards[modelData.uid] = expanded
            control: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: card.modelData.status === "connected" || card.modelData.status === "auth-error"
                    enabled: page.authOn && !DevicesBolt.busy
                    text: i18n("Allow once")
                    onClicked: DevicesBolt.authorize(card.modelData.uid)
                }
                QQC2.Button {
                    visible: !card.modelData.stored && card.plugged
                    enabled: page.authOn && !DevicesBolt.busy
                    text: i18n("Always allow")
                    onClicked: DevicesBolt.trust(card.modelData.uid)
                }
            }
            SettingCard {
                iconName: "documentinfo"
                title: i18n("Details")
                subtitle: [i18n("Vendor: %1", card.modelData.vendor),
                           i18n("Connected: %1", page.timeText(card.modelData.connectTime)),
                           i18n("Allowed: %1", page.timeText(card.modelData.authorizeTime)),
                           card.modelData.stored ? i18n("Trusted since: %1", page.timeText(card.modelData.storeTime)) : ""].filter(s => s).join("\n")
                chevron: false
            }
            SettingCard {
                iconName: card.modelData.stored ? "security-high" : "security-low"
                title: card.modelData.stored ? i18n("Trusted") : i18n("Not trusted")
                subtitle: card.modelData.stored ? i18n("Allowed by itself every time it is plugged in")
                                                : i18n("Has to be allowed again every time it is plugged in")
                chevron: false
                QQC2.Button {
                    visible: card.modelData.stored
                    enabled: !DevicesBolt.busy
                    text: i18n("Take back")
                    onClicked: DevicesBolt.forget(card.modelData.uid)
                }
            }
        }
    }
}
