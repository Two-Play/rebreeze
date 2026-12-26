/*
    Overview of the "System" area: the device on top (name, system,
    link to About), the entries below.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

CategoryPage {
    id: page
    areaId: "system"

    header: Component { QQC2.AbstractButton {
        id: device
        readonly property string name: {
            Sys.revision;
            const h = "org.freedesktop.hostname1";
            return Sys.prop("system", h, "/org/freedesktop/hostname1", h, "PrettyHostname")
                || Sys.prop("system", h, "/org/freedesktop/hostname1", h, "Hostname") || "";
        }
        readonly property string os: (Sys.readFile("/etc/os-release").match(/^PRETTY_NAME="?([^"\n]*)/m) || ["", ""])[1]
        hoverEnabled: true
        Accessible.name: device.name
        implicitHeight: row.implicitHeight + Kirigami.Units.gridUnit * 1.6
        onClicked: page.moduleClicked("@about")
        background: Rectangle {
            radius: Style.radius
            color: device.hovered ? Style.cardHover : Style.card
            border.width: 1
            border.color: Style.cardBorder
        }
        contentItem: RowLayout {
            id: row
            spacing: Kirigami.Units.gridUnit
            Kirigami.Icon {
                source: "computer"
                Layout.leftMargin: Kirigami.Units.gridUnit * 0.8
                Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                Layout.preferredHeight: Kirigami.Units.iconSizes.huge
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Kirigami.Heading {
                    text: device.name
                    level: 2
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: device.os
                    color: Style.subText
                }
            }
            QQC2.Label {
                text: i18n("About")
                color: Style.accent
                Layout.rightMargin: Kirigami.Units.gridUnit
            }
        }
    }}
}
