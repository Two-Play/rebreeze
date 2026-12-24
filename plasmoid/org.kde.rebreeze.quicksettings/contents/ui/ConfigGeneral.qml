/*
    Configuration page "General". The cfg_ properties are bound to the keys of
    contents/config/main.xml by Plasma; "Apply" writes them back.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page

    property alias cfg_volumeStep: volumeStep.value
    property int cfg_volumeStepDefault: 5
    // remembered radios of airplane mode: set by the panel, not here
    property string cfg_airplaneRestore
    property string cfg_airplaneRestoreDefault

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: volumeStep
            Kirigami.FormData.label: i18n("Volume step per scroll:")
            from: 1
            to: 25
            editable: true
            textFromValue: (value, locale) => i18n("%1%", value)
            valueFromText: (text, locale) => parseInt(text) || 1
            Accessible.name: i18n("Volume step per scroll")
        }
    }
}
