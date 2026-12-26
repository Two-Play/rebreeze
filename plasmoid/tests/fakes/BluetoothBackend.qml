// Stand-in for panel.sh look: no BlueZ is touched.
import QtQuick
import QtQml.Models

Item {
    property bool available: true
    property bool isOn: true
    readonly property string connectedName: ""
    readonly property alias pairedDevices: paired
    ListModel {
        id: paired
        ListElement { Name: "Test headphones"; Icon: "audio-headphones"; Connected: true }
        ListElement { Name: "Test mouse"; Icon: "input-mouse"; Connected: false }
    }
    function setEnabled(on) { isOn = on; }
    function toggleDevice(device) {}
}
