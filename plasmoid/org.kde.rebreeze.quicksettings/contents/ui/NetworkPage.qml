/*
    Networks: connected first, then the available ones. A click connects or
    disconnects; a secured network that is not saved yet asks for its password.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

DetailPage {
    id: page

    readonly property var net: root.net
    property string askingFor: ""   // unique name of the network that asks for a password

    title: net && net.wifiAvailable ? i18n("Wi-Fi") : i18n("Network")
    hasSwitch: net !== null && net.wifiAvailable
    switchChecked: net !== null && net.wifiEnabled
    onSwitchToggled: on => net.setWifi(on)
    emptyText: net && net.wifiAvailable && !net.wifiEnabled ? i18n("Wi-Fi is off") : i18n("No networks found")
    settingsText: i18n("More network settings")
    onSettingsRequested: root.openSettings("kcm_networkmanagement")
    model: net ? net.model : null

    delegate: ListRow {
        id: entry
        required property var model
        required property int index
        readonly property bool active: model.ConnectionState === page.net.activated
        readonly property bool activating: model.ConnectionState === page.net.activating
        readonly property bool asking: page.askingFor === model.ItemUniqueName

        // VPNs belong into the settings, not into this list
        visible: !page.net.isVpn(model.Type)
        iconName: model.ConnectionIcon
        title: model.ItemUniqueName
        current: active
        busy: activating
        subtitle: active ? i18n("Connected")
                : activating ? i18n("Connecting…")
                : model.SecurityType > 1 ? i18n("Secured") : (page.net.isWired(model.Type) ? "" : i18n("Open"))
        onClicked: {
            if (page.net.needsPassword(model.Type, model.Uuid, model.SecurityType) && !active) {
                page.askingFor = asking ? "" : model.ItemUniqueName;
            } else {
                page.askingFor = "";
                page.net.toggle(model);
            }
        }

        RowLayout {
            visible: entry.asking
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            PlasmaComponents3.TextField {
                id: password
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: i18n("Password")
                onVisibleChanged: if (visible) forceActiveFocus()
                onAccepted: connectButton.clicked()
            }
            PlasmaComponents3.Button {
                id: connectButton
                text: i18n("Connect")
                enabled: password.text.length >= 8 || entry.model.SecurityType === 2   // WEP may be shorter
                onClicked: {
                    page.net.connectWithPassword(entry.model, password.text);
                    password.text = "";
                    page.askingFor = "";
                }
            }
        }
    }
}
