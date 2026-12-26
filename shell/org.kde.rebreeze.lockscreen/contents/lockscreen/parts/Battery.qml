/*
    Battery charge, only on devices with a battery.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.plasma.private.battery

Row {
    id: part
    property real ui: 1
    visible: battery.hasInternalBatteries
    spacing: 6

    BatteryControlModel { id: battery }

    // a small battery outline, filled to the charge
    Item {
        anchors.verticalCenter: parent.verticalCenter
        width: 26 * part.ui
        height: 13 * part.ui
        Rectangle {
            anchors.fill: parent
            anchors.rightMargin: 3
            radius: 3
            color: "transparent"
            border.width: 1.5
            border.color: "#f4f4f5"
            Rectangle {
                x: 3; y: 3
                height: parent.height - 6
                width: Math.max(1, (parent.width - 6) * Math.min(100, Math.max(0, battery.percent)) / 100)
                radius: 1
                color: battery.percent <= 15 && !battery.pluggedIn ? "#ff8f92" : "#f4f4f5"
            }
        }
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 2; height: parent.height * 0.4; radius: 1
            color: "#f4f4f5"
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: battery.pluggedIn ? i18nd("rebreeze-lockscreen", "%1 %, charging", battery.percent)
                                : i18nd("rebreeze-lockscreen", "%1 %", battery.percent)
        textFormat: Text.PlainText
        color: "#f4f4f5"
        font.pixelSize: Math.max(12, 13 * part.ui)
        style: Text.Raised
        styleColor: "#80000000"
        Accessible.role: Accessible.StaticText
        Accessible.name: i18nd("rebreeze-lockscreen", "Battery at %1 %", battery.percent)
    }
}
