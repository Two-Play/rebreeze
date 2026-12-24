/*
    Bluetooth adapter and devices (BluezQt).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.bluezqt as BluezQt

Item {
    readonly property var manager: BluezQt.Manager
    readonly property bool available: manager.operational && manager.adapters.length > 0
    readonly property bool isOn: available && !manager.bluetoothBlocked && manager.bluetoothOperational
    readonly property string connectedName: {
        for (const d of manager.devices)
            if (d.connected)
                return d.name;
        return "";
    }
    readonly property alias devices: devicesModel
    readonly property alias pairedDevices: paired

    BluezQt.DevicesModel { id: devicesModel }
    PairedModel { id: paired; sourceModel: devicesModel }

    function setEnabled(on) {
        manager.bluetoothBlocked = !on;
        for (const a of manager.adapters)
            a.powered = on;
    }
    function toggleDevice(device) {
        if (!device)
            return;
        if (device.connected)
            device.disconnectFromDevice();
        else
            device.connectToDevice();
    }
}
