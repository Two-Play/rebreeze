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
    // A wrong password comes back without an answer (plasma-nm reports nothing
    // to the caller): the network we just tried goes "connecting" and then
    // back to "not connected". That is taken as the failure, said under the
    // row, and the password is asked again.
    property string tryingFor: ""
    property string failedFor: ""
    function connectionSettled(name, connected) {
        if (tryingFor !== name)
            return;
        tryingFor = "";
        if (!connected) {
            failedFor = name;
            askingFor = name;
        }
    }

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
        showExtra: asking
        title: model.ItemUniqueName
        current: active
        busy: activating
        // the attempt we started ended: connected, or back to nothing
        property bool wasActivating: false
        onActivatingChanged: {
            if (activating)
                wasActivating = true;
            else if (wasActivating) {
                wasActivating = false;
                page.connectionSettled(model.ItemUniqueName, active);
            }
        }
        onActiveChanged: if (active) page.connectionSettled(model.ItemUniqueName, true)
        subtitle: active ? i18n("Connected")
                : activating ? i18n("Connecting…")
                : page.failedFor === model.ItemUniqueName ? i18n("Could not connect. Check the password.")
                : model.SecurityType > 1 ? i18n("Secured") : (page.net.isWired(model.Type) ? "" : i18n("Open"))
        onClicked: {
            if (page.net.needsPassword(model.Type, model.Uuid, model.SecurityType) && !active) {
                page.askingFor = asking ? "" : model.ItemUniqueName;
                page.failedFor = "";
            } else {
                page.askingFor = "";
                page.net.toggle(model);
            }
        }

        RowLayout {
            objectName: "passwordRow"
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
                    page.failedFor = "";
                    page.tryingFor = entry.model.ItemUniqueName;
                    page.net.connectWithPassword(entry.model, password.text);
                    password.text = "";
                    page.askingFor = "";
                }
            }
        }
    }
}
