/*
    What a page shows while it has nothing: a large soft symbol, a line
    and a hint below, and room for a button.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ColumnLayout {
    id: empty

    property string iconName
    property string title
    property string text
    default property alias actions: actionRow.data

    spacing: Kirigami.Units.largeSpacing
    Layout.fillWidth: true
    Layout.topMargin: Kirigami.Units.gridUnit * 2

    Rectangle {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: Kirigami.Units.gridUnit * 4.5
        implicitHeight: implicitWidth
        radius: width / 2
        color: Style.accentSoft
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.large
            height: width
            source: empty.iconName
            isMask: true
            color: Style.accent
        }
    }
    QQC2.Label {
        Layout.alignment: Qt.AlignHCenter
        text: empty.title
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
        font.weight: Font.DemiBold
    }
    QQC2.Label {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
        horizontalAlignment: Text.AlignHCenter
        text: empty.text
        color: Style.subText
        wrapMode: Text.Wrap
        visible: text !== ""
    }
    Flow {
        id: actionRow
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: Kirigami.Units.gridUnit * 30
        spacing: Kirigami.Units.smallSpacing
    }
}
