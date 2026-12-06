/*
    Power modes (power-profiles-daemon).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

DetailPage {
    id: page

    readonly property var names: ({
        "power-saver": [i18n("Power saver"), i18n("Longer battery life, less performance"), "battery-profile-powersave"],
        "balanced": [i18n("Balanced"), i18n("Performance and energy in balance"), "battery-profile-balanced"],
        "performance": [i18n("Best performance"), i18n("Uses more energy"), "battery-profile-performance"]
    })

    title: i18n("Power mode")
    settingsText: i18n("More power settings")
    onSettingsRequested: root.openSettings("kcm_powerdevilprofilesconfig")
    model: root.power ? root.power.profiles : null

    delegate: ListRow {
        required property string modelData
        readonly property var info: page.names[modelData] || [modelData, "", "speedometer"]
        iconName: info[2]
        title: info[0]
        subtitle: info[1]
        current: root.power.profile === modelData
        onClicked: root.power.setProfile(modelData)
    }
}
