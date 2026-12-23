/*
    Top of the navigation: a round badge (an initial or an icon), a title
    with a short line below and room for buttons on the right.

    SidebarHeader { title: i18n("Task Manager"); iconName: "utilities-system-monitor" }
    SidebarHeader { title: userName; initial: userName.charAt(0) }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: header

    property string title
    property string subtitle
    property string iconName
    property string initial
    default property alias actions: actionRow.data

    spacing: Kirigami.Units.largeSpacing
    Layout.fillWidth: true
    Layout.margins: Kirigami.Units.largeSpacing
    Layout.bottomMargin: Kirigami.Units.smallSpacing

    Rectangle {
        implicitWidth: Kirigami.Units.gridUnit * 2.4
        implicitHeight: implicitWidth
        radius: width / 2
        color: Style.accentSoft
        QQC2.Label {
            textFormat: Text.PlainText
            visible: header.iconName === ""
            anchors.centerIn: parent
            text: header.initial.toUpperCase()
            color: Style.accent
            font.pixelSize: parent.height * 0.42
            font.weight: Font.DemiBold
        }
        Kirigami.Icon {
            visible: header.iconName !== ""
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: width
            source: header.iconName
        }
    }
    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        QQC2.Label {
            textFormat: Text.PlainText
            text: header.title
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Label {
            textFormat: Text.PlainText
            visible: text !== ""
            text: header.subtitle
            color: Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
    RowLayout {
        id: actionRow
        spacing: Kirigami.Units.smallSpacing
    }
}
