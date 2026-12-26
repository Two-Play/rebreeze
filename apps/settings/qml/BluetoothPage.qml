/*
    Own page "Bluetooth" (replaces kcm_bluetooth): turn it on or off, the
    paired devices with connect/disconnect and battery, pairing a new
    device right here (searching and pairing through BlueZ; codes to
    compare are asked by the Bluetooth service of the desktop, bluedevil),
    and the settings of the KDE module: the state after signing in
    (bluedevilglobalrc), receiving files (bluedevilreceiverrc) and the
    adapter (name, on, visible). Inner levels: one device (details,
    rename, trust, block, send a file, network, forget), adding a device
    and one adapter. Uses BluezQt like the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtCore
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

    // "" = the page; "device" (page.device), "pair", "adapter" (page.adapter)
    property string level: ""
    property var device: null
    property var adapter: null
    trail: level === "device" ? [device ? device.name : ""]
         : level === "pair" ? [i18n("Add a device")]
         : level === "adapter" ? [adapter ? adapter.name : ""] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0
    // a device or adapter that goes away takes its level with it
    Connections {
        target: BluezQt.Manager
        function onDeviceRemoved(d) { if (page.level === "device" && d === page.device) page.level = ""; }
        function onAdapterRemoved(a) { if (page.level === "adapter" && a === page.adapter) page.level = ""; }
    }
    onOnChanged: if (!on && level !== "") level = ""

    KItemModels.KSortFilterProxyModel {
        id: paired
        sourceModel: BluezQt.DevicesModel {}
        filterRowCallback: (row, parent) => sourceModel.data(sourceModel.index(row, 0, parent), sourceModel.KItemModels.KRoleNames.role("Paired")) === true
        sortRoleName: "Name"
    }

    function typeText(type) {
        switch (type) {
        case BluezQt.Device.Phone: return i18n("Phone");
        case BluezQt.Device.Modem: return i18n("Modem");
        case BluezQt.Device.Computer: return i18n("Computer");
        case BluezQt.Device.Network: return i18n("Network");
        case BluezQt.Device.Headset: return i18n("Headset");
        case BluezQt.Device.Headphones: return i18n("Headphones");
        case BluezQt.Device.AudioVideo: return i18n("Audio and video");
        case BluezQt.Device.Keyboard: return i18n("Keyboard");
        case BluezQt.Device.Mouse: return i18n("Mouse");
        case BluezQt.Device.Joypad: return i18n("Game controller");
        case BluezQt.Device.Tablet: return i18n("Drawing tablet");
        case BluezQt.Device.Peripheral: return i18n("Input device");
        case BluezQt.Device.Camera: return i18n("Camera");
        case BluezQt.Device.Printer: return i18n("Printer");
        case BluezQt.Device.Imaging: return i18n("Scanner or display");
        case BluezQt.Device.Wearable: return i18n("Wearable");
        case BluezQt.Device.Toy: return i18n("Toy");
        case BluezQt.Device.Health: return i18n("Health device");
        default: return "";
        }
    }
    function iconFor(device) {
        if (device && device.icon) return device.icon;
        return "network-bluetooth";
    }

    // the state after signing in, as bluedevil reads it ("enable", …)
    readonly property string launchState: {
        Sys.revision;
        return String(Sys.read("bluedevilglobalrc", "General", "launchState", "remember")).toLowerCase();
    }
    readonly property int autoAccept: { Sys.revision; return Number(Sys.read("bluedevilreceiverrc", "General", "autoAccept", 0)); }
    readonly property string saveFolder: {
        Sys.revision;
        const url = String(Sys.read("bluedevilreceiverrc", "General", "saveUrl", ""));
        // bluedevil's default: the downloads folder
        if (url === "") return decodeURIComponent(String(StandardPaths.writableLocation(StandardPaths.DownloadLocation)).replace(/^file:\/\//, ""));
        return decodeURIComponent(url.replace(/^file:\/\//, ""));
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SwitchCard {
            iconName: "network-bluetooth"
            title: i18n("Bluetooth")
            subtitle: !page.available ? i18n("No Bluetooth adapter found")
                : page.on ? (BluezQt.Manager.usableAdapter.discoverable ? i18n("Visible to other devices as “%1”", BluezQt.Manager.usableAdapter.name)
                                                                         : i18n("On, not visible to other devices"))
                : i18n("Off")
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
            title: i18n("Add a device")
            subtitle: i18n("Headphones, mice, keyboards, controllers and more")
            onClicked: page.level = "pair"
        }

        SectionLabel { visible: page.on; text: i18n("Devices") }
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
                iconName: page.iconFor(device)
                title: model.Name
                subtitle: {
                    const parts = [];
                    if (busy) parts.push(connected ? i18n("Disconnecting…") : i18n("Connecting…"));
                    else if (model.Blocked) parts.push(i18n("Blocked"));
                    else parts.push(connected ? i18n("Connected") : i18n("Not connected"));
                    if (device && device.battery) parts.push(i18nc("battery", "%1 %", device.battery.percentage));
                    const t = page.typeText(model.Type);
                    if (t) parts.push(t);
                    return parts.join(" · ");
                }
                onConnectedChanged: busy = false
                onClicked: { page.device = device; page.level = "device"; }
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Button {
                        text: card.connected ? i18n("Disconnect") : i18n("Connect")
                        enabled: !card.busy && !card.model.Blocked
                        onClicked: {
                            card.busy = true;
                            const call = card.connected ? card.device.disconnectFromDevice() : card.device.connectToDevice();
                            call.finished.connect(() => card.busy = false);
                        }
                    }
                }
            }
        }

        // kept in config files, so they can be set without an adapter too
        // (e.g. before plugging in a USB adapter)
        SectionLabel { text: i18n("Settings") }
        ComboCard {
            iconName: "system-log-out"
            title: i18n("After signing in")
            subtitle: i18n("Whether Bluetooth is on when you sign in")
            model: [
                { text: i18n("As it was"), value: "remember" },
                { text: i18n("On"), value: "enable" },
                { text: i18n("Off"), value: "disable" }
            ]
            value: page.launchState
            onActivated: v => Sys.write("bluedevilglobalrc", "General", "launchState", v)
        }
        ExpanderCard {
            iconName: "document-save"
            title: i18n("Receiving files")
            subtitle: i18n("Files other devices send to this computer")
            ComboCard {
                title: i18n("Accept files")
                comboWidth: Kirigami.Units.gridUnit * 13
                model: [
                    { text: i18n("Ask every time"), value: 0 },
                    { text: i18n("From trusted devices"), value: 1 },
                    { text: i18n("Always"), value: 2 }
                ]
                value: page.autoAccept
                onActivated: v => Sys.write("bluedevilreceiverrc", "General", "autoAccept", v)
            }
            PathCard {
                title: i18n("Save files in")
                path: page.saveFolder
                onPicked: p => Sys.write("bluedevilreceiverrc", "General", "saveUrl", Nav.fileUrl(p))
            }
        }
        Repeater {
            model: page.available ? BluezQt.Manager.adapters : []
            delegate: SettingCard {
                required property var modelData
                iconName: "preferences-system-bluetooth"
                title: BluezQt.Manager.adapters.length > 1 ? modelData.name : i18n("This computer")
                subtitle: {
                    const parts = [i18n("Name “%1”", modelData.name)];
                    parts.push(modelData.powered ? i18n("On") : i18n("Off"));
                    if (modelData.discoverable) parts.push(i18n("Visible"));
                    return parts.join(" · ");
                }
                onClicked: { page.adapter = modelData; page.level = "adapter"; }
            }
        }
    }

    // ---- Level: one device --------------------------------------------
    DevicesBluetoothDevice {
        visible: page.level === "device"
        device: page.level === "device" ? page.device : null
        typeText: page.device ? page.typeText(page.device.type) : ""
        onForgotten: page.level = ""
    }

    // ---- Level: add a device --------------------------------------------
    DevicesBluetoothPair {
        visible: page.level === "pair"
        active: page.level === "pair" && page.on
        typeText: t => page.typeText(t)
        onPaired: d => { page.device = d; page.level = "device"; }
    }

    // ---- Level: an adapter ----------------------------------------------
    ColumnLayout {
        visible: page.level === "adapter" && !!page.adapter
        spacing: 4
        Layout.fillWidth: true
        TextCard {
            iconName: "edit-rename"
            title: i18n("Name")
            subtitle: i18n("Other devices see this computer under this name")
            text: page.adapter ? page.adapter.name : ""
            onAccepted: t => { if (page.adapter && t.trim() !== "") page.adapter.name = t.trim(); }
        }
        SwitchCard {
            iconName: "network-bluetooth"
            title: i18n("Turned on")
            isOn: page.adapter ? page.adapter.powered : false
            onSwitched: on => { if (page.adapter) page.adapter.powered = on; }
        }
        SwitchCard {
            iconName: "view-visible"
            title: i18n("Visible to other devices")
            subtitle: i18n("Other devices can find this computer and ask to pair")
            enabled: page.adapter ? page.adapter.powered : false
            isOn: page.adapter ? page.adapter.discoverable : false
            onSwitched: on => { if (page.adapter) page.adapter.discoverable = on; }
        }
        SectionLabel { text: i18n("Details") }
        Card {
            Layout.fillWidth: true
            InfoRow { label: i18n("Address"); value: page.adapter ? page.adapter.address : "" }
            InfoRow { label: i18n("System name"); value: page.adapter ? page.adapter.systemName : "" }
        }
    }
}
