// Stand-in for panel.sh look: no NetworkManager is touched.
import QtQuick
import QtQml.Models

Item {
    property bool wifiAvailable: true
    property bool wifiEnabled: true
    property bool wwanAvailable: false
    property bool wwanEnabled: false
    readonly property string icon: wifiEnabled ? "network-wireless-signal-good" : "network-wireless-disconnected"
    readonly property bool connecting: false
    readonly property bool online: wifiEnabled
    readonly property string activeName: wifiEnabled ? "Test network" : ""
    readonly property alias model: networks
    readonly property int activated: 2
    readonly property int activating: 1
    readonly property int deactivated: 0
    ListModel {
        id: networks
        ListElement { ItemUniqueName: "Test network"; ConnectionIcon: "network-wireless-signal-good"; ConnectionState: 2; Type: 1; Uuid: "a"; SecurityType: 4 }
        ListElement { ItemUniqueName: "Guest"; ConnectionIcon: "network-wireless-signal-ok"; ConnectionState: 0; Type: 1; Uuid: ""; SecurityType: 0 }
        ListElement { ItemUniqueName: "Workshop"; ConnectionIcon: "network-wireless-signal-weak"; ConnectionState: 0; Type: 1; Uuid: ""; SecurityType: 4 }
    }
    function setWifi(on) { wifiEnabled = on; }
    function setWwan(on) { wwanEnabled = on; }
    function scan() {}
    function needsPassword(type, uuid, security) { return !uuid && security > 1; }
    function isWired(type) { return false; }
    function isVpn(type) { return false; }
    function toggle(m) {}
    function connectWithPassword(m, password) {}
}
