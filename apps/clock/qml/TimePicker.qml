/*
    A time of day in large digits: hours and minutes, each turned with the
    arrows, the mouse wheel or typed; with AM and PM when the clock counts
    12 hours.

    TimePicker { hour: 7; minute: 30 }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

RowLayout {
    id: picker

    // 0 … 23
    property int hour: 7
    property int minute: 0
    readonly property bool use24: Config.use24
    readonly property bool pm: hour >= 12

    spacing: Kirigami.Units.smallSpacing

    component Digits: QQC2.SpinBox {
        id: spin
        editable: true
        wrap: true
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2
        font.features: { "tnum": 1 }
        implicitWidth: Kirigami.Units.gridUnit * 6.5
        textFromValue: (v, locale) => String(v).padStart(2, "0")
        valueFromText: (t, locale) => parseInt(t, 10) || 0
        inputMethodHints: Qt.ImhDigitsOnly
    }

    Digits {
        id: hours
        objectName: "hours"
        Accessible.name: i18n("Hours")
        from: picker.use24 ? 0 : 1
        to: picker.use24 ? 23 : 12
        value: picker.use24 ? picker.hour : (picker.hour % 12 === 0 ? 12 : picker.hour % 12)
        onValueModified: picker.hour = picker.use24 ? value : (value % 12) + (picker.pm ? 12 : 0)
    }
    QQC2.Label {
        text: ":"
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2
    }
    Digits {
        id: minutes
        objectName: "minutes"
        Accessible.name: i18n("Minutes")
        from: 0
        to: 59
        value: picker.minute
        onValueModified: picker.minute = value
    }
    PillTabs {
        objectName: "ampm"
        visible: !picker.use24
        Layout.leftMargin: Kirigami.Units.smallSpacing
        model: [{ value: "am", text: Qt.locale().amText }, { value: "pm", text: Qt.locale().pmText }]
        value: picker.pm ? "pm" : "am"
        onPicked: v => picker.hour = (picker.hour % 12) + (v === "pm" ? 12 : 0)
    }
}
