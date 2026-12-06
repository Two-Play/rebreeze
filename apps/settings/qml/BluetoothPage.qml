/*
    Own page "Bluetooth": turn it on or off, the paired devices with
    connect/disconnect, battery and remove, and pairing a new device
    (KDE's wizard). Uses BluezQt like the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.bluezqt as BluezQt
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "devices"
    title: i18n("Bluetooth")

    readonly property bool available: BluezQt.Manager.operational && BluezQt.Manager.adapters.length > 0
    readonly property bool on: available && !BluezQt.Manager.bluetoothBlocked && !!BluezQt.Manager.usableAdapter

    KItemModels.KSortFilterProxyModel {
        id: paired
        sourceModel: BluezQt.DevicesModel {}
        filterRoleName: "Paired"
        filterRowCallback: (row, parent) => sourceModel.data(sourceModel.index(row, 0, parent), sourceModel.KItemModels.KRoleNames.role("Paired")) === true
        sortRoleName: "Name"
    }

    function typeText(device) {
        switch (device.type) {
        case BluezQt.Device.Headphones: case BluezQt.Device.AudioVideo: return i18n("Audio");
        case BluezQt.Device.Mouse: return i18n("Mouse");
        case BluezQt.Device.Keyboard: return i18n("Keyboard");
        case BluezQt.Device.Joypad: return i18n("Game controller");
        case BluezQt.Device.Phone: return i18n("Phone");
        case BluezQt.Device.Computer: return i18n("Computer");
        default: return "";
        }
    }

    SwitchCard {
        iconName: "network-bluetooth"
        title: i18n("Bluetooth")
        subtitle: !page.available ? i18n("No Bluetooth adapter found")
            : page.on ? i18n("Discoverable as “%1”", BluezQt.Manager.usableAdapter.name) : i18n("Off")
        enabled: page.available
        isOn: page.on
        onSwitched: on => {
            BluezQt.Manager.bluetoothBlocked = !on;
            for (const a of BluezQt.Manager.adapters) a.powered = on;
        }
    }
    SettingCard {
        visible: page.on
        iconName: "list-add"
        title: i18n("Add device")
        subtitle: i18n("Headphones, mice, keyboards, controllers and more")
        onClicked: Sys.start("bluedevil-wizard")
    }

    SectionLabel {
        visible: page.on
        text: i18n("Devices")
    }
    QQC2.Label {
        visible: page.on && paired.count === 0
        text: i18n("No device is paired yet.")
        color: Style.subText
    }
    Repeater {
        model: page.on ? paired : null
        delegate: SettingCard {
            id: card
            required property var model
            readonly property var device: model.Device
            readonly property bool connected: model.Connected
            property bool busy: false
            iconName: {
                switch (model.Type) {
                case BluezQt.Device.Headphones: case BluezQt.Device.AudioVideo: return "audio-headphones";
                case BluezQt.Device.Mouse: return "input-mouse";
                case BluezQt.Device.Keyboard: return "input-keyboard";
                case BluezQt.Device.Joypad: return "input-gamepad";
                case BluezQt.Device.Phone: return "phone";
                case BluezQt.Device.Computer: return "computer";
                default: return "network-bluetooth";
                }
            }
            title: model.Name
            subtitle: {
                const parts = [];
                if (busy) parts.push(connected ? i18n("Disconnecting…") : i18n("Connecting…"));
                else parts.push(connected ? i18n("Connected") : i18n("Not connected"));
                if (device && device.battery) parts.push(i18nc("battery", "%1 %", device.battery.percentage));
                const t = device ? page.typeText(device) : "";
                if (t) parts.push(t);
                return parts.join(" · ");
            }
            chevron: false
            onConnectedChanged: busy = false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    text: card.connected ? i18n("Disconnect") : i18n("Connect")
                    enabled: !card.busy
                    onClicked: {
                        card.busy = true;
                        const call = card.connected ? card.device.disconnectFromDevice() : card.device.connectToDevice();
                        call.finished.connect(() => card.busy = false);
                    }
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: { removeDialog.device = card.device; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove device")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Device details, file transfer and the complete KDE module")
        onClicked: page.moduleClicked("kcm_bluetooth")
    }

    QQC2.Dialog {
        id: removeDialog
        property var device: null
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: i18n("Remove device?")
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        QQC2.Label {
            width: Kirigami.Units.gridUnit * 18
            wrapMode: Text.Wrap
            text: removeDialog.device ? i18n("“%1” has to be paired again to use it.", removeDialog.device.name) : ""
        }
        onAccepted: if (device && device.adapter) device.adapter.removeDevice(device)
    }
}
