/*
    Own page "Network": Wi-Fi on/off, the connections in use and the
    available ones (connect, disconnect, password for new networks),
    airplane mode. Uses Plasma's network models like the network applet.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.plasma.networkmanagement as PlasmaNM
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "network"
    title: i18n("Network")

    PlasmaNM.Handler { id: handler }
    PlasmaNM.EnabledConnections { id: nmEnabled }
    PlasmaNM.AvailableDevices { id: devices }
    readonly property var config: PlasmaNM.ConfigurationProxy
    PlasmaNM.NetworkModel { id: networks }
    PlasmaNM.AppletProxyModel { id: sorted; sourceModel: networks }

    // connected ones and the rest of the applet's sorted list; counted
    // again whenever the list or a state changes
    property int activeCount: 0
    property int otherCount: 0
    function recount() {
        let a = 0;
        const role = sorted.KItemModels.KRoleNames.role("ConnectionState");
        for (let i = 0; i < sorted.rowCount(); ++i) {
            const st = sorted.data(sorted.index(i, 0), role);
            if (st === PlasmaNM.Enums.Activated || st === PlasmaNM.Enums.Activating) ++a;
        }
        activeCount = a;
        otherCount = sorted.rowCount() - a;
    }
    Connections {
        target: sorted
        function onRowsInserted() { page.recount(); }
        function onRowsRemoved() { page.recount(); }
        function onModelReset() { page.recount(); }
        function onDataChanged() { page.recount(); }
        function onLayoutChanged() { page.recount(); }
    }
    Component.onCompleted: recount()

    Timer {
        // keep the Wi-Fi list fresh while the page is shown
        interval: 10000
        repeat: true
        triggeredOnStart: true
        running: nmEnabled.wirelessEnabled
        onTriggered: handler.requestScan()
    }

    function typeIcon(type) {
        switch (type) {
        case PlasmaNM.Enums.Wireless: return "network-wireless";
        case PlasmaNM.Enums.Wired: return "network-wired";
        case PlasmaNM.Enums.Vpn: return "network-vpn";
        case PlasmaNM.Enums.Bluetooth: return "network-bluetooth";
        default: return "network-wired";
        }
    }
    function secured(security) {
        return security !== PlasmaNM.Enums.NoneSecurity && security !== PlasmaNM.Enums.UnknownSecurity;
    }

    component NetworkCard: SettingCard {
        id: card
        required property var model
        readonly property bool isActive: model.ConnectionState === PlasmaNM.Enums.Activated
        readonly property bool activating: model.ConnectionState === PlasmaNM.Enums.Activating
        readonly property bool saved: model.Uuid !== ""
        readonly property bool needsPassword: !saved && page.secured(model.SecurityType)
        property bool askPassword: false
        iconName: model.Type === PlasmaNM.Enums.Wireless ? model.ConnectionIcon : page.typeIcon(model.Type)
        title: model.ItemUniqueName
        subtitle: {
            const parts = [];
            if (isActive) parts.push(i18n("Connected"));
            else if (activating) parts.push(i18n("Connecting…"));
            else if (saved) parts.push(i18n("Saved"));
            if (model.Type === PlasmaNM.Enums.Wireless) {
                parts.push(page.secured(model.SecurityType) ? i18n("Secured") : i18n("Open"));
                parts.push(i18nc("signal strength", "%1 %", model.Signal));
            }
            return parts.join(" · ");
        }
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Kirigami.PasswordField {
                id: password
                visible: card.askPassword
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                placeholderText: i18n("Password")
                onAccepted: connectButton.clicked()
            }
            QQC2.Button {
                id: connectButton
                text: card.isActive || card.activating ? i18n("Disconnect") : i18n("Connect")
                enabled: !card.askPassword || password.text.length >= 8
                onClicked: {
                    if (card.isActive || card.activating) {
                        handler.deactivateConnection(card.model.ConnectionPath, card.model.DevicePath);
                    } else if (card.saved) {
                        handler.activateConnection(card.model.ConnectionPath, card.model.DevicePath, card.model.SpecificPath);
                    } else if (card.needsPassword && !card.askPassword) {
                        card.askPassword = true;
                        password.forceActiveFocus();
                    } else {
                        handler.addAndActivateConnection(card.model.DevicePath, card.model.SpecificPath, password.text);
                        card.askPassword = false;
                    }
                }
            }
            QQC2.ToolButton {
                visible: card.saved && !card.isActive
                icon.name: "edit-delete"
                onClicked: handler.removeConnection(card.model.ConnectionPath)
                QQC2.ToolTip.text: i18n("Forget")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
    }

    // ---- Switches ------------------------------------------------------
    SwitchCard {
        visible: devices.wirelessDeviceAvailable
        iconName: "network-wireless"
        title: i18n("Wi-Fi")
        subtitle: nmEnabled.wirelessHwEnabled ? "" : i18n("Turned off by a hardware switch")
        enabled: nmEnabled.wirelessHwEnabled && !config.airplaneModeEnabled
        isOn: nmEnabled.wirelessEnabled
        onSwitched: on => handler.enableWireless(on)
    }
    SwitchCard {
        iconName: "network-flightmode-on"
        title: i18n("Airplane mode")
        subtitle: i18n("Turns off all wireless connections")
        isOn: config.airplaneModeEnabled
        onSwitched: on => { handler.enableAirplaneMode(on); config.airplaneModeEnabled = on; }
    }

    // ---- Connections ---------------------------------------------------
    SectionLabel { text: i18n("Connected") }
    QQC2.Label {
        visible: page.activeCount === 0
        text: i18n("Not connected to a network.")
        color: Style.subText
    }
    Repeater {
        model: sorted
        delegate: NetworkCard { visible: isActive || activating }
    }

    SectionLabel {
        visible: page.otherCount > 0
        text: i18n("Available")
    }
    Repeater {
        model: sorted
        delegate: NetworkCard { visible: !isActive && !activating }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "internet-services"
        title: i18n("Proxy")
        subtitle: i18n("For networks that need a proxy server")
        onClicked: page.moduleClicked("kcm_proxy")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("IP addresses, DNS, VPN, hotspot and the complete KDE module")
        onClicked: page.moduleClicked("kcm_networkmanagement")
    }
}
