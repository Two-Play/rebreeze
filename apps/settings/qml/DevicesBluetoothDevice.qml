/*
    One paired Bluetooth device (inner level of the Bluetooth page):
    connect, its name, trust (connect without asking), block, sending a
    file, internet through it (NAP/DUN, set up by Plasma's network
    service) and forgetting it, plus its details, like KDE's module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.bluezqt as BluezQt
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property var device: null
    property string typeText
    signal forgotten()
    spacing: 4
    Layout.fillWidth: true

    // Bluetooth service ids (short UUIDs in the base UUID)
    readonly property string uuidPush: "00001105-0000-1000-8000-00805f9b34fb"
    readonly property string uuidNap: "00001116-0000-1000-8000-00805f9b34fb"
    readonly property string uuidDun: "00001103-0000-1000-8000-00805f9b34fb"
    function has(uuid) { return !!device && device.uuids.map(u => u.toLowerCase()).includes(uuid); }
    // whether Plasma's network service can set up a connection through it
    // (and none exists yet)
    property int netTick: 0
    function canSetUp(service) {
        netTick;
        if (!device || !device.connected) return false;
        const exists = Sys.call("session", "org.kde.plasmanetworkmanagement", "/org/kde/plasmanetworkmanagement",
                                "org.kde.plasmanetworkmanagement", "bluetoothConnectionExists", [device.address, service]);
        return exists === false;
    }

    function run(call) {
        busy.running = true;
        error.text = "";
        call.finished.connect(c => {
            busy.running = false;
            if (c.error) error.text = c.errorText;
        });
    }

    Notice {
        id: error
        visible: text !== ""
        type: "error"
        text: ""
    }
    SettingCard {
        iconName: root.device ? (root.device.icon || "network-bluetooth") : ""
        title: root.device ? root.device.name : ""
        subtitle: {
            if (!root.device) return "";
            const parts = [root.device.blocked ? i18n("Blocked") : root.device.connected ? i18n("Connected") : i18n("Not connected")];
            if (root.device.battery) parts.push(i18n("Battery %1 %", root.device.battery.percentage));
            return parts.join(" · ");
        }
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.BusyIndicator {
                id: busy
                running: false
                visible: running
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            QQC2.Button {
                visible: !!root.device
                enabled: !busy.running && root.device && !root.device.blocked
                text: root.device && root.device.connected ? i18n("Disconnect") : i18n("Connect")
                onClicked: root.run(root.device.connected ? root.device.disconnectFromDevice() : root.device.connectToDevice())
            }
        }
    }
    TextCard {
        iconName: "edit-rename"
        title: i18n("Name")
        subtitle: i18n("Only shown on this computer")
        text: root.device ? root.device.name : ""
        onAccepted: t => { if (root.device && t.trim() !== "") root.device.name = t.trim(); }
    }
    SwitchCard {
        iconName: "security-high"
        title: i18n("Trusted")
        subtitle: i18n("May connect without asking")
        isOn: root.device ? root.device.trusted : false
        onSwitched: on => { if (root.device) root.device.trusted = on; }
    }
    SwitchCard {
        iconName: "action-unavailable-symbolic"
        title: i18n("Blocked")
        subtitle: i18n("Every connection from this device is refused")
        isOn: root.device ? root.device.blocked : false
        onSwitched: on => { if (root.device) root.device.blocked = on; }
    }

    SectionLabel {
        visible: sendCard.visible || napCard.visible || dunCard.visible
        text: i18n("Use")
    }
    SettingCard {
        id: sendCard
        visible: root.has(root.uuidPush) && root.device.connected && Sys.hasProgram("bluedevil-sendfile")
        iconName: "document-send"
        title: i18n("Send a file")
        subtitle: i18n("Choose files to send to this device")
        onClicked: if (root.device) Sys.start("bluedevil-sendfile", ["-u", root.device.ubi])
    }
    SettingCard {
        id: napCard
        visible: root.has(root.uuidNap) && root.canSetUp("nap")
        iconName: "network-wireless"
        title: i18n("Use its internet (personal hotspot)")
        subtitle: i18n("Adds a network connection through this device")
        onClicked: {
            Sys.callAsync("session", "org.kde.plasmanetworkmanagement", "/org/kde/plasmanetworkmanagement",
                          "org.kde.plasmanetworkmanagement", "addBluetoothConnection", [root.device.address, "nap", root.device.name]);
            netRefresh.start();
        }
    }
    SettingCard {
        id: dunCard
        visible: root.has(root.uuidDun) && root.canSetUp("dun")
        iconName: "network-mobile-100"
        title: i18n("Use its internet (dial-up)")
        subtitle: i18n("Adds a mobile network connection through this phone")
        onClicked: {
            Sys.callAsync("session", "org.kde.plasmanetworkmanagement", "/org/kde/plasmanetworkmanagement",
                          "org.kde.plasmanetworkmanagement", "addBluetoothConnection", [root.device.address, "dun", root.device.name]);
            netRefresh.start();
        }
    }
    Timer { id: netRefresh; interval: 2000; onTriggered: root.netTick++ }

    SectionLabel { text: i18n("Details") }
    Card {
        Layout.fillWidth: true
        InfoRow { label: i18n("Type"); value: root.typeText || i18n("Other") }
        InfoRow { label: i18n("Address"); value: root.device ? root.device.address : "" }
        InfoRow { visible: !!root.device && !!root.device.battery; label: i18n("Battery"); value: root.device && root.device.battery ? i18nc("battery", "%1 %", root.device.battery.percentage) : "" }
        InfoRow { label: i18n("Adapter"); value: root.device && root.device.adapter ? root.device.adapter.name : "" }
        InfoRow { visible: !!root.device && root.device.remoteName !== "" && root.device.remoteName !== root.device.name; label: i18n("Own name"); value: root.device ? root.device.remoteName : "" }
    }

    SettingCard {
        Layout.topMargin: Kirigami.Units.largeSpacing
        iconName: "edit-delete"
        title: i18n("Forget this device")
        subtitle: i18n("It has to be paired again to be used")
        onClicked: forgetDialog.open()
    }

    FormDialog {
        id: forgetDialog
        title: i18n("Forget device?")
        acceptText: i18n("Forget")
        acceptIcon: "edit-delete"
        destructive: true
        QQC2.Label {
            textFormat: Text.PlainText
            text: root.device ? i18n("“%1” has to be paired again to use it.", root.device.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        onAccepted: {
            const d = root.device;
            if (d && d.adapter) {
                root.forgotten();
                d.adapter.removeDevice(d);
            }
        }
    }
}
