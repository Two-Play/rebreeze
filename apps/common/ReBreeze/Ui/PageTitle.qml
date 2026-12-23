/*
    Title of a page with a short line below and room for buttons on the
    right. In a ScrollPage the title stays at the top in a smaller size
    (PinnedHeader) once it has scrolled away; pinned: false turns that off.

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
    property bool pinned: true
    // ScrollPage finds its title by this
    readonly property bool isPageTitle: true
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
            font.pointSize: Style.titleSize
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Label {
            textFormat: Text.PlainText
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
