/*
    Output devices; a click makes one the default.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

DetailPage {
    id: page

    title: i18n("Sound output")
    emptyText: i18n("No output devices")
    settingsText: i18n("More sound settings")
    onSettingsRequested: root.openSettings("kcm_pulseaudio")
    model: root.audio ? root.audio.sinks : null

    delegate: ListRow {
        required property var model
        iconName: root.audio.deviceIcon(model.PulseObject)
        title: model.Description
        current: model.Default
        subtitle: model.Default ? i18n("In use") : ""
        onClicked: model.PulseObject.default = true
    }
}
