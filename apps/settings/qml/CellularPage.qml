/*
    Own page "Mobile network": like KDE's cellular network module, through
    plasma-nm's cellular models (ModemManager and NetworkManager): mobile
    data on/off, per SIM roaming, the access points (APNs: add, change,
    remove, choose, detect), the network operator (scan and choose), the
    SIM lock (PIN on/off, change, unlock), the details of SIM and modem
    with a forced restart of the modem, and the data used (KDE links to
    another module for that; here read from the kernel and ModemManager).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement.cellular as Cellular
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "network"
    title: i18n("Mobile network")

    Cellular.CellularModemList { id: modemList }
    readonly property var modem: modemList.primaryModem
    // "" = the page; "sim", "apns", "networks", "modem" = inner levels
    property string level: ""
    property var sim: null
    readonly property var simModem: sim ? sim.modem : null
    readonly property var levelTitles: ({ apns: i18n("Access points"), networks: i18n("Networks"), modem: i18n("Modem") })
    trail: level === "" ? [] : level === "sim" ? [i18n("SIM %1", sim ? sim.displayId : "")]
                                              : [i18n("SIM %1", sim ? sim.displayId : ""), levelTitles[level]]
    function goToLevel(index) {
        if (index === 0) level = "";
        else if (index === 1) level = "sim";
    }
    onLevelChanged: {
        contentItem.contentY = 0;
        // no SIM is open on the first level: do not keep a dead object
        if (level === "") sim = null;
    }

    property string message: ""

    // data used by each modem; read again every few seconds while shown
    property var usage: []
    function readUsage() { usage = NetProbe.mobileDataUsage(); }
    Component.onCompleted: readUsage()
    Timer {
        interval: 3000
        repeat: true
        running: page.visible && page.level === "" && page.usage.length > 0
        onTriggered: page.readUsage()
    }
    function size(bytes) { return Qt.locale().formattedDataSize(bytes, 1, Locale.DataSizeSIFormat); }
    function duration(seconds) {
        const h = Math.floor(seconds / 3600), m = Math.floor(seconds % 3600 / 60);
        return h > 0 ? i18n("%1 h %2 min", h, m) : i18n("%1 min", m);
    }
    Connections {
        target: page.modem
        ignoreUnknownSignals: true
        function onErrorOccurred(message) { page.message = message; }
        function onCouldNotAutodetectSettings() {
            page.message = i18n("The access point for your carrier could not be found. Ask your carrier for its APN settings.");
        }
    }
    Connections {
        target: page.sim
        ignoreUnknownSignals: true
        function onErrorOccurred(message) { page.message = message; }
    }

    // the network types the APN form knows; the values are what plasma-nm
    // expects (untranslated)
    readonly property var networkTypes: [
        { value: "4G/3G/2G", text: i18n("4G/3G/2G") },
        { value: "3G/2G", text: i18n("3G/2G") },
        { value: "2G", text: i18n("2G") },
        { value: "Only 4G", text: i18n("Only 4G") },
        { value: "Only 3G", text: i18n("Only 3G") },
        { value: "Only 2G", text: i18n("Only 2G") },
        { value: "Any", text: i18n("Any") }
    ]

    Notice {
        visible: page.message !== ""
        type: "error"
        text: page.message
        actionText: i18n("Close")
        onAction: page.message = ""
        Layout.fillWidth: true
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            visible: !modemList.modemAvailable
            text: i18n("No modem was found.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        SwitchCard {
            visible: modemList.modemAvailable
            enabled: page.modem && page.modem.mobileDataSupported && !page.modem.needsAPNAdded
            iconName: "network-mobile-100"
            title: i18n("Mobile data")
            subtitle: !page.modem ? ""
                    : !page.modem.hasSim ? i18n("No SIM is inserted.")
                    : !page.modem.mobileDataSupported ? i18n("Mobile data is not available with this modem.")
                    : page.modem.needsAPNAdded ? i18n("An access point (APN) needs to be set up first.")
                    : page.modem.operatorName !== "" ? page.modem.operatorName : ""
            isOn: page.modem ? page.modem.mobileDataEnabled : false
            onSwitched: on => { if (page.modem) page.modem.mobileDataEnabled = on; }
        }
        SectionLabel {
            visible: page.usage.length > 0
            text: i18n("Data usage")
        }
        Repeater {
            model: page.usage
            delegate: Card {
                id: usageCard
                required property var modelData
                readonly property var u: modelData
                Layout.fillWidth: true
                InfoRow { label: i18n("Interface"); value: usageCard.u.iface || i18n("Not connected") }
                InfoRow {
                    visible: usageCard.u.rx >= 0
                    label: i18n("Received since connected")
                    value: page.size(usageCard.u.rx)
                }
                InfoRow {
                    visible: usageCard.u.tx >= 0
                    label: i18n("Sent since connected")
                    value: page.size(usageCard.u.tx)
                }
                InfoRow {
                    visible: usageCard.u.duration >= 0
                    label: i18n("Connected for")
                    value: page.duration(usageCard.u.duration)
                }
                InfoRow {
                    visible: usageCard.u.totalRx >= 0
                    label: i18n("Received in all connections")
                    value: page.size(usageCard.u.totalRx)
                }
                InfoRow {
                    visible: usageCard.u.totalTx >= 0
                    label: i18n("Sent in all connections")
                    value: page.size(usageCard.u.totalTx)
                }
                InfoRow {
                    visible: usageCard.u.totalDuration >= 0
                    label: i18n("Connected in all")
                    value: page.duration(usageCard.u.totalDuration)
                }
                QQC2.Label {
                    text: i18n("Counted since the modem was turned on; ModemManager does not keep the numbers longer.")
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
        SectionLabel {
            visible: modemList.sims.length > 0
            text: i18np("SIM", "SIMs", modemList.sims.length)
        }
        Repeater {
            model: modemList.sims
            delegate: SettingCard {
                required property var modelData
                iconName: "network-mobile-100"
                title: i18n("SIM %1", modelData.displayId)
                subtitle: modelData.locked ? i18n("Locked") : (modelData.operatorName || modelData.simIdentifier)
                onClicked: { page.sim = modelData; page.level = "sim"; }
            }
        }
    }

    // ---- One SIM ---------------------------------------------------------
    ColumnLayout {
        visible: page.level === "sim" && page.sim !== null
        spacing: 4
        Layout.fillWidth: true

        Notice {
            visible: page.simModem !== null && page.simModem.simEmpty
            type: "warning"
            text: i18n("This SIM slot is empty. Insert a SIM card to use it.")
            Layout.fillWidth: true
        }
        SwitchCard {
            enabled: page.simModem && page.simModem.activeConnectionUni !== "" && !page.simModem.profileOperationInProgress
            iconName: "globe"
            title: i18n("Roaming")
            subtitle: i18n("Allow mobile data in other countries' networks")
            isOn: page.simModem ? page.simModem.roamingAllowed : false
            onSwitched: on => { if (page.simModem) page.simModem.setRoamingAllowed(on); }
        }
        SettingCard {
            iconName: "network-mobile-100"
            title: i18n("Access points (APN)")
            subtitle: i18n("The settings of your carrier for mobile data")
            onClicked: page.level = "apns"
        }
        SettingCard {
            iconName: "network-mobile-100"
            title: i18n("Networks")
            subtitle: page.simModem && page.simModem.details.operatorName ? i18n("Now: %1", page.simModem.details.operatorName) : i18n("Choose the network operator")
            onClicked: page.level = "networks"
        }
        SettingCard {
            iconName: "network-modem"
            title: i18n("Modem")
            subtitle: i18n("Details and restart")
            onClicked: page.level = "modem"
        }

        SectionLabel { text: i18n("SIM lock") }
        SettingCard {
            visible: page.sim !== null && page.sim.locked
            iconName: "object-locked"
            title: i18n("The SIM is locked")
            subtitle: page.sim ? i18n("Attempts left: %1", page.sim.unlockRetriesLeft) : ""
            chevron: false
            QQC2.Button {
                text: i18n("Unlock…")
                onClicked: pinDialog.ask("unlock")
            }
        }
        SwitchCard {
            visible: page.sim !== null && !page.sim.locked
            iconName: "object-locked"
            title: i18n("Ask for the PIN")
            subtitle: i18n("Calls and mobile data need the PIN after a restart")
            isOn: page.sim ? page.sim.pinEnabled : false
            onSwitched: on => pinDialog.ask(on ? "enable" : "disable")
        }
        SettingCard {
            visible: page.sim !== null && !page.sim.locked && page.sim.pinEnabled
            iconName: "document-edit"
            title: i18n("Change the PIN")
            onClicked: pinDialog.ask("change")
        }

        SectionLabel { text: i18n("SIM details") }
        Card {
            Layout.fillWidth: true
            InfoRow { label: i18n("IMSI"); value: page.sim ? page.sim.imsi : "" }
            InfoRow { label: i18n("EID"); value: page.sim ? page.sim.eid : "" }
            InfoRow { label: i18n("SIM ID"); value: page.sim ? page.sim.simIdentifier : "" }
            InfoRow { label: i18n("Operator (SIM)"); value: page.sim ? [page.sim.operatorName, page.sim.operatorIdentifier].filter(x => x).join(" · ") : "" }
            InfoRow { label: i18n("Operator (modem)"); value: page.simModem ? [page.simModem.details.operatorName, page.simModem.details.operatorCode].filter(x => x).join(" · ") : "" }
            InfoRow { label: i18n("Emergency numbers"); value: page.sim ? page.sim.emergencyNumbers.join(", ") : "" }
        }
    }
    FormDialog {
        id: pinDialog
        // "unlock", "enable", "disable", "change"
        property string mode: "unlock"
        readonly property bool needsPuk: mode === "unlock" && page.sim !== null && page.sim.lockedReason !== undefined && String(page.sim.lockedReason).toLowerCase().indexOf("puk") >= 0
        readonly property bool needsNew: mode === "change" || mode === "enable" || needsPuk
        title: mode === "unlock" ? i18n("Unlock the SIM") : mode === "enable" ? i18n("Lock the SIM with a PIN")
             : mode === "disable" ? i18n("Remove the SIM lock") : i18n("Change the PIN")
        function valid(p) { return /^\d{4,8}$/.test(p); }
        acceptEnabled: (needsPuk ? /^\d{8}$/.test(pukField.text) : (mode === "enable" || valid(curField.text)))
                       && (!needsNew || (valid(newField.text) && newField.text === repeatField.text))
        function ask(m) {
            mode = m;
            curField.text = ""; newField.text = ""; repeatField.text = ""; pukField.text = "";
            open();
        }
        onAccepted: {
            const sim = page.sim;
            if (mode === "unlock") needsPuk ? sim.sendPuk(newField.text, pukField.text) : sim.sendPin(curField.text);
            else if (mode === "enable") sim.togglePinEnabled(newField.text);
            else if (mode === "disable") sim.togglePinEnabled(curField.text);
            else sim.changePin(curField.text, newField.text);
        }
        QQC2.Label {
            visible: pinDialog.mode === "unlock" && page.sim !== null
            text: page.sim ? i18n("Attempts left: %1", page.sim.unlockRetriesLeft) : ""
        }
        QQC2.Label {
            // with the PUK the SIM is lost for good after the last wrong try
            visible: pinDialog.mode === "unlock" && page.sim !== null && page.sim.unlockRetriesLeft > 0 && page.sim.unlockRetriesLeft <= 3
            text: pinDialog.needsPuk ? i18n("Careful: after %1 more wrong tries the SIM is blocked for good and the provider has to replace it.", page.sim ? page.sim.unlockRetriesLeft : 0)
                                     : i18n("Careful: after %1 more wrong tries the SIM asks for the PUK code.", page.sim ? page.sim.unlockRetriesLeft : 0)
            color: Style.negative
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.Label { visible: pinDialog.needsPuk; text: i18n("PUK") }
        Kirigami.PasswordField {
            id: pukField
            visible: pinDialog.needsPuk
            Layout.fillWidth: true
            inputMethodHints: Qt.ImhDigitsOnly
            Accessible.name: i18n("PUK")
        }
        QQC2.Label { visible: !pinDialog.needsPuk && pinDialog.mode !== "enable"; text: i18n("Current PIN") }
        Kirigami.PasswordField {
            id: curField
            visible: !pinDialog.needsPuk && pinDialog.mode !== "enable"
            Layout.fillWidth: true
            inputMethodHints: Qt.ImhDigitsOnly
            Accessible.name: i18n("Current PIN")
        }
        QQC2.Label { visible: pinDialog.needsNew; text: i18n("New PIN (4 to 8 digits)") }
        Kirigami.PasswordField {
            id: newField
            visible: pinDialog.needsNew
            Layout.fillWidth: true
            inputMethodHints: Qt.ImhDigitsOnly
            Accessible.name: i18n("New PIN")
        }
        QQC2.Label { visible: pinDialog.needsNew; text: i18n("Repeat the new PIN") }
        Kirigami.PasswordField {
            id: repeatField
            visible: pinDialog.needsNew
            Layout.fillWidth: true
            inputMethodHints: Qt.ImhDigitsOnly
            Accessible.name: i18n("Repeat the new PIN")
        }
    }

    // ---- Access points ---------------------------------------------------
    ColumnLayout {
        visible: page.level === "apns" && page.simModem !== null
        spacing: 4
        Layout.fillWidth: true

        Repeater {
            model: page.simModem ? page.simModem.profiles : null
            delegate: SettingCard {
                id: apn
                required property string connectionName
                required property string connectionAPN
                required property string connectionUser
                required property string connectionPassword
                required property string connectionNetworkType
                required property string connectionUni
                readonly property bool current: page.simModem && page.simModem.activeConnectionUni === connectionUni
                iconName: current ? "checkmark" : "network-mobile-100"
                title: connectionName
                subtitle: connectionAPN + (current ? " · " + i18n("In use") : "")
                chevron: false
                onClicked: if (!current) page.simModem.activateProfile(connectionUni)
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Button {
                        visible: !apn.current
                        text: i18n("Use")
                        onClicked: if (page.simModem) page.simModem.activateProfile(apn.connectionUni)
                    }
                    QQC2.ToolButton {
                        icon.name: "document-edit"
                        onClicked: apnDialog.edit(apn)
                        QQC2.ToolTip.text: i18n("Change")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "edit-delete"
                        onClicked: page.ask(i18n("Remove this access point?"), apn.name || "", () => { if (page.simModem) page.simModem.removeProfile(apn.connectionUni); })
                        QQC2.ToolTip.text: i18n("Remove")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add an access point")
            onClicked: apnDialog.edit(null)
        }
        SettingCard {
            enabled: page.simModem && !page.simModem.profileOperationInProgress
            iconName: "edit-find"
            title: i18n("Find the access point by itself")
            subtitle: i18n("From the list of known carriers")
            onClicked: if (page.simModem) page.simModem.addDetectedProfileSettings()
        }
    }
    FormDialog {
        id: apnDialog
        property string uni: ""
        title: uni === "" ? i18n("New access point") : i18n("Change access point")
        acceptText: i18n("Save")
        acceptEnabled: apnName.text.trim() !== "" && apnField.text.trim() !== ""
        function edit(item) {
            uni = item ? item.connectionUni : "";
            apnName.text = item ? item.connectionName : "";
            apnField.text = item ? item.connectionAPN : "";
            apnUser.text = item ? item.connectionUser : "";
            apnPass.text = item ? item.connectionPassword : "";
            const t = item ? page.networkTypes.findIndex(n => n.value === item.connectionNetworkType) : 0;
            apnType.currentIndex = Math.max(0, t);
            open();
        }
        onAccepted: {
            if (!page.simModem) return;
            const type = page.networkTypes[apnType.currentIndex].value;
            if (uni === "") page.simModem.addProfile(apnName.text.trim(), apnField.text.trim(), apnUser.text, apnPass.text, type);
            else page.simModem.updateProfile(uni, apnName.text.trim(), apnField.text.trim(), apnUser.text, apnPass.text, type);
        }
        QQC2.Label { text: i18n("Name") }
        QQC2.TextField { id: apnName; Layout.fillWidth: true; Accessible.name: i18n("Name") }
        QQC2.Label { text: i18n("APN") }
        QQC2.TextField { id: apnField; Layout.fillWidth: true; Accessible.name: i18n("APN") }
        QQC2.Label { text: i18n("User name") }
        QQC2.TextField { id: apnUser; Layout.fillWidth: true; Accessible.name: i18n("User name") }
        QQC2.Label { text: i18n("Password") }
        Kirigami.PasswordField { id: apnPass; Layout.fillWidth: true; Accessible.name: i18n("Password") }
        QQC2.Label { text: i18n("Network type") }
        QQC2.ComboBox {
            id: apnType
            Layout.fillWidth: true
            model: page.networkTypes
            textRole: "text"
            Accessible.name: i18n("Network type")
        }
    }

    // ---- Networks --------------------------------------------------------
    ColumnLayout {
        visible: page.level === "networks" && page.simModem !== null
        spacing: 4
        Layout.fillWidth: true

        SettingCard {
            iconName: "network-mobile-100"
            title: i18n("Current operator")
            subtitle: page.simModem && page.simModem.details.operatorName ? page.simModem.details.operatorName : i18n("None")
            chevron: false
            QQC2.Button {
                enabled: page.simModem && !page.simModem.details.isScanningNetworks
                text: page.simModem && page.simModem.details.isScanningNetworks ? i18n("Searching…") : i18n("Search for networks")
                icon.name: "view-refresh"
                onClicked: if (page.simModem) page.simModem.details.scanNetworks()
            }
        }
        Repeater {
            model: page.simModem ? page.simModem.details.networks : []
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.isCurrentlyUsed ? "checkmark" : "network-mobile-100"
                title: modelData.operatorLong || modelData.operatorShort || modelData.operatorCode
                subtitle: [modelData.operatorCode, modelData.accessTechnology].filter(x => x).join(" · ")
                chevron: false
                QQC2.Button {
                    visible: !modelData.isCurrentlyUsed
                    text: i18n("Use")
                    onClicked: modelData.registerToNetwork()
                }
            }
        }
    }

    // ---- Modem -----------------------------------------------------------
    ColumnLayout {
        visible: page.level === "modem" && page.simModem !== null
        spacing: 4
        Layout.fillWidth: true

        SettingCard {
            iconName: "view-refresh"
            title: i18n("Restart the modem")
            subtitle: i18n("Can help when it does not connect any more")
            chevron: false
            QQC2.Button {
                text: i18n("Restart")
                onClicked: if (page.simModem) page.simModem.reset()
            }
        }
        SectionLabel { text: i18n("Details") }
        Card {
            id: modemCard
            Layout.fillWidth: true
            readonly property var d: page.simModem ? page.simModem.details : null
            InfoRow { label: i18n("Manufacturer"); value: modemCard.d ? modemCard.d.manufacturer : "" }
            InfoRow { label: i18n("Model"); value: modemCard.d ? modemCard.d.model : "" }
            InfoRow { label: i18n("IMEI"); value: modemCard.d ? modemCard.d.equipmentIdentifier : "" }
            InfoRow { label: i18n("Own numbers"); value: modemCard.d ? modemCard.d.ownNumbers.join(", ") : "" }
            InfoRow { label: i18n("Access technologies"); value: modemCard.d ? modemCard.d.accessTechnologies.join(", ") : "" }
            InfoRow { label: i18n("Signal"); value: modemCard.d ? i18nc("signal strength", "%1 %", modemCard.d.signalQuality) : "" }
            InfoRow { label: i18n("State"); value: modemCard.d ? modemCard.d.state : "" }
            InfoRow { label: i18n("Failure reason"); value: modemCard.d ? modemCard.d.stateFailedReason : "" }
            InfoRow { label: i18n("Registration"); value: modemCard.d ? modemCard.d.registrationState : "" }
            InfoRow { label: i18n("Enabled"); value: modemCard.d ? (modemCard.d.isEnabled ? i18n("Yes") : i18n("No")) : "" }
            InfoRow { label: i18n("Power state"); value: modemCard.d ? modemCard.d.powerState : "" }
            InfoRow { label: i18n("Metered"); value: modemCard.d ? (modemCard.d.metered ? i18n("Yes") : i18n("No")) : "" }
            InfoRow { label: i18n("Revision"); value: modemCard.d ? modemCard.d.revision : "" }
            InfoRow { label: i18n("Firmware"); value: modemCard.d ? modemCard.d.firmwareVersion : "" }
            InfoRow { label: i18n("Interface"); value: modemCard.d ? modemCard.d.interfaceName : "" }
            InfoRow { label: i18n("Device"); value: modemCard.d ? modemCard.d.device : "" }
            InfoRow { label: i18n("Device ID"); value: modemCard.d ? modemCard.d.deviceIdentifier : "" }
            InfoRow { label: i18n("Drivers"); value: modemCard.d ? modemCard.d.drivers.join(", ") : "" }
            InfoRow { label: i18n("Plugin"); value: modemCard.d ? modemCard.d.plugin : "" }
            InfoRow { label: i18n("SIM path"); value: modemCard.d ? modemCard.d.simPath : "" }
            InfoRow { label: i18n("Connection"); value: page.simModem ? page.simModem.activeConnectionUni : "" }
        }
    }

    // asks before something is removed
    function ask(title, text, action) {
        sure.title = title;
        sure.text = text;
        sure.action = action;
        sure.open();
    }
    ConfirmDialog {
        id: sure
        property var action: null
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (action) action()
    }
}
