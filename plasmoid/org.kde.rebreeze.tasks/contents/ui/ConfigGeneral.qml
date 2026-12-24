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

    property alias cfg_filterByScreen: filterByScreen.checked
    property bool cfg_filterByScreenDefault: false
    property alias cfg_iconScale: iconScale.value
    property real cfg_iconScaleDefault: 0.62
    property alias cfg_animationDuration: animationDuration.value
    property int cfg_animationDurationDefault: 260
    // pinned apps (launchers) are changed on the bar itself
    property var cfg_launchers
    property var cfg_launchersDefault

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: filterByScreen
            Kirigami.FormData.label: i18n("Windows:")
            text: i18n("Show only windows from this screen")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Icon size:")
            QQC2.Slider {
                id: iconScale
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                from: 0.4
                to: 0.9
                stepSize: 0.02
                Accessible.name: i18n("Icon size")
            }
            QQC2.Label {
                text: i18n("%1%", Math.round(iconScale.value * 100))
                textFormat: Text.PlainText
            }
        }

        QQC2.SpinBox {
            id: animationDuration
            Kirigami.FormData.label: i18n("Animation duration:")
            from: 0
            to: 1000
            stepSize: 20
            editable: true
            textFromValue: (value, locale) => i18n("%1 ms", value)
            valueFromText: (text, locale) => parseInt(text) || 0
            Accessible.name: i18n("Animation duration")
        }
    }
}
