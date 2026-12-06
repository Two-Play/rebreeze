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
    readonly property int connectedCount: {
        let n = 0;
        for (const d of manager.devices)
            if (d.connected)
                n++;
        return n;
    }
    readonly property string connectedName: {
        for (const d of manager.devices)
            if (d.connected)
                return d.name;
        return "";
    }
    readonly property alias devices: devicesModel

    BluezQt.DevicesModel { id: devicesModel }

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
