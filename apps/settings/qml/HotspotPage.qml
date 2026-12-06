/*
    Own page "Mobile hotspot": share this computer's internet connection
    as a Wi-Fi network, with its name and password, like KDE's hotspot
    module. Started and stopped through plasma-nm's handler; name and
    password are plasma-nm's settings (~/.config/plasma-nm), which the
    network applet's hotspot uses too.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as PlasmaNM
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "network"
    title: i18n("Mobile hotspot")

    PlasmaNM.Handler { id: handler }
    PlasmaNM.EnabledConnections { id: nmEnabled }
    PlasmaNM.AvailableDevices { id: devices }
    readonly property var config: PlasmaNM.ConfigurationProxy
    // the hotspot settings have no change signal: kept here, written through
    property string name: ""
    property string password: ""
    Component.onCompleted: {
        name = config.hotspotName;
        password = config.hotspotPassword;
    }
    readonly property bool active: handler.hotspotActive

    description: i18n("Other devices can use this computer's internet connection over Wi-Fi.")

    QQC2.Label {
        visible: !devices.wirelessDeviceAvailable
        text: i18n("This computer has no Wi-Fi device.")
        color: Style.subText
    }
    Notice {
        visible: devices.wirelessDeviceAvailable && !handler.hotspotSupported
        type: "warning"
        text: i18n("The Wi-Fi device cannot be a hotspot.")
        Layout.fillWidth: true
    }
    SwitchCard {
        enabled: devices.wirelessDeviceAvailable && nmEnabled.wirelessEnabled && page.name !== "" && page.password.length >= 8
        iconName: "network-wireless-hotspot"
        title: i18n("Mobile hotspot")
        subtitle: page.active ? i18n("On · network “%1”", page.name)
                : !nmEnabled.wirelessEnabled ? i18n("Turn on Wi-Fi first") : i18n("Off")
        isOn: page.active
        onSwitched: on => on ? handler.createHotspot() : handler.stopHotspot()
    }

    SectionLabel { text: i18n("Network") }
    TextCard {
        enabled: !page.active
        iconName: "network-wireless"
        title: i18n("Network name")
        text: page.name
        onAccepted: t => { if (t.trim() !== "") { config.hotspotName = t.trim(); page.name = t.trim(); } }
    }
    NetPasswordCard {
        enabled: !page.active
        iconName: "lock"
        title: i18n("Password")
        subtitle: page.password.length < 8 ? i18n("At least 8 characters") : ""
        value: page.password
        onAccepted: t => { if (t.length >= 8) { config.hotspotPassword = t; page.password = t; } }
    }
    QQC2.Label {
        visible: page.active
        text: i18n("Turn the hotspot off to change its name or password.")
        color: Style.subText
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
}
