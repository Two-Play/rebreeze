/*
    Network state and list (plasma-nm).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.networkmanagement as PlasmaNM

Item {
    id: net

    readonly property string icon: connectionIcon.connectionIcon || "network-disconnect"
    readonly property bool connecting: connectionIcon.connecting
    readonly property bool wifiAvailable: devices.wirelessDeviceAvailable
    readonly property bool wifiEnabled: enabled.wirelessEnabled
    readonly property bool wwanAvailable: devices.modemDeviceAvailable
    readonly property bool wwanEnabled: enabled.wwanEnabled
    readonly property bool online: status.connectivity === 4 || status.activeConnections !== ""
    readonly property string activeName: {
        // "Name: connected" lines; only the first name
        const s = status.activeConnections || "";
        const i = s.indexOf(":");
        return i > 0 ? s.substring(0, i) : "";
    }
    readonly property alias model: appletModel
    readonly property alias handler: handler

    PlasmaNM.ConnectionIcon { id: connectionIcon }
    PlasmaNM.AvailableDevices { id: devices }
    PlasmaNM.EnabledConnections { id: enabled }
    PlasmaNM.NetworkStatus { id: status }
    PlasmaNM.Handler { id: handler }
    PlasmaNM.NetworkModel { id: networkModel }
    PlasmaNM.AppletProxyModel { id: appletModel; sourceModel: networkModel }

    function setWifi(on) { handler.enableWireless(on); }
    function setWwan(on) { handler.enableWwan(on); }
    function scan() { handler.requestScan(); }

    readonly property int activated: PlasmaNM.Enums.Activated
    readonly property int activating: PlasmaNM.Enums.Activating
    readonly property int deactivated: PlasmaNM.Enums.Deactivated

    // like plasma-nm: a WEP/WPA network that is not saved yet needs a password here
    function needsPassword(type, uuid, security) {
        return !uuid && type === PlasmaNM.Enums.Wireless
            && [PlasmaNM.Enums.StaticWep, PlasmaNM.Enums.WpaPsk, PlasmaNM.Enums.Wpa2Psk, PlasmaNM.Enums.SAE].includes(security);
    }
    function isWired(type) { return type === PlasmaNM.Enums.Wired; }
    function isVpn(type) { return type === PlasmaNM.Enums.Vpn; }
    function toggle(m) {
        if (m.ConnectionState === activated || m.ConnectionState === activating) {
            handler.deactivateConnection(m.ConnectionPath, m.DevicePath);
        } else if (m.Uuid) {
            handler.activateConnection(m.ConnectionPath, m.DevicePath, m.SpecificPath);
        } else {
            handler.addAndActivateConnection(m.DevicePath, m.SpecificPath);
        }
    }
    function connectWithPassword(m, password) {
        handler.addAndActivateConnection(m.DevicePath, m.SpecificPath, password);
    }
}
