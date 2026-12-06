/*
    Paired Bluetooth devices; a click connects or disconnects.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami

DetailPage {
    id: page

    readonly property var bt: root.bt

    title: i18n("Bluetooth")
    hasSwitch: true
    switchChecked: bt !== null && bt.isOn
    onSwitchToggled: on => bt.setEnabled(on)
    emptyText: bt && !bt.isOn ? i18n("Bluetooth is off") : i18n("No paired devices")
    settingsText: i18n("Add device")
    onSettingsRequested: root.openSettings("kcm_bluetooth")
    model: bt && bt.isOn ? bt.devices : null

    delegate: ListRow {
        required property var model
        visible: model.Paired
        iconName: (model.Icon || "preferences-system-bluetooth") + "-symbolic"
        title: model.Name
        current: model.Connected
        subtitle: model.Connected ? i18n("Connected") : i18n("Paired")
        onClicked: page.bt.toggleDevice(model.Device)
    }
}
