/*
    Breadcrumb (category) and title of an own page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

ColumnLayout {
    id: header

    property string category
    property string title
    property bool crumb: true
    signal categoryClicked(string id)

    spacing: 2
    Layout.fillWidth: true
    Layout.bottomMargin: Kirigami.Units.largeSpacing

    Item { implicitHeight: Kirigami.Units.gridUnit * 1.2 - parent.spacing }
    QQC2.Label {
        visible: header.crumb
        text: Nav.area(header.category).name + "  ›"
        color: crumbArea.containsMouse ? Style.accent : Style.subText
        MouseArea {
            id: crumbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: header.categoryClicked(header.category)
        }
    }
    Kirigami.Heading {
        text: header.title
        level: 1
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        Layout.fillWidth: true
    }
}
