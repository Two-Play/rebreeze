/*
    Title of a page with a short line below and room for buttons on the
    right.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager

RowLayout {
    id: header

    property string title
    property string subtitle
    default property alias actions: actionRow.data

    spacing: Kirigami.Units.largeSpacing
    Layout.fillWidth: true
    Layout.topMargin: Kirigami.Units.gridUnit * 1.2
    Layout.bottomMargin: Kirigami.Units.largeSpacing

    ColumnLayout {
        spacing: 2
        Layout.fillWidth: true
        Kirigami.Heading {
            text: header.title
            level: 1
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: header.subtitle
            visible: text !== ""
            color: Style.subText
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
    RowLayout {
        id: actionRow
        spacing: Kirigami.Units.smallSpacing
        Layout.alignment: Qt.AlignBottom
    }
}
